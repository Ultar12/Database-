const express = require('express');
const { Client } = require('pg');
const cors = require('cors');
const crypto = require('crypto');
const fs = require('fs');
const { exec } = require('child_process');
const axios = require('axios');

const app = express();
app.use(express.json());
app.use(cors());

const PORT = process.env.PORT || 3000;

// --- CREDENTIALS ---
const DB_USER = encodeURIComponent(process.env.POSTGRES_USER || 'root_admin');
const DB_PASS = encodeURIComponent(process.env.POSTGRES_PASSWORD || 'root_password');

const MASTER_DB_URL = `postgres://${DB_USER}:${DB_PASS}@localhost:5432/postgres`;
const SERVICE_SECRET = process.env.SERVICE_SECRET;

const PUBLIC_HOST = process.env.PUBLIC_HOST || 'localhost';
const PUBLIC_DB_PORT = process.env.PUBLIC_DB_PORT || 5432;

const auth = (req, res, next) => {
    if (req.headers['x-api-key'] !== SERVICE_SECRET) return res.status(401).json({ error: 'Unauthorized' });
    next();
};

const getClient = () => new Client({ connectionString: MASTER_DB_URL });

// --- CREATE DATABASE ROUTE ---
app.post('/create', auth, async (req, res) => {
    const { dbName } = req.body;
    
    if (!dbName || !/^[a-z0-9_]+$/.test(dbName)) {
        return res.status(400).json({ error: 'Invalid database name. Use lowercase letters, numbers, and underscores.' });
    }

    const client = getClient();
    const dbUser = dbName;
    const dbPass = `Ultardb${dbName}`;
    try {
        await client.connect();
        
        const check = await client.query(`SELECT 1 FROM pg_database WHERE datname = '${dbName}'`);
        if (check.rowCount > 0) return res.status(409).json({ error: 'Database exists' });

        await client.query(`CREATE USER "${dbUser}" WITH PASSWORD '${dbPass}'`);
        await client.query(`CREATE DATABASE "${dbName}" OWNER "${dbUser}"`);
        await client.query(`GRANT ALL PRIVILEGES ON DATABASE "${dbName}" TO "${dbUser}"`);

        const connString = `postgres://${dbUser}:${dbPass}@${PUBLIC_HOST}:${PUBLIC_DB_PORT}/${dbName}?sslmode=disable`;

        res.json({
            success: true,
            db_name: dbName,
            connection_string: connString
        });

    } catch (e) {
        console.error(e);
        res.status(500).json({ error: e.message });
    } finally {
        await client.end();
    }
});

// --- RUN BACKUP ROUTE ---
app.post('/backup', auth, (req, res) => {
    exec('/bin/bash /usr/src/app/backup.sh', {
        timeout: 15 * 60 * 1000,
        maxBuffer: 1024 * 1024,
        // /backupall owns the user-facing Telegram message. The standalone
        // midnight cron job still delivers the archive directly to Telegram.
        env: { ...process.env, BACKUP_SKIP_TELEGRAM: '1' }
    }, (error, stdout, stderr) => {
        if (error) {
            console.error(`[Backup] Failed: ${error.message}`);
            return res.status(500).json({
                success: false,
                error: stderr || error.message,
                output: stdout.slice(-4000)
            });
        }
        res.json({
            success: true,
            message: 'Backup completed successfully.',
            output: stdout.slice(-4000)
        });
    });
});

app.post('/rebuild', auth, (req, res) => {
    console.log("Sarting Rebuild...");

    // Using the absolute path you found: /usr/bin/docker
    const command = 'docker compose -f /usr/src/app/docker-compose.yml up -d --build';

    exec(command, (error, stdout, stderr) => {
        if (error) {
            console.error(`Rebuild Error: ${error.message}`);
            // If it fails, we send back stderr to see the REAL reason (like Permission Denied)
            return res.status(500).json({ 
                success: false, 
                message: "Rebuild failed", 
                details: stderr || error.message 
            });
        }
        
        console.log(`Rebuild Success: ${stdout}`);
        res.json({ 
            success: true, 
            message: "Rebuild completed successfully!",
            output: stdout 
        });
    });
});


// --- GET DATABASE DETAILS ROUTE ---
app.get('/getdb/:dbName', auth, async (req, res) => {
    const { dbName } = req.params;

    // Validate input format
    if (!dbName || !/^[a-z0-9_]+$/.test(dbName)) {
        return res.status(400).json({ error: 'Invalid database name format.' });
    }

    const client = getClient();
    
    // Reconstruct credentials based on your /create logic
    const dbUser = dbName;
    const dbPass = `Ultardb${dbName}`;

    try {
        await client.connect();
        
        // Check if the database actually exists in Postgres
        const check = await client.query(
            'SELECT datname FROM pg_database WHERE datistemplate = false AND datname = $1', 
            [dbName]
        );

        if (check.rowCount === 0) {
            return res.status(404).json({ error: 'Database not found' });
        }

        // Build the connection string
        const connString = `postgres://${dbUser}:${dbPass}@${PUBLIC_HOST}:${PUBLIC_DB_PORT}/${dbName}?sslmode=disable`;

        res.json({
            success: true,
            db_name: dbName,
            db_user: dbUser,
            connection_string: connString
        });

    } catch (e) {
        console.error(e);
        res.status(500).json({ error: e.message });
    } finally {
        await client.end();
    }
});



// --- DELETE DATABASE ROUTE ---
app.post('/delete', auth, async (req, res) => {
    const { dbName } = req.body;
    if (!dbName || !/^[a-z0-9_]+$/.test(dbName)) return res.status(400).json({ error: 'Invalid database name' });

    const client = getClient();
    const dbUser = dbName;

    try {
        await client.connect();
        
        await client.query(`SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${dbName}'`);
        await client.query(`DROP DATABASE IF EXISTS "${dbName}"`);
        await client.query(`DROP USER IF EXISTS "${dbUser}"`);

        res.json({ success: true, message: `Database ${dbName} deleted` });
    } catch (e) {
        console.error(e);
        res.status(500).json({ error: e.message });
    } finally {
        await client.end();
    }
});

// --- 💡 NEW: LIST DATABASES ROUTE 💡 ---
app.get('/list', auth, async (req, res) => {
    const client = getClient();
    try {
        await client.connect();
        
        // Query to list user databases and their sizes
        // We exclude system databases like 'postgres', 'rdsadmin', etc.
        const result = await client.query(`
            SELECT datname as name, pg_size_pretty(pg_database_size(datname)) as size 
            FROM pg_database 
            WHERE datistemplate = false 
            AND datname != 'postgres'
            AND datname != 'rdsadmin';
        `);
        
        res.json({ success: true, databases: result.rows });
    } catch (e) {
        console.error(e);
        res.status(500).json({ error: e.message });
    } finally {
        await client.end();
    }
});
// --- END OF NEW ROUTE ---

app.listen(PORT, () => {
    console.log(`Manager API ready on port ${PORT}`);
});
