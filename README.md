☁️ Ultar Self-Hosted Database Platform (AWS EC2)
​This comprehensive guide details the steps to deploy, manage, and troubleshoot your own unlimited Database-as-a-Service platform hosted on AWS EC2.
​📋 Prerequisites
​AWS Account (Free Tier eligible)
​Termius App (or any SSH client) on your phone/PC
​GitHub Account & Personal Access Token (Classic)
​Settings -> Developer settings -> Personal access tokens -> Tokens (classic)
​Scopes: repo (Full control of private repositories)
​☁️ Phase 1: Create the Server (AWS Console)
​Log in to AWS Console and search for EC2.
​Launch Instance:
​Name: Ultar-DB (or similar).
​OS Image: Ubuntu Server 24.04 LTS (HVM), SSD Volume Type.
​Instance Type: t2.micro (Free tier eligible).
​Key Pair: Create a new key pair -> Name it -> Download the .pem file.
​Network Settings (Security Groups) - 🛡️ CRITICAL:
​Allow SSH traffic from Anywhere.
​Allow HTTP & HTTPS traffic.
​Edit Inbound Rules -> Add Rule:
​Type: Custom TCP | Port: 3000 | Source: 0.0.0.0/0 (API Access)
​Type: Custom TCP | Port: 5432 | Source: 0.0.0.0/0 (Database Access)
​Storage: Set to 30 GB (Free Tier Maximum).
​Launch Instance.
​Copy the Public IPv4 address of your new instance.
​📱 Phase 2: Connect via Termius (Mobile)
​Import Key:
​Open Termius -> Keychain (or Keys) -> New Key (+).
​Name: AWS Key.
​Private Key: Upload/Paste the content of the .pem file you downloaded.
​Save (✔).
​Create Host:
​Go to Hosts -> New Host (+).
​Alias: Ultar-DB.
​Hostname: Paste your AWS Public IP.
​Username: ubuntu.
​Key: Select AWS Key.
​Save & Connect.
​🐳 Phase 3: Install Software (Inside Termius)
​Run these commands one by one to install Docker and the standalone Docker Compose binary.
