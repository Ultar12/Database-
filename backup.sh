#!/bin/bash

# --- HARDCODED CONFIGURATION ---
TOKEN="7788409928:AAFw7A2Pr7lVJUWTQJlYWIKKwDveQPF9-ZI"
CHAT_ID="7710721646"
DB_USER="root_admin"
DB_NAME="postgres"
ID_FILE="/home/ubuntu/ultar-db/ultar-db/last_msg_id.txt"

# --- DYNAMICALLY FIND CONTAINER ---
# This looks for any running container with "db-manager" in the name
CONTAINER_NAME=$(sudo docker ps --filter "name=db-manager" --format "{{.Names}}" | head -n 1)

# --- PREPARATION ---
DATE=$(date +%Y-%m-%d_%H-%M)
FILE_NAME="backup_$DATE.sql.gz"

if [ -z "$CONTAINER_NAME" ]; then
    echo "Error: Database container not found!"
    exit 1
fi

# 1. Export database and compress
sudo docker exec $CONTAINER_NAME pg_dump -U $DB_USER $DB_NAME | gzip > /tmp/$FILE_NAME

# 2. Delete the previous pinned message
if [ -f "$ID_FILE" ]; then
    OLD_ID=$(cat "$ID_FILE")
    curl -s -X POST "https://api.telegram.org/bot$TOKEN/deleteMessage" \
         -d "chat_id=$CHAT_ID" -d "message_id=$OLD_ID"
fi

# 3. Send new backup and capture Message ID
RESPONSE=$(curl -s -F document=@"/tmp/$FILE_NAME" \
     -F caption="Daily Backup - $DATE" \
     "https://api.telegram.org/bot$TOKEN/sendDocument?chat_id=$CHAT_ID")

NEW_ID=$(echo $RESPONSE | grep -oP '(?<="message_id":)\d+')

# 4. Pin the new message and save ID
if [ ! -z "$NEW_ID" ]; then
    curl -s -X POST "https://api.telegram.org/bot$TOKEN/pinChatMessage" \
         -d "chat_id=$CHAT_ID" -d "message_id=$NEW_ID"
    echo "$NEW_ID" > "$ID_FILE"
fi

# 5. Cleanup
rm /tmp/$FILE_NAME
