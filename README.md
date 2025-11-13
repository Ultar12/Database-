# Installation

# Clone the repository
git clone https://github.com/ultar1/Database-.git

# Rename and enter the project directory
mv Database- ultar-db
cd ultar-db

# Build and start the platform using Docker
sudo docker-compose up -d --build


# Process Management

# Check Status
sudo docker-compose ps

# View Logs
sudo docker logs ultar_db_platform

# Restart Platform
sudo docker-compose restart

# Stop Platform
sudo docker-compose down
