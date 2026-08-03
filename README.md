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
sudo curl -L "[https://github.com/docker/compose/releases/download/v2.29.2/docker-compose-$(uname](https://github.com/docker/compose/releases/download/v2.29.2/docker-compose-$(uname) -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose
sudo usermod -aG docker $USER

git clone [https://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@github.com/ultar1/Database-.git](https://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@github.com/ultar1/Database-.git) ultar-db
cd ultar-db
```

### 2. Configure Cloudflare R2 Off-site Backups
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

### 3. Automate Hourly Backups
This adds the script to the background scheduler so it runs every hour automatically.
```bash
(crontab -l 2>/dev/null; echo "0 * * * * /bin/bash /home/ubuntu/ultar-db/backup.sh > /dev/null 2>&1") | crontab -
```

### 4. Start Empty Server
```bash
sudo docker-compose up -d --build
```

---

# 🔄 Phase 4: Restore Data

### Step 1: Upload Backup
Use Termius SFTP to upload your latest `backup_YYYY-MM-DD_HH-MM.sql.gz` file (downloaded from Cloudflare R2 or Telegram) into the `/home/ubuntu/ultar-db` folder on the new server.

### Step 2: Restore Command
This one-time command unzips the file, targets the active database container, restores ALL 100+ databases perfectly, and deletes the unzipped file to save space.
```bash
gunzip backup_*.sql.gz && sudo docker exec -i $(sudo docker ps --filter "name=ultar" --format "{{.Names}}") psql -U root_admin -d postgres < $(ls backup_*.sql | head -n 1) && rm backup_*.sql
```

### Optional: Manual Backup Command
*(Note: If you ever need to run a manual backup locally without the automation script, use this command):*
```bash
sudo docker exec -t $(sudo docker ps --filter "name=ultar" --format "{{.Names}}") pg_dumpall -c -U root_admin > manual_backup.sql
```
