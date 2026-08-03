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
access_key_id = 1a8e05c98da900c94a490eaae503de6f
secret_access_key = e29deae36b244e8040492c8bc3c0ecf0b67c17c81684ad5dbed5ba08aa9cfa8d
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
