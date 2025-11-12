const express = require('express');
const { Client } = require('pg');
const cors = require('cors');
const crypto = require('crypto');

const app = express();
app.use(express.json());
app.use(cors());

// --- CONFIGURATION ---
const PORT = process.env.PORT || 3000;
const MASTER_DB_URL = 'postgres://root_admin:root_password@localhost:5432/postgres';
const SERVICE_SECRET = process.env.SERVICE_SECRET || 'change_this_secret';
// This is the Public Hostname (IP or Domain) of your server.
// On Render, this might be your-app-name.onrender.com, but remember port 5432 limitation.
const PUBLIC_HOST = process.env.PUBLIC_HOST || 'localhost'; 
const PUBLIC_DB_PORT = process.env.PUBLIC_DB_PORT || 5432;

// --- AUTH MIDDLEWARE ---
const auth = (req, res, next) => {
    if (req.headers['x-api-key'] !== SERVICE_SECRET) {
        return res.status(401).json({ error: 'Unauthorized' });
    }
    next();
};

// --- HELPER: Get DB Client ---
const getClient = () => new Client({ connectionString: MASTER_DB_URL });

// --- ROUTES ---

app.get('/', (req, res) => {
    res.json({ status: 'Ultar DB Platform Online', engine: 'PostgreSQL 16' });
});

// CREATE DATABASE
app.post('/create', auth, async (req, res) => {
    const { dbName } = req.body;
    if (!dbName || !/^[a-z0-9_]+$/.test(dbName)) {
        return res.status(400).json({ error: 'Invalid database name' });
    }

    const client = getClient();
    const dbUser = dbName; // Use same name for user
    const dbPass = crypto.randomBytes(8).toString('hex'); // Generate random password

    try {
        await client.connect();

        // 1. Check if exists
        const check = await client.query(`SELECT 1 FROM pg_database WHERE datname = '${dbName}'`);
        if (check.rowCount > 0) return res.status(409).json({ error: 'Database exists' });

        // 2. Create User
        await client.query(`CREATE USER "${dbUser}" WITH PASSWORD '${dbPass}'`);

        // 3. Create DB
        await client.query(`CREATE DATABASE "${dbName}" OWNER "${dbUser}"`);

        // 4. Grant Privileges
        await client.query(`GRANT ALL PRIVILEGES ON DATABASE "${dbName}" TO "${dbUser}"`);

        // 5. Return Connection String
        const connString = `postgres://${dbUser}:${dbPass}@${PUBLIC_HOST}:${PUBLIC_DB_PORT}/${dbName}?sslmode=require`;

        res.json({
            success: true,
            db_name: dbName,
            db_user: dbUser,
            db_pass: dbPass,
            connection_string: connString
        });

    } catch (e) {
        console.error(e);
        res.status(500).json({ error: e.message });
    } finally {
        await client.end();
    }
});

// DELETE DATABASE
app.post('/delete', auth, async (req, res) => {
    const { dbName } = req.body;
    if (!dbName) return res.status(400).json({ error: 'Missing dbName' });

    const client = getClient();

    try {
        await client.connect();

        // 1. Terminate connections
        await client.query(`
            SELECT pg_terminate_backend(pid) FROM pg_stat_activity 
            WHERE datname = '${dbName}' AND pid <> pg_backend_pid();
        `);

        // 2. Drop DB
        await client.query(`DROP DATABASE IF EXISTS "${dbName}"`);

        // 3. Drop User
        await client.query(`DROP USER IF EXISTS "${dbName}"`);

        res.json({ success: true, message: `Database ${dbName} deleted` });

    } catch (e) {
        console.error(e);
        res.status(500).json({ error: e.message });
    } finally {
        await client.end();
    }
});

app.listen(PORT, () => {
    console.log(`Manager API running on port ${PORT}`);
});
