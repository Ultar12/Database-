#!/usr/bin/env bash
set -Eeuo pipefail

# Run this on a fresh AWS server after PostgreSQL is running.
# Set RESTORE_CONFIRM=YES to avoid accidental full-server restores.
if [[ "${RESTORE_CONFIRM:-}" != "YES" ]]; then
    echo "This restores ALL databases from the newest R2 backup." >&2
    echo "Run with: RESTORE_CONFIRM=YES $0" >&2
    exit 2
fi

CONTAINER_NAME="${DATABASE_CONTAINER_NAME:-ultar_db_platform}"
DB_USER="${POSTGRES_USER:-root_admin}"
BACKUP_REMOTE="${BACKUP_REMOTE:-cloud-backup:ultar-db-backups/}"

if ! command -v rclone >/dev/null 2>&1; then
    echo "ERROR: rclone is not installed or available in PATH." >&2
    exit 1
fi
if ! sudo docker ps --format '{{.Names}}' | grep -Fxq "$CONTAINER_NAME"; then
    echo "ERROR: PostgreSQL container '$CONTAINER_NAME' is not running." >&2
    exit 1
fi

LATEST="$(rclone lsf "$BACKUP_REMOTE" --files-only | sort -r | head -n 1)"
if [[ -z "$LATEST" ]]; then
    echo "ERROR: No backup archive was found in $BACKUP_REMOTE" >&2
    exit 1
fi
if [[ "$LATEST" != *.sql.gz ]]; then
    echo "ERROR: Newest object is not a .sql.gz PostgreSQL archive: $LATEST" >&2
    exit 1
fi

echo "Restoring archive: $LATEST"
echo "Target container: $CONTAINER_NAME"
echo "This can take several minutes and will restore all databases."

# pg_dumpall contains database/role creation statements, so this is intentionally
# streamed into the postgres maintenance database rather than a single transaction.
rclone cat "${BACKUP_REMOTE%/}/$LATEST" \
    | gzip -dc \
    | sudo docker exec -i "$CONTAINER_NAME" psql -U "$DB_USER" -d postgres

echo "Restore completed: $LATEST"
echo "Next step: update Heroku DATABASE_URL hosts with /updatehost NEW_AWS_PUBLIC_IP"
