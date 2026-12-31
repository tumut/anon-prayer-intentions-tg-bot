#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/srv/intentions-bot"
COMPOSE_FILE="$APP_DIR/compose.prod.yml"
LOG_DIR="$APP_DIR/logs"
ARCHIVE_DIR="$LOG_DIR/archive"
STATE_FILE="$LOG_DIR/.last_good_tag"
LOG_RETENTION_DAYS="${LOG_RETENTION_DAYS:-90}"

cmd="${SSH_ORIGINAL_COMMAND:-}"
IFS=' ' read -r action tag extra <<< "$cmd" || true

if [[ "$action" != "deploy" || -z "${tag:-}" || -n "${extra:-}" ]]; then
    echo "Usage: deploy <40-char-commit-sha>" >&2
    exit 64
fi

if [[ ! "$tag" =~ ^[0-9a-f]{40}$ ]]; then
    echo "Invalid image tag: expected a 40-character lowercase commit SHA" >&2
    exit 64
fi

cd "$APP_DIR"

redact() {
    sed -E 's#bot[0-9]+:[A-Za-z0-9_-]+#bot<REDACTED>#g'
}

mkdir -p "$ARCHIVE_DIR"

prev_tag="$(cat "$STATE_FILE" 2>/dev/null || true)"
prev_tag="${prev_tag:-bootstrap}"

# Preserve current container logs before recreating the container.
if docker compose -f "$COMPOSE_FILE" ps -a -q bot 2>/dev/null | grep -q .; then
    ts="$(date -u +%Y%m%dT%H%M%SZ)"
    archive_file="$ARCHIVE_DIR/bot-$ts.log"
    if docker compose -f "$COMPOSE_FILE" logs --timestamps --no-color bot 2>/dev/null | redact > "$archive_file"; then
        echo "Archived previous logs to $archive_file"
    else
        rm -f "$archive_file"
    fi
fi

find "$ARCHIVE_DIR" -maxdepth 1 -type f -name 'bot-*.log' \
    -mtime +"$LOG_RETENTION_DAYS" -delete 2>/dev/null || true

rollback() {
    echo "Rolling back to $prev_tag" >&2
    if [[ -n "$prev_tag" ]]; then
        IMAGE_TAG="$prev_tag" docker compose -f "$COMPOSE_FILE" \
            up -d --no-build --remove-orphans bot >&2 || true
    fi
}

if ! IMAGE_TAG="$tag" docker compose -f "$COMPOSE_FILE" pull bot; then
    echo "Image pull failed for $tag; keeping current deployment" >&2
    exit 1
fi

if ! IMAGE_TAG="$tag" docker compose -f "$COMPOSE_FILE" \
    up -d --no-build --remove-orphans bot; then
    echo "Compose up failed for $tag" >&2
    rollback
    exit 1
fi

ready=0
for _ in {1..15}; do
    sleep 2
    logs="$(IMAGE_TAG="$tag" docker compose -f "$COMPOSE_FILE" \
        logs --no-color --tail=100 bot 2>/dev/null | redact || true)"
    if printf '%s\n' "$logs" | grep -q "ANONYMOUS INTENTIONS BOT: Ready"; then
        ready=1
        break
    fi
    if ! IMAGE_TAG="$tag" docker compose -f "$COMPOSE_FILE" \
        ps --status running --services 2>/dev/null | grep -qx bot; then
        printf '%s\n' "$logs" >&2
        break
    fi
done

if [[ "$ready" != 1 ]]; then
    echo "Health check failed for $tag; recent logs:" >&2
    IMAGE_TAG="$tag" docker compose -f "$COMPOSE_FILE" \
        logs --no-color --tail=100 bot 2>/dev/null | redact >&2 || true
    rollback
    exit 1
fi

printf '%s\n' "$tag" > "$STATE_FILE.tmp"
mv "$STATE_FILE.tmp" "$STATE_FILE"

IMAGE_TAG="$tag" docker compose -f "$COMPOSE_FILE" \
    ps --format '{{.Name}} {{.Status}}'
echo "Deployed $tag successfully"
