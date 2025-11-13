Ultar Self-Hosted Database Platform
<p align="center">
<a href="https://t.me/ultarbotdeploybot">
<img src="https://www.google.com/search?q=https://i.ibb.co/5jZ8Y5X/ultar-db.png" alt="Ultar DB" width="300"/>
</a>
</p>
A powerful, self-hosted Database-as-a-Service platform built on Docker and PostgreSQL. Designed to provide unlimited database creation and management capabilities on your own AWS EC2 infrastructure without the limitations of free-tier providers.
Get Started
1. Launch Your AWS Server
<p align="center">
<a href="https://console.aws.amazon.com/">
<img src="https://i.ibb.co/fVWcycPc/get-session.png" alt="AWS Console" width="200"/>
</a>
</p>
Important for Connectivity: Ensure your AWS Security Group allows inbound traffic on ports 3000 (API) and 5432 (Database) from 0.0.0.0/0.
2. Deploy and Setup Your Platform
<p align="center">
<a href="https://termius.com/">
<img src="https://i.ibb.co/fVsfPsjk/deploy-bot.png" alt="Termius Deploy" width="200"/>
</a>
</p>
Features
 * 🚀 Unlimited Databases: Create as many as your storage allows.
 * ⚡ Zero Sleep: Your database runs 24/7 on AWS EC2.
 * 🔒 Secure Access: Auto-generated SSL certificates for external connections.
 * 🛠️ Full Control: REST API for creating and deleting databases programmatically.
 * 📦 Dockerized: Easy deployment and updates with Docker Compose.
Prerequisites
 * AWS Account (Free Tier eligible)
 * Termius App (or any SSH client)
 * GitHub Account & Personal Access Token (Classic)
 * Docker & Docker Compose installed on the server
Installation
Connect via Termius
 * Import your AWS Key (.pem) into Termius Keychain.
 * Create a new Host with your AWS Public IP.
 * Username: ubuntu.
 * Connect.
Clone Repository
# Use your PAT token to clone
git clone [https://YOUR_PAT_TOKEN@github.com/ultar1/Database-.git](https://YOUR_PAT_TOKEN@github.com/ultar1/Database-.git)

Enter Directory
mv Database- ultar-db
cd ultar-db

Configuration
Create a .env file in the root directory:
Required Variables
# Database Configuration
POSTGRES_USER="root_admin"
POSTGRES_PASSWORD="*YourStrongPassword#"

# API Security
SERVICE_SECRET="YourLongRandomKeyForAPI"

# Network
PUBLIC_HOST="YOUR_AWS_PUBLIC_IP"

Running the Platform
sudo docker-compose up -d --build

Process Management
# Check Status
sudo docker-compose ps

# View Logs
sudo docker logs ultar_db_platform

# Restart Platform
sudo docker-compose restart

API Endpoints
Base URL: http://YOUR_AWS_IP:3000
 * POST /create – Create a new database
   * Body: {"dbName": "test_db"}
   * Header: x-api-key: SERVICE_SECRET
 * POST /delete – Delete a database
   * Body: {"dbName": "test_db"}
   * Header: x-api-key: SERVICE_SECRET
 * GET /list – List active databases
   * Header: x-api-key: SERVICE_SECRET
Support
 * Telegram Bot
 * Admin Contact
Legal Notice
⚠️ Use responsibly. You are responsible for the security and maintenance of your own AWS server.
 * This platform allows public access to your database port. Ensure you use strong passwords.
 * AWS Free Tier usage limits apply. Monitor your billing dashboard.
 * This software is provided "as is" without warranty of any kind.
License
MIT License - See LICENSE file for details.
Note: The .env file contains sensitive credentials and should never be committed to GitHub.

