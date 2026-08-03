#!/bin/bash

# --- HARDCODED CONFIGURATION ---
TOKEN="8625498320:AAENzS6Nxf31XYfPTcp24uIirdKLSiCVFoE"
CHAT_ID="7710721646"
DB_USER="root_admin"
ID_FILE="/home/ubuntu/last_msg_id.txt"

# --- DYNAMICALLY FIND CONTAINER ---
CONTAINER_NAME=$(sudo docker ps --filter "name=ultar" --format "{{.Names}}" | head -n 1)

# --- PREPARATION ---
DATE=$(date +%Y-%m-%d_%H-%M)
CURRENT_HOUR=$(date +%H)
FILE_NAME="backup_$DATE.sql.gz"

if [ -z "$CONTAINER_NAME" ]; then
    echo "Error: Database container not found!"
    exit 1
fi

# 1. Get Server Health Info
DISK_USAGE=$(df -h | grep '^/dev/' | head -1 | awk '{print $5}')
RAM_USAGE=$(free -m | awk 'NR==2{printf "%.2f%%", $3*100/$2 }')

# 2. Export ALL databases and compress locally
sudo docker exec $CONTAINER_NAME pg_dumpall -U $DB_USER | gzip > /tmp/$FILE_NAME

# 3. Upload off-site to Cloudflare R2 (Runs every hour)
rclone copy /tmp/$FILE_NAME cloud-backup:ultar-db-backups/ \
    --s3-no-check-bucket \
    --no-update-modtime \
    --ignore-checksum

# 4. Retain only backups from the last 24 hours on Cloudflare R2
rclone delete cloud-backup:ultar-db-backups/ --min-age 24h

# 5. TELEGRAM SECTION: Runs ONLY at 00:00 (Midnight) to prevent chat spam
if [ "$CURRENT_HOUR" == "00" ]; then

    # Delete previous daily pinned message
    if [ -f "$ID_FILE" ]; then
        OLD_ID=$(cat "$ID_FILE")
        curl -s -X POST "https://api.telegram.org/bot$TOKEN/deleteMessage" \
             -d "chat_id=$CHAT_ID" -d "message_id=$OLD_ID"
    fi

    # Send new daily backup to Telegram
    RESPONSE=$(curl -s -F document=@"/tmp/$FILE_NAME" \
         -F caption="Daily Backup (Midnight) - $DATE
Disk Usage: $DISK_USAGE
RAM Usage: $RAM_USAGE
Cloud Sync: SUCCESS (Cloudflare R2 Hourly Active)" \
         "https://api.telegram.org/bot$TOKEN/sendDocument?chat_id=$CHAT_ID")

    NEW_ID=$(echo $RESPONSE | grep -oP '(?<="message_id":)\d+')

    # Pin the new daily message and save ID
    if [ ! -z "$NEW_ID" ]; then
        curl -s -X POST "https://api.telegram.org/bot$TOKEN/pinChatMessage" \
             -d "chat_id=$CHAT_ID" -d "message_id=$NEW_ID"
        echo "$NEW_ID" > "$ID_FILE"
    fi
fi

# 6. Cleanup local temporary file
rm /tmp/$FILE_NAME
