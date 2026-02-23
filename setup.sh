#!/bin/bash

# 1. Make all scripts executable
echo "Setting permissions..."
chmod +x backup.sh
chmod +x setup.sh

# 2. Automatically add the Cron Job (if it's not already there)
CRON_JOB="0 23 * * * /bin/bash $(pwd)/backup.sh"
(crontab -l 2>/dev/null | grep -v "backup.sh"; echo "$CRON_JOB") | crontab -

echo "Permissions set!"
echo "Backup scheduled for 12:00 AM daily."
echo "Everything is ready."

