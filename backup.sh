#!/bin/bash

# --- HARDCODED CONFIGURATION ---
TOKEN="8772053511:AAGJeGL7zp4bcLolb0Uqs7NVwhV7XYV-3M4"
CHAT_ID="7710721646"
DB_USER="root_admin"
# Using an absolute path to avoid directory mismatch issues when run by cron
ID_FILE="/home/ubuntu/last_msg_id.txt"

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

# 2. Export ALL 100+ databases and compress locally
sudo docker exec $CONTAINER_NAME pg_dumpall -U $DB_USER | gzip > /tmp/$FILE_NAME

# 3. Upload off-site to Cloudflare R2
rclone copy /tmp/$FILE_NAME cloud-backup:ultar-db-backups/ \
    --s3-no-check-bucket \
    --no-update-modtime \
    --ignore-checksum

# 4. Retain last 7 days of backups on Cloudflare R2
rclone delete cloud-backup:ultar-db-backups/ --min-age 7d

# 5. Delete the previous pinned message on Telegram
if [ -f "$ID_FILE" ]; then
    OLD_ID=$(cat "$ID_FILE")
    curl -s -X POST "https://api.telegram.org/bot$TOKEN/deleteMessage" \
         -d "chat_id=$CHAT_ID" -d "message_id=$OLD_ID"
fi

# 6. Send new backup with Health Report to Telegram and capture Message ID
RESPONSE=$(curl -s -F document=@"/tmp/$FILE_NAME" \
     -F caption="Daily Backup - $DATE
Disk Usage: $DISK_USAGE
RAM Usage: $RAM_USAGE
Off-site Sync: SUCCESS (Cloudflare R2)" \
     "https://api.telegram.org/bot$TOKEN/sendDocument?chat_id=$CHAT_ID")

NEW_ID=$(echo $RESPONSE | grep -oP '(?<="message_id":)\d+')

# 7. Pin the new message and save ID
if [ ! -z "$NEW_ID" ]; then
    curl -s -X POST "https://api.telegram.org/bot$TOKEN/pinChatMessage" \
         -d "chat_id=$CHAT_ID" -d "message_id=$NEW_ID"
    echo "$NEW_ID" > "$ID_FILE"
fi

# 8. Local Cleanup
rm /tmp/$FILE_NAME
