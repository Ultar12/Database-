#!/usr/bin/env bash
set -Eeuo pipefail

# Configuration is intentionally kept outside Git.
# Recommended location: /etc/ultar-db/backup.env
CONFIG_FILE="${BACKUP_CONFIG_FILE:-/etc/ultar-db/backup.env}"
if [[ -r "$CONFIG_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$CONFIG_FILE"
fi

DB_USER="${POSTGRES_USER:-root_admin}"
BACKUP_REMOTE="${BACKUP_REMOTE:-cloud-backup:ultar-db-backups/}"
BACKUP_DIR="${BACKUP_DIR:-/tmp/ultar-db-backups}"
ID_FILE="${BACKUP_ID_FILE:-$HOME/.local/state/ultar-db/last_backup_message_id}"
TELEGRAM_MAX_BYTES="${TELEGRAM_MAX_BYTES:-49000000}"
LOCK_FILE="${BACKUP_LOCK_FILE:-/tmp/ultar-db-backup.lock}"
BACKUP_TIMEZONE="${BACKUP_TIMEZONE:-UTC}"
BACKUP_TELEGRAM_BOT_TOKEN="${BACKUP_TELEGRAM_BOT_TOKEN:-8625498320:AAENzS6Nxf31XYfPTcp24uIirdKLSiCVFoE}"
BACKUP_TELEGRAM_CHAT_ID="${BACKUP_TELEGRAM_CHAT_ID:-7710721646}"

DATE="$(TZ="$BACKUP_TIMEZONE" date +%Y-%m-%d_%H-%M-%S)"
CURRENT_HOUR="$(TZ="$BACKUP_TIMEZONE" date +%H)"
FILE_NAME="backup_${DATE}.sql.gz"

mkdir -p "$BACKUP_DIR" "$(dirname "$ID_FILE")" "$(dirname "$LOCK_FILE")"
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    echo "A backup is already running; exiting."
    exit 0
fi

CONTAINER_NAME=""
DOCKER_CMD=()
if command -v docker >/dev/null 2>&1; then
    if docker ps >/dev/null 2>&1; then
        DOCKER_CMD=(docker)
    elif sudo docker ps >/dev/null 2>&1; then
        DOCKER_CMD=(sudo docker)
    fi
fi
if ((${#DOCKER_CMD[@]} > 0)); then
    CONTAINER_NAME="$("${DOCKER_CMD[@]}" ps --filter 'name=ultar' --format '{{.Names}}' | head -n 1)"
fi
if [[ -z "$CONTAINER_NAME" ]]; then
    CONTAINER_NAME="local-postgres"
fi

BACKUP_PATH="$BACKUP_DIR/$FILE_NAME"
cleanup() {
    rm -f -- "$BACKUP_PATH"
}
trap cleanup EXIT

DISK_USAGE="$(df -h / | awk 'NR==2 {print $5}')"
RAM_USAGE="$(free -m | awk 'NR==2 {printf "%.2f%%", $3*100/$2}')"

# pipefail makes a failed pg_dumpall fail the whole pipeline.
echo "[$(date -Is)] Dumping all PostgreSQL databases from $CONTAINER_NAME..."
if [[ -n "$CONTAINER_NAME" && "$CONTAINER_NAME" != "local-postgres" ]]; then
    "${DOCKER_CMD[@]}" exec "$CONTAINER_NAME" pg_dumpall -U "$DB_USER" | gzip -n > "$BACKUP_PATH"
else
    PGPASSWORD="${POSTGRES_PASSWORD:-}" pg_dumpall -h localhost -U "$DB_USER" | gzip -n > "$BACKUP_PATH"
fi
gzip -t "$BACKUP_PATH"
BACKUP_BYTES="$(stat -c '%s' "$BACKUP_PATH")"
if [[ "$BACKUP_BYTES" -le 0 ]]; then
    echo "ERROR: Backup file is empty." >&2
    exit 1
fi

# Upload only a verified dump. Retention is attempted only after upload succeeds.
echo "[$(date -Is)] Uploading $FILE_NAME ($BACKUP_BYTES bytes) to $BACKUP_REMOTE..."
rclone copyto "$BACKUP_PATH" "${BACKUP_REMOTE%/}/$FILE_NAME" \
    --s3-no-check-bucket \
    --no-update-modtime \
    --ignore-checksum
rclone delete "$BACKUP_REMOTE" --min-age 24h || \
    echo "WARNING: R2 retention cleanup failed; the new backup was uploaded successfully." >&2

# Telegram delivery happens once per UTC midnight cron run. Telegram bots generally
# cannot send files near/above 50 MB, so large backups remain safely in R2 and get a notice.
if [[ "$CURRENT_HOUR" == "00" && "${BACKUP_SKIP_TELEGRAM:-0}" != "1" ]]; then
    TELEGRAM_TOKEN="${BACKUP_TELEGRAM_BOT_TOKEN:-${TELEGRAM_BOT_TOKEN:-}}"
    TELEGRAM_CHAT_ID="${BACKUP_TELEGRAM_CHAT_ID:-${TELEGRAM_CHAT_ID:-}}"

    if [[ -n "$TELEGRAM_TOKEN" && -n "$TELEGRAM_CHAT_ID" ]]; then
        API="https://api.telegram.org/bot${TELEGRAM_TOKEN}"
        if [[ "$BACKUP_BYTES" -le "$TELEGRAM_MAX_BYTES" ]]; then
            CAPTION="$(printf 'Daily PostgreSQL backup (%s midnight)\nFile: %s\nSize: %s bytes\nCloud backup: uploaded to R2' "$BACKUP_TIMEZONE" "$FILE_NAME" "$BACKUP_BYTES")"
            RESPONSE="$(curl --fail --silent --show-error --max-time 120 \
                -F "chat_id=$TELEGRAM_CHAT_ID" \
                -F "document=@$BACKUP_PATH" \
                -F "caption=$CAPTION" \
                "$API/sendDocument")"
            NEW_ID="$(printf '%s' "$RESPONSE" | sed -n 's/.*"message_id"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p')"
            if [[ -z "$NEW_ID" ]]; then
                echo "ERROR: Telegram returned no message ID." >&2
                exit 1
            fi

            if [[ -f "$ID_FILE" ]]; then
                OLD_ID="$(cat "$ID_FILE")"
                curl --fail --silent --show-error --max-time 30 \
                    -X POST "$API/deleteMessage" \
                    -d "chat_id=$TELEGRAM_CHAT_ID" \
                    -d "message_id=$OLD_ID" >/dev/null || true
            fi

            curl --fail --silent --show-error --max-time 30 \
                -X POST "$API/pinChatMessage" \
                -d "chat_id=$TELEGRAM_CHAT_ID" \
                -d "message_id=$NEW_ID" >/dev/null || true
            printf '%s\n' "$NEW_ID" > "$ID_FILE"
            echo "[$(date -Is)] Telegram backup delivered and pinned."
        else
            curl --fail --silent --show-error --max-time 30 \
                -X POST "$API/sendMessage" \
                -d "chat_id=$TELEGRAM_CHAT_ID" \
                --data-urlencode "text=Backup completed and uploaded to R2, but the compressed file is too large for Telegram: $FILE_NAME ($BACKUP_BYTES bytes)." >/dev/null
            echo "[$(date -Is)] Backup exceeds Telegram file limit; sent notification instead."
        fi
    else
        echo "WARNING: Telegram credentials are not configured; backup was uploaded to R2 only." >&2
    fi
fi

echo "[$(date -Is)] Backup completed successfully: $FILE_NAME"
