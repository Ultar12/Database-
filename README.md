# 📘 Master Guide: Self‑Hosted Database Platform on AWS
# Save this somewhere safe! 📝
# This guide covers everything from creating the virtual server to making it live.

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
# Update system
sudo apt update && sudo apt upgrade -y

# Install Docker
sudo apt install docker.io -y

# Install Docker Compose
sudo apt install docker-compose -y

# Clone the repository
git clone https://github.com/ultar1/Database-.git

# Rename and enter the project directory
mv Database- ultar-db
cd ultar-db

# Build and start the platform using Docker
sudo docker-compose up -d --build

# ⚙️ Process Management
# Check Status
sudo docker-compose ps

# View Logs
sudo docker logs ultar_db_platform

# Restart Platform
sudo docker-compose restart

# Stop Platform
sudo docker-compose down
