#!/bin/bash

# 1. Start PostgreSQL in the background
# The official docker-entrypoint usually handles init, but we need to run it alongside Node
docker-entrypoint.sh postgres &

# 2. Wait for Postgres to wake up
echo "Waiting for PostgreSQL to start..."
sleep 10

# 3. Start the Node.js Manager API
echo "Starting Ultar DB Manager API..."
node index.js
