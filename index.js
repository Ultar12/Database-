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

app.post('/rebuild', auth, (req, res) => {
    console.log("🚀 Rebuild requested...");

    // We use the full absolute path directly in the command
    // This avoids the 'cd' and 'cwd' issues entirely
    const command = 'sudo docker compose -f /home/ubuntu/ultar-db/docker-compose.yml up -d --build';

    exec(command, (error, stdout, stderr) => {
        if (error) {
            console.error(`❌ Rebuild Error: ${error.message}`);
            // Send back the specific error to your deploy bot for debugging
            return res.status(500).json({ 
                success: false, 
                error: "Command failed", 
                details: error.message 
            });
        }
        
        console.log(`✅ Rebuild Output: ${stdout}`);
        res.json({ 
            success: true, 
            message: "Rebuild finished successfully",
            output: stdout 
        });
    });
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
