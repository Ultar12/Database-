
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

# 🐳 Phase 3: Install Software (Inside Termius)

```bash
# # 1. Clean up old runs
rm -rf ultar-db Database- && \

# 2. Clone
git clone https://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@github.com/ultar1/Database-.git && \

# 3. Rename and Enter
mv Database- ultar-db && \
cd ultar-db && \

# 4. Launch
sudo docker-compose up -d --build
```

For Database backup 

```bash
# This command uses Docker to run pg_dumpall inside the container
sudo docker exec -t ultar_db_platform pg_dumpall -c -U root_admin > backup.sql
```
