#!/bin/bash

# 1. Make all scripts executable
echo "Setting permissions..."
chmod +x backup.sh
chmod +x setup.sh

# 2. Automatically add the hourly cron job (if it's not already there)
if ! command -v crontab >/dev/null 2>&1; then
    echo "ERROR: crontab is not installed. Install cron first, then rerun this script." >&2
    exit 1
fi
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CRON_JOB="0 * * * * /bin/bash $SCRIPT_DIR/backup.sh >> $SCRIPT_DIR/backup.log 2>&1"
(crontab -l 2>/dev/null | grep -v "backup.sh"; echo "$CRON_JOB") | crontab -

echo "Permissions set!"
echo "Backup scheduled hourly at minute 0 of every hour."
echo "Everything is ready."
