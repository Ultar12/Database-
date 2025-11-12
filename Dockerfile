FROM postgres:16

# 1. Install Node.js, NPM, OpenSSL, and unzip (for Ngrok)
RUN apt-get update && apt-get install -y curl gnupg2 openssl unzip && \
    curl -fsSL https://deb.nodesource.com/setup_18.x | bash - && \
    apt-get install -y nodejs

# 2. Install Ngrok
RUN curl -s https://ngrok-agent.s3.amazonaws.com/ngrok.asc | \
    gpg --dearmor -o /etc/apt/keyrings/ngrok.gpg && \
    echo "deb [signed-by=/etc/apt/keyrings/ngrok.gpg] https://ngrok-agent.s3.amazonaws.com buster main" | \
    tee /etc/apt/sources.list.d/ngrok.list && \
    apt-get update && apt-get install -y ngrok

# 3. Create app directory
WORKDIR /app

# 4. Copy files
COPY package.json .
COPY index.js .
COPY start.sh .

# 5. Install Node dependencies
RUN npm install

# 6. Permissions
RUN chmod +x start.sh
RUN chown -R postgres:postgres /var/lib/postgresql

# 7. Environment defaults
ENV POSTGRES_USER=root_admin
ENV POSTGRES_PASSWORD=root_password
ENV POSTGRES_DB=postgres

# 8. Expose API Port only (DB comes via Ngrok)
EXPOSE 3000

CMD ["./start.sh"]
