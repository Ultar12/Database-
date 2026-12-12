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

### One-command setup (recommended)
From a fresh Ubuntu EC2 server, run these commands as the `ubuntu` user. Because the repository is private, use a GitHub token with repository read access. First download the installer for review, then run it. It installs the required packages, creates the 2 GB swap, clones or updates the repository, configures R2, installs the hourly backup cron job, and starts Docker Compose:

```bash
read -rsp "GitHub token: " GITHUB_TOKEN; echo
curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" \
  https://raw.githubusercontent.com/Ultar12/Database-/main/setup-ec2.sh \
  -o /tmp/setup-ec2.sh
less /tmp/setup-ec2.sh
GITHUB_TOKEN="$GITHUB_TOKEN" bash /tmp/setup-ec2.sh
unset GITHUB_TOKEN
```

After it finishes, verify the hourly job with:

```bash
crontab -l
```

### 1. Install Software & Clone Repository
This installs Docker, Docker Compose, and Rclone, then pulls your database files straight from GitHub.

```bash
sudo apt update
sudo apt install -y docker.io docker-compose-v2 rclone cron
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"


# Clone directly into one directory; do not append another "ultar-db" path.
git clone "https://github.com/Ultar12/Database-.git" ~/ultar-db
cd ~/ultar-db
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
This loads the R2 credentials from `.env` and creates the rclone configuration used by the backup and restore scripts. Do not commit real credentials to GitHub.

```bash
set -a
source ./.env
set +a

mkdir -p "$HOME/.config/rclone"
cat > "$HOME/.config/rclone/rclone.conf" <<EOF
[cloud-backup]
type = s3
provider = Cloudflare
access_key_id = $ACCESS_KEY
secret_access_key = $SECRET_KEY
endpoint = https://78902e75713a4b2585889422d29c7421.r2.cloudflarestorage.com
region = auto
EOF
chmod 600 "$HOME/.config/rclone/rclone.conf"
unset ACCESS_KEY SECRET_KEY
```

### 4. Automate Hourly Backups
Run the setup script to add the backup job to cron. It runs automatically at minute 0 of every hour. Do not add a second manual crontab entry.

```bash
bash setup.sh
crontab -l
```

### 5. Start Empty Server

```bash
sudo docker compose up -d --build
```

---

# 🔄 Phase 4: Restore Data from Cloudflare R2

### 1. Verify the R2 backup and restore the database

First confirm that the R2 connection works and that a backup archive is available:

```bash
rclone lsf cloud-backup:ultar-db-backups
```

If a `.sql.gz` filename appears, restore the latest archive directly into PostgreSQL:

```bash
bash ./restore_latest.sh
```

Wait for `Restore completed: ...` before verifying the imported databases.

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


## Fresh AWS server recovery

Use this procedure when the previous AWS account or server is unavailable. The backup archive is a compressed PostgreSQL text dump, so it restores the database roles, databases, tables, bot data, and Baileys session records contained in the archive.

On the new server, install the required software, clone this repository, configure `.env` with the new public IP, and start the empty database service:

```bash
sudo apt update && sudo apt install docker.io rclone -y
git clone "https://<YOUR_ROTATED_GITHUB_TOKEN>@github.com/Ultar12/Database-.git" ~/ultar-db
cd ~/ultar-db
# Configure POSTGRES_USER, POSTGRES_PASSWORD, SERVICE_SECRET,
# and PUBLIC_HOST=<NEW_AWS_PUBLIC_IP> in .env.
sudo docker compose up -d --build
```

Configure Rclone with the existing `cloud-backup` remote, then run the restore script:

```bash
./restore_latest.sh
```

The script selects the newest `.sql.gz` archive from `cloud-backup:ultar-db-backups/`, checks that the PostgreSQL container is running, streams the decompressed SQL into the maintenance database, and stops on download, decompression, or PostgreSQL errors. It is intentionally guarded so a full restore cannot happen accidentally.

After PostgreSQL is restored, update the database host in the Heroku apps from the Telegram administrator account:

```text
/updatehost NEW_AWS_PUBLIC_IP
```

This changes only non-Neon `DATABASE_URL` hostnames and updates the main bot's AWS API host. Set the bot's `SELF_HOSTED_DB_URL` to `http://NEW_AWS_PUBLIC_IP:3000` and ensure its `SELF_HOSTED_DB_SECRET` matches the new server's `SERVICE_SECRET`. Finally, check `/dbstats`, test one bot, and confirm that its existing Baileys session reconnects before bringing all traffic back.
