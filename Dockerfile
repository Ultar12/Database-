FROM postgres:16

# 1. Install Node.js, NPM, and OpenSSL (for SSL certs)
# Removed 'unzip' and 'ngrok' steps as they are no longer needed on AWS
RUN apt-get update && apt-get install -y curl gnupg2 openssl rclone && \
    curl -fsSL https://deb.nodesource.com/setup_18.x | bash - && \
    apt-get install -y nodejs

# 2. Create app directory
WORKDIR /app

# 3. Copy files
COPY package.json .
COPY index.js .
COPY start.sh .
COPY backup.sh .

# 4. Install Node dependencies
RUN npm install

# 5. Permissions
# Ensure the script is executable and Postgres owns its data folder
RUN chmod +x start.sh backup.sh
RUN chown -R postgres:postgres /var/lib/postgresql

# 6. Environment defaults
ENV POSTGRES_USER=root_admin
ENV POSTGRES_PASSWORD=root_password
ENV POSTGRES_DB=postgres

# 7. Expose Ports
# 3000 = API
# 5432 = Direct Database Access (Critical for your bot)
EXPOSE 3000 5432

CMD ["./start.sh"]
