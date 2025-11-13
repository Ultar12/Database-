const express = require('express');
const { Client } = require('pg');
const cors = require('cors');
const crypto = require('crypto');

const app = express();
app.use(express.json());
app.use(cors());

const PORT = process.env.PORT || 3000;

// --- 💡 FIX 1: ENCODE CREDENTIALS 💡 ---
// This prevents the code from crashing on special characters like '#' or '@' in your password.
const DB_USER = encodeURIComponent(process.env.POSTGRES_USER || 'root_admin');
const DB_PASS = encodeURIComponent(process.env.POSTGRES_PASSWORD || 'root_password');

const MASTER_DB_URL = `postgres://${DB_USER}:${DB_PASS}@localhost:5432/postgres`;
const SERVICE_SECRET = process.env.SERVICE_SECRET;

// --- 💡 FIX 2: USE AWS IP DIRECTLY (NO NGROK) 💡 ---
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
    
    // Validation: Allow lowercase letters, numbers, and underscores only
    if (!dbName || !/^[a-z0-9_]+$/.test(dbName)) {
        return res.status(400).json({ error: 'Invalid database name. Use lowercase letters, numbers, and underscores.' });
    }

    const client = getClient();
    const dbUser = dbName;
    const dbPass = crypto.randomBytes(16).toString('hex');

    try {
        await client.connect();
        
        // 1. Check if DB exists
        const check = await client.query(`SELECT 1 FROM pg_database WHERE datname = '${dbName}'`);
        if (check.rowCount > 0) return res.status(409).json({ error: 'Database exists' });

        // 2. Create User and Database
        await client.query(`CREATE USER "${dbUser}" WITH PASSWORD '${dbPass}'`);
        await client.query(`CREATE DATABASE "${dbName}" OWNER "${dbUser}"`);
        await client.query(`GRANT ALL PRIVILEGES ON DATABASE "${dbName}" TO "${dbUser}"`);

        // 3. Generate Connection String (Using AWS IP + SSL)
        // We use 'sslmode=require' because we enabled SSL in start.sh
        const connString = `postgres://${dbUser}:${dbPass}@${PUBLIC_HOST}:${PUBLIC_DB_PORT}/${dbName}?sslmode=require`;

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

// --- DELETE DATABASE ROUTE ---
app.post('/delete', auth, async (req, res) => {
    const { dbName } = req.body;
    if (!dbName || !/^[a-z0-9_]+$/.test(dbName)) return res.status(400).json({ error: 'Invalid database name' });

    const client = getClient();
    const dbUser = dbName;

    try {
        await client.connect();
        
        // 1. Kill active connections so we can drop the DB
        await client.query(`SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${dbName}'`);
        
        // 2. Drop DB and User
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

app.listen(PORT, () => {
    console.log(`Manager API ready on port ${PORT}`);
});
