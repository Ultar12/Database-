const express = require('express');
const { Client } = require('pg');
const cors = require('cors');
const crypto = require('crypto');
const fs = require('fs');
const axios = require('axios'); // Need to install axios if not present

const app = express();
app.use(express.json());
app.use(cors());

const PORT = process.env.PORT || 3000;
const DB_USER = process.env.POSTGRES_USER || 'root_admin';
const DB_PASS = process.env.POSTGRES_PASSWORD || 'root_password';
const MASTER_DB_URL = `postgres://${DB_USER}:${DB_PASS}@localhost:5432/postgres`;
const SERVICE_SECRET = process.env.SERVICE_SECRET;

// Function to get current Ngrok URL
async function getPublicDbUrl() {
    try {
        // Query local Ngrok API
        const res = await axios.get('http://localhost:4040/api/tunnels');
        const tunnel = res.data.tunnels.find(t => t.proto === 'tcp');
        if (tunnel) {
            // returns "0.tcp.ngrok.io:12345"
            return tunnel.public_url.replace('tcp://', '');
        }
    } catch (e) {
        console.error("Failed to fetch Ngrok URL:", e.message);
    }
    return null;
}

const auth = (req, res, next) => {
    if (req.headers['x-api-key'] !== SERVICE_SECRET) return res.status(401).json({ error: 'Unauthorized' });
    next();
};

app.post('/create', auth, async (req, res) => {
    const { dbName } = req.body;
    if (!dbName || !/^[a-z0-9_]+$/.test(dbName)) return res.status(400).json({ error: 'Invalid name' });

    const client = new Client({ connectionString: MASTER_DB_URL });
    const dbUser = dbName;
    const dbPass = crypto.randomBytes(12).toString('hex');

    try {
        // Get the Dynamic Public Host
        const publicSocket = await getPublicDbUrl();
        if (!publicSocket) throw new Error("Database Tunnel is not ready");

        const [publicHost, publicPort] = publicSocket.split(':');

        await client.connect();
        const check = await client.query(`SELECT 1 FROM pg_database WHERE datname = '${dbName}'`);
        if (check.rowCount > 0) return res.status(409).json({ error: 'Database exists' });

        await client.query(`CREATE USER "${dbUser}" WITH PASSWORD '${dbPass}'`);
        await client.query(`CREATE DATABASE "${dbName}" OWNER "${dbUser}"`);
        await client.query(`GRANT ALL PRIVILEGES ON DATABASE "${dbName}" TO "${dbUser}"`);

        // Connection string uses the Ngrok URL
        const connString = `postgres://${dbUser}:${dbPass}@${publicHost}:${publicPort}/${dbName}?sslmode=disable`; // Disable SSL for Ngrok raw TCP

        res.json({ success: true, db_name: dbName, connection_string: connString });

    } catch (e) {
        res.status(500).json({ error: e.message });
    } finally {
        await client.end();
    }
});

// Delete route... (Same as before)

app.listen(PORT, () => {
    console.log(`API on port ${PORT}`);
});
