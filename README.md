# ☁️ Phase 1: Create the Server (AWS Console)
1. Log in to AWS Console -> EC2 -> Launch Instance
2. Name: Ultar-DB
3. OS Image: Ubuntu Server 24.04 LTS
4. Instance Type: t2.micro (Free Tier Eligible)
5. Key Pair: Create new key pair -> Download `.pem` file
6. Network Settings (Firewall):
   - SSH (Port 22) Source: 0.0.0.0/0
   - Custom TCP Port 3000 (API) Source: 0.0.0.0/0
   - Custom TCP Port 5432 (Database) Source: 0.0.0.0/0
7. Storage: 30 GB
8. Launch Instance -> Copy Public IPv4 Address

---

# 📱 Phase 2: Connect via Phone (Termius App)
- **Import Key:** Termius -> Keychain -> (+) -> Name: AWS Key -> Paste `.pem` content -> Save
- **Create Host:** Hosts -> (+) -> Hostname: AWS Public IP -> Username: `ubuntu` -> Key: AWS Key -> Save & Connect

---

# 🐳 Phase 3: Server Setup & Automation (Inside Termius)

### 1. Install Software & Clone Repository
This installs Docker, Docker Compose, and Rclone, then pulls your database files straight from GitHub.

```bash
sudo apt update && sudo apt install docker.io rclone -y

PROTO="https"
sudo curl -L "$PROTO://[github.com/docker/compose/releases/download/v2.29.2/docker-compose-$(uname](https://github.com/docker/compose/releases/download/v2.29.2/docker-compose-$(uname) -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose
sudo usermod -aG docker $USER

git clone "$PROTO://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@github.com/ultar1/Database-.git" ultar-db
cd ultar-db
```

### 2. Add 2GB Swap Space (Prevents OOM Database Crashes)
This allocates virtual memory overflow so heavy tasks like `/copydb` don't crash PostgreSQL on 1GB RAM servers.

```bash
sudo fallocate -l 2G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

### 3. Configure Cloudflare R2 Off-site Backups
This instantly injects your R2 credentials without needing to use the manual setup wizard.

```bash
mkdir -p ~/.config/rclone
cat <<EOF> ~/.config/rclone/rclone.conf
[cloud-backup]
type = s3
provider = Cloudflare
access_key_id <REPLACE_WITH_R2_ACCESS_KEY>
secret_access_key <REPLACE_WITH_R2_SECRET>
endpoint = 78902e75713a4b2585889422d29c7421.r2.cloudflarestorage.com
region = auto
EOF
```

### 4. Automate Hourly Backups
This adds the script to the background scheduler so it runs every hour automatically.

```bash
(crontab -l 2>/dev/null; echo "0 * * * * /bin/bash /home/ubuntu/ultar-db/backup.sh > /dev/null 2>&1") | crontab -
```

### 5. Start Empty Server

```bash
sudo docker-compose up -d --build
```

---

# 🔄 Phase 4: Restore Data from Cloudflare R2

This single command fetches the latest backup file from Cloudflare R2, decompresses it on the fly, and restores all 100+ databases directly into PostgreSQL inside Docker:

```bash
rclone cat cloud-backup:ultar-db-backups/$(rclone lsf cloud-backup:ultar-db-backups/ --files-only | sort -r | head -n 1) | gzip -dc | sudo docker exec -i $(sudo docker ps --filter "name=ultar" --format "{{.Names}}") psql -U root_admin -d postgres
```

### Optional: Manual Backup Command
*(Note: If you ever need to run a manual backup locally without the automation script, use this command):*

```bash
sudo docker exec -t $(sudo docker ps --filter "name=ultar" --format "{{.Names}}") pg_dumpall -c -U root_admin > manual_backup.sql
```


## Reliable backup setup

The backup job creates a verified `pg_dumpall` archive containing all PostgreSQL databases and roles. The archive is compressed as `backup_YYYY-MM-DD_HH-MM-SS.sql.gz`. This is preferable to a plain `.txt` file: it is smaller and can be restored directly with `gzip -dc backup.sql.gz | psql`.

Copy the configuration template to the AWS server and keep it outside the repository:

```bash
sudo install -d -m 700 /etc/ultar-db
sudo cp backup.env.example /etc/ultar-db/backup.env
sudo chmod 600 /etc/ultar-db/backup.env
sudo nano /etc/ultar-db/backup.env
```

Set the rotated Telegram bot token, the admin chat ID, and the existing R2 remote. Then install the hourly job:

```bash
sudo install -m 700 backup.sh /usr/local/sbin/ultar-db-backup
(crontab -l 2>/dev/null; echo '0 * * * * /usr/local/sbin/ultar-db-backup >> /var/log/ultar-db-backup.log 2>&1') | crontab -
```

The script uses a lock so two backups cannot overlap, fails if `pg_dumpall` or gzip validation fails, uploads only verified archives to R2, and retains the R2 backups for 24 hours. At **00:00 in `BACKUP_TIMEZONE`** (UTC by default), it sends the compressed archive to the configured Telegram chat and pins the new message. Telegram has a file-size limit; if the archive is too large, the script leaves it safely in R2 and sends a warning instead of falsely reporting delivery.

Before relying on the schedule, run one manual test on the AWS server:

```bash
sudo /usr/local/sbin/ultar-db-backup
```

Then verify the log, the R2 object, and the Telegram message. The old repository version embedded credentials in the script and documentation; rotate those credentials and never commit the real values again.


## On-demand Telegram-triggered backup

The authenticated `POST /backup` endpoint runs the same validated `backup.sh` workflow on demand. The Telegram bot calls this endpoint as the final phase of `/backupall`, after backing up bot settings and synchronizing the main database. The endpoint returns only the final backup log tail to the bot; the archive itself is uploaded to R2 and is sent to Telegram at midnight when it fits Telegram's file-size limit.
