#!/bin/bash

# 1. Set up DB Directories
mkdir -p /var/lib/postgresql/data
chown -R postgres:postgres /var/lib/postgresql

# 2. Initialize Postgres (if empty)
if [ ! -s "/var/lib/postgresql/data/PG_VERSION" ]; then
    echo "Initializing Database..."
    su - postgres -c "/usr/lib/postgresql/16/bin/initdb -D /var/lib/postgresql/data"
    
    # Allow all IPs
    echo "host all all 0.0.0.0/0 md5" >> /var/lib/postgresql/data/pg_hba.conf
    echo "listen_addresses='*'" >> /var/lib/postgresql/data/postgresql.conf
fi

# 3. Start Postgres
echo "Starting PostgreSQL..."
su - postgres -c "/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/data -l /var/lib/postgresql/log.txt start"
sleep 5 # Wait for boot

# 4. Set Root Password
su - postgres -c "psql -c \"ALTER USER $POSTGRES_USER WITH PASSWORD '$POSTGRES_PASSWORD';\""

# 5. Start Ngrok Tunnel (Exposes Port 5432)
# YOU MUST SET 'NGROK_AUTHTOKEN' in Render Env Vars!
if [ -z "$NGROK_AUTHTOKEN" ]; then
    echo "ERROR: NGROK_AUTHTOKEN is missing. External DB access will fail."
else
    echo "Starting Ngrok Tunnel..."
    ngrok config add-authtoken $NGROK_AUTHTOKEN
    # Start tunnel in background and log to file
    ngrok tcp 5432 --log=stdout > ngrok.log &
    sleep 5
    
    # Extract the public URL (e.g., 0.tcp.ngrok.io:12345)
    # We fetch it from local Ngrok API
    export PUBLIC_DB_URL=$(curl -s localhost:4040/api/tunnels | grep -o "tcp://[a-zA-Z0-9.-]*:[0-9]*" | sed 's/tcp:\/\///')
    
    echo "--- EXTERNAL DB ACCESS ---"
    echo "Your DB is available at: $PUBLIC_DB_URL"
    echo "--------------------------"
fi

# 6. Start API
echo "Starting Manager API..."
node index.js
