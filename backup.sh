#!/bin/bash

# --- HARDCODED CONFIGURATION ---
TOKEN="7788409928:AAFw7A2Pr7lVJUWTQJlYWIKKwDveQPF9-ZI"
CHAT_ID="7710721646"
DB_USER="root_admin"
DB_NAME="postgres"
# Using a relative path so it works regardless of where the repo is cloned
ID_FILE="$(pwd)/last_msg_id.txt"

# --- DYNAMICALLY FIND CONTAINER ---
CONTAINER_NAME=$(sudo docker ps --filter "name=ultar" --format "{{.Names}}" | head -n 1)

# --- PREPARATION ---
DATE=$(date +%Y-%m-%d_%H-%M)
FILE_NAME="backup_$DATE.sql.gz"

if [ -z "$CONTAINER_NAME" ]; then
    echo "Error: Database container not found!"
    exit 1
fi

# 1. Get Server Health Info
DISK_USAGE=$(df -h | grep '^/dev/' | head -1 | awk '{print $5}')
RAM_USAGE=$(free -m | awk 'NR==2{printf "%.2f%%", $3*100/$2 }')

# 2. Export database and compress
sudo docker exec $CONTAINER_NAME pg_dump -U $DB_USER $DB_NAME | gzip > /tmp/$FILE_NAME

# 3. Delete the previous pinned message
if [ -f "$ID_FILE" ]; then
    OLD_ID=$(cat "$ID_FILE")
    curl -s -X POST "https://api.telegram.org/bot$TOKEN/deleteMessage" \
         -d "chat_id=$CHAT_ID" -d "message_id=$OLD_ID"
fi

# 4. Send new backup with Health Report and capture Message ID
RESPONSE=$(curl -s -F document=@"/tmp/$FILE_NAME" \
     -F caption="Daily Backup - $DATE
Disk Usage: $DISK_USAGE
RAM Usage: $RAM_USAGE" \
     "https://api.telegram.org/bot$TOKEN/sendDocument?chat_id=$CHAT_ID")

NEW_ID=$(echo $RESPONSE | grep -oP '(?<="message_id":)\d+')

# 5. Pin the new message and save ID
if [ ! -z "$NEW_ID" ]; then
    curl -s -X POST "https://api.telegram.org/bot$TOKEN/pinChatMessage" \
         -d "chat_id=$CHAT_ID" -d "message_id=$NEW_ID"
    echo "$NEW_ID" > "$ID_FILE"
fi

# 6. Cleanup
rm /tmp/$FILE_NAME

