#!/usr/bin/env bash
# Runs as root: match the agent user to the host UID/GID, optionally start
# cron, then drop privileges and exec the requested command.
set -euo pipefail

PUID="${PUID:-1000}"
PGID="${PGID:-1000}"
AGENT_HOME="/home/agent"

if [ "$(id -u)" -ne 0 ]; then
    # Started with `user:` set in compose; nothing we can remap.
    exec "$@"
fi

if [ "$PUID" -eq 0 ] || [ "$PGID" -eq 0 ]; then
    echo "entrypoint: refusing to run the agent as root (PUID/PGID must not be 0)" >&2
    exit 1
fi

# -o allows non-unique IDs, so host IDs that collide with a system
# account in the image (e.g. macOS gid 20 = dialout) still work.
[ "$(id -g agent)" -eq "$PGID" ] || groupmod -o -g "$PGID" agent
[ "$(id -u agent)" -eq "$PUID" ] || usermod  -o -u "$PUID" agent

# Fix ownership only when it is wrong, so large volumes aren't re-walked
# on every start. Never recurse into /workspace: it is the host's files.
if [ "$(stat -c %u:%g "$AGENT_HOME")" != "$PUID:$PGID" ]; then
    chown -R "$PUID:$PGID" "$AGENT_HOME"
fi
chown "$PUID:$PGID" /workspace 2>/dev/null || true

# Optional cron. Install a crontab for the agent from a mounted file
# (standard user crontab format, no user column), then start the daemon.
if [ "${ENABLE_CRON:-false}" = "true" ]; then
    if [ -f "${CRONTAB_FILE:-/config/crontab}" ]; then
        crontab -u agent "${CRONTAB_FILE:-/config/crontab}"
    fi
    cron
fi

exec gosu agent "$@"
