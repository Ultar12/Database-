#!/usr/bin/env bash
set -Eeuo pipefail

REPO_URL="${REPO_URL:-https://github.com/Ultar12/Database-.git}"
TARGET_DIR="${TARGET_DIR:-$HOME/ultar-db}"
R2_ENDPOINT="${R2_ENDPOINT:-https://78902e75713a4b2585889422d29c7421.r2.cloudflarestorage.com}"
SWAPFILE="${SWAPFILE:-/swapfile}"
GITHUB_TOKEN="${GITHUB_TOKEN:-}"

if [[ "$EUID" -eq 0 ]]; then
    echo "Run this script as the ubuntu user, not with sudo." >&2
    exit 1
fi

if ! command -v sudo >/dev/null 2>&1; then
    echo "ERROR: sudo is required." >&2
    exit 1
fi

echo "[1/7] Installing Docker, Compose, Rclone, Git, and cron..."
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
    docker.io docker-compose-v2 rclone cron git curl
sudo systemctl enable --now docker
sudo systemctl enable --now cron
sudo usermod -aG docker "$USER" || true

echo "[2/7] Creating 2 GB swap if needed..."
if [[ ! -e "$SWAPFILE" ]]; then
    sudo fallocate -l 2G "$SWAPFILE"
    sudo chmod 600 "$SWAPFILE"
    sudo mkswap "$SWAPFILE"
fi
if ! swapon --show=NAME --noheadings | grep -Fxq "$SWAPFILE"; then
    sudo swapon "$SWAPFILE"
fi
if ! grep -qE "^[[:space:]]*${SWAPFILE//\//\\/}[[:space:]]+none[[:space:]]+swap[[:space:]]" /etc/fstab; then
    echo "$SWAPFILE none swap sw 0 0" | sudo tee -a /etc/fstab >/dev/null
fi

echo "[3/7] Cloning or updating the database repository..."
GIT_CREDENTIAL_FILE=""
cleanup_git_credentials() {
    if [[ -n "$GIT_CREDENTIAL_FILE" ]]; then
        rm -f -- "$GIT_CREDENTIAL_FILE"
    fi
}
trap cleanup_git_credentials EXIT
if [[ -n "$GITHUB_TOKEN" ]]; then
    GIT_CREDENTIAL_FILE="$(mktemp)"
    chmod 600 "$GIT_CREDENTIAL_FILE"
    printf 'https://x-access-token:%s@github.com\n' "$GITHUB_TOKEN" > "$GIT_CREDENTIAL_FILE"
    GIT_AUTH=(git -c credential.helper= -c "credential.helper=store --file=$GIT_CREDENTIAL_FILE")
else
    GIT_AUTH=(git)
fi
if [[ -d "$TARGET_DIR/.git" ]]; then
    "${GIT_AUTH[@]}" -C "$TARGET_DIR" pull --ff-only
else
    if [[ -e "$TARGET_DIR" ]]; then
        echo "ERROR: $TARGET_DIR exists but is not a Git repository." >&2
        exit 1
    fi
    "${GIT_AUTH[@]}" clone "$REPO_URL" "$TARGET_DIR"
fi
cd "$TARGET_DIR"

if [[ ! -f .env ]]; then
    echo "ERROR: $TARGET_DIR/.env is missing; PostgreSQL and R2 credentials are required." >&2
    exit 1
fi
# shellcheck disable=SC1091
source ./.env
: "${ACCESS_KEY:?ACCESS_KEY is missing from .env}"
: "${SECRET_KEY:?SECRET_KEY is missing from .env}"
: "${POSTGRES_USER:?POSTGRES_USER is missing from .env}"
: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is missing from .env}"

echo "[4/7] Configuring the Cloudflare R2 rclone remote..."
mkdir -p "$HOME/.config/rclone"
cat > "$HOME/.config/rclone/rclone.conf" <<EOF
[cloud-backup]
type = s3
provider = Cloudflare
access_key_id = $ACCESS_KEY
secret_access_key = $SECRET_KEY
endpoint = $R2_ENDPOINT
region = auto
EOF
chmod 600 "$HOME/.config/rclone/rclone.conf"
unset ACCESS_KEY SECRET_KEY

echo "[5/7] Installing the hourly backup cron job..."
bash "$TARGET_DIR/setup.sh"

echo "[6/7] Starting the database and API containers..."
sudo docker compose up -d --build

echo "[7/7] Verifying the deployment..."
sudo docker compose ps
printf '\nSetup complete. Verify the hourly job with:\n  crontab -l\n'
printf 'Project directory: %s\n' "$TARGET_DIR"
