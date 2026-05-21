
# ☁️ Phase 1: Create the Server (AWS Console)
# 1. Log in to AWS Console -> EC2 -> Launch Instance
# 2. Name: Ultar-DB
# 3. OS Image: Ubuntu Server 24.04 LTS
# 4. Instance Type: t2.micro (Free Tier Eligible)
# 5. Key Pair: Create new key pair -> Download .pem file
# 6. Network Settings (Firewall):
#    - SSH (Port 22) Source: 0.0.0.0/0
#    - Custom TCP Port 3000 (API) Source: 0.0.0.0/0
#    - Custom TCP Port 5432 (Database) Source: 0.0.0.0/0
# 7. Storage: 30 GB
# 8. Launch Instance -> Copy Public IPv4 Address

# 📱 Phase 2: Connect via Phone (Termius App)
# - Import Key: Termius -> Keychain -> (+) -> Name: AWS Key -> Paste .pem content -> Save
# - Create Host: Hosts -> (+) -> Hostname: AWS Public IP -> Username: ubuntu -> Key: AWS Key -> Save & Connect

# 🐳 Phase 3:  (Inside Termius)


For Database backup 

```bash
# This command uses Docker to run pg_dumpall inside the container
sudo docker exec -t ultar_db_platform pg_dumpall -c -U root_admin > backup.sql
```

Install Software

```bash
sudo apt update && sudo apt install docker.io -y
sudo curl -L "https://github.com/docker/compose/releases/download/v2.29.2/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose

# Clone Repo (Use your GitHub Token)

git clone https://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@github.com/ultar1/Database-.git

mv Database- ultar-db

cd ultar-db
```

Start Empty Server
```bash
sudo docker-compose up -d --build
```

One time command
```bash
git clone https://ultar1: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@github.com/ultar1/Database-.git ultar-db && cd ultar-db && bash setup.sh && sudo docker compose up -d --build
```

#Restore Data
Upload Backup: Use Termius SFTP to upload your downloaded backup.sql file to the /home/ubuntu/ultar-db folder on the new server.

Restore Command:
```bash
# This restores ALL 100+ databases and data from the backup file
cat backup.sql | sudo docker exec -i ultar_db_platform psql -U root_admin -d postgres
```

One time command
```bash
gunzip backup_*.sql.gz && sudo docker exec -i $(sudo docker ps --filter "name=ultar" --format "{{.Names}}") psql -U root_admin -d postgres < $(ls backup_*.sql | head -n 1) && rm backup_*.sql
```
