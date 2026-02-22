#!/bin/bash

# --- HARDCODED CONFIGURATION ---
TOKEN="7788409928:AAFw7A2Pr7lVJUWTQJlYWIKKwDveQPF9-ZI"
CHAT_ID="7710721646"
CONTAINER_NAME="37d3f977b174_ultar_db_platform"
DB_USER="root_admin"
DB_NAME="postgres"

# --- BACKUP PROCESS ---
DATE=$(date +%Y-%m-%d_%H-%M)
FILE_NAME="backup_$DATE.sql.gz"

echo "Starting backup for $DATE..."

# 1. Export database and compress
sudo docker exec $CONTAINER_NAME pg_dump -U $DB_USER $DB_NAME | gzip > /tmp/$FILE_NAME

# 2. Send to Telegram
curl -F document=@"/tmp/$FILE_NAME" \
     -F caption="✅ Daily Backup - $DATE" \
     "https://api.telegram.org/bot$TOKEN/sendDocument?chat_id=$CHAT_ID"

# 3. Cleanup
rm /tmp/$FILE_NAME
echo "Backup sent and cleaned up."

