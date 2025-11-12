# Use the official Postgres image as the base (it has the DB engine)
FROM postgres:16

# 1. Install Node.js and NPM inside this Postgres image
RUN apt-get update && apt-get install -y curl gnupg2 && \
    curl -fsSL https://deb.nodesource.com/setup_18.x | bash - && \
    apt-get install -y nodejs

# 2. Create app directory
WORKDIR /app

# 3. Copy API files
COPY package.json .
COPY index.js .
COPY start.sh .

# 4. Install Node dependencies
RUN npm install

# 5. Make the start script executable
RUN chmod +x start.sh

# 6. Environment Variables for the MASTER DB
ENV POSTGRES_USER=root_admin
ENV POSTGRES_PASSWORD=root_password
ENV POSTGRES_DB=postgres

# 7. Expose Ports
# 3000 = The API (Manager)
# 5432 = The Database itself
EXPOSE 3000 5432

# 8. Start command
CMD ["./start.sh"]
