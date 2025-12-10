#!/bin/bash

# 1. Set up DB Directories
mkdir -p /var/lib/postgresql/data
chown -R postgres:postgres /var/lib/postgresql

# 2. Initialize Postgres (if empty)
if [ ! -s "/var/lib/postgresql/data/PG_VERSION" ]; then
    echo "Initializing Database..."
    su - postgres -c "/usr/lib/postgresql/16/bin/initdb -D /var/lib/postgresql/data"
    
    # Allow all IPs (This is a one-time change to pg_hba.conf)
    echo "host all all 0.0.0.0/0 md5" >> /var/lib/postgresql/data/pg_hba.conf
    
    # NOTE: No configuration changes here anymore! They are now outside the 'fi'.
fi
# END of Initialization block

# ----------------- Robust PostgreSQL Configuration (Runs EVERY Start) -----------------

# Set max_connections = 500
# Tries to replace the existing line (commented or not), then appends if not found.
su - postgres -c "sed -i \"s/^#*max_connections = .*$/max_connections = 500/\" /var/lib/postgresql/data/postgresql.conf"
if ! su - postgres -c "grep -q \"^max_connections = 500\" /var/lib/postgresql/data/postgresql.conf"; then
    su - postgres -c "echo \"max_connections = 500\" >> /var/lib/postgresql/data/postgresql.conf"
fi

# Set listen_addresses = '*'
# Tries to replace the existing line, then appends if not found.
su - postgres -c "sed -i \"s/^#*listen_addresses = .*$/listen_addresses = '*'/' /var/lib/postgresql/data/postgresql.conf"
if ! su - postgres -c "grep -q \"^listen_addresses = '*'\" /var/lib/postgresql/data/postgresql.conf"; then
    su - postgres -c "echo \"listen_addresses = '*'\" >> /var/lib/postgresql/data/postgresql.conf"
fi

# --------------------------------------------------------------------------------------

# 3. Start Postgres (Background)
echo "Starting PostgreSQL..."
su - postgres -c "/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/data -l /var/lib/postgresql/log.txt start"

# --- 💡 CRITICAL WAIT LOOP 💡 ---
echo "Waiting for PostgreSQL to accept connections..."
# Loop until pg_isready returns success (exit code 0)
until su - postgres -c "pg_isready -h localhost"; do
  echo "Database not ready yet... waiting 2s..."
  sleep 2
done
echo "Database is READY!"
# --------------------------------

# 4. Create/Update Root User
echo "Setting up Superuser '$POSTGRES_USER'..."
# Creates the user if it doesn't exist, then ensures the password is correct
su - postgres -c "psql -c \"DO \\\$do\\\$ BEGIN IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '$POSTGRES_USER') THEN CREATE ROLE $POSTGRES_USER WITH LOGIN SUPERUSER PASSWORD '$POSTGRES_PASSWORD'; END IF; END \\\$do\\\$;\""
su - postgres -c "psql -c \"ALTER USER $POSTGRES_USER WITH PASSWORD '$POSTGRES_PASSWORD';\""

# 5. Generate SSL (Required for external bot connections)
echo "Generating SSL..."
openssl req -new -x509 -days 365 -nodes -text -out /var/lib/postgresql/data/server.crt \
  -keyout /var/lib/postgresql/data/server.key -subj "/CN=ultar-db-platform" 2>/dev/null
chmod 600 /var/lib/postgresql/data/server.key
chown postgres:postgres /var/lib/postgresql/data/server.key
chown postgres:postgres /var/lib/postgresql/data/server.crt

# 6. Restart Postgres to apply SSL
echo "Restarting Postgres with SSL..."
su - postgres -c "/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/data stop"
sleep 2

# Final Start command (Running in background with '&')
docker-entrypoint.sh postgres \
  -c ssl=on \
  -c ssl_cert_file=/var/lib/postgresql/data/server.crt \
  -c ssl_key_file=/var/lib/postgresql/data/server.key \
  -c listen_addresses='*' &

echo "Waiting for PostgreSQL to reload with SSL..."
sleep 5

# 7. Start the API
echo "Starting Ultar DB Manager API..."
node index.js
