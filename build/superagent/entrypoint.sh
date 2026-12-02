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

# Autonomous mode: Redis for locks, cron jobs per worktree (see docs/autonomous.md).
# The entrypoint stays PID 1's child so it can drain jobs on SIGTERM (docker stop).
if [ "${AUTO_ENABLED:-false}" = "true" ]; then
    RUN_DIR=/run/superagent
    mkdir -p "$RUN_DIR" "$AGENT_HOME/.superagent/logs"
    rm -f "$RUN_DIR/draining"
    # Cron starts jobs with an empty environment: snapshot ours for them.
    export WORKSPACE=/workspace
    export -p | grep -vE '^declare -x (PWD|OLDPWD|SHLVL|_)=' > "$RUN_DIR/env"
    chown -R "$PUID:$PGID" "$RUN_DIR" "$AGENT_HOME/.superagent"
    chmod 600 "$RUN_DIR/env"

    REDIS_PORT="${AUTO_REDIS_PORT:-6379}"
    gosu agent redis-server --daemonize yes --bind 127.0.0.1 --port "$REDIS_PORT" \
        --save "" --appendonly no --dir "$RUN_DIR" --logfile "$RUN_DIR/redis.log" >/dev/null
    for _ in $(seq 1 50); do
        redis-cli -p "$REDIS_PORT" ping >/dev/null 2>&1 && break
        sleep 0.2
    done
    redis-cli -p "$REDIS_PORT" ping >/dev/null 2>&1 || { echo "entrypoint: redis did not start" >&2; exit 1; }

    gosu agent /usr/local/bin/superagent-sync-cron
    cron

    # `daemon` = just keep the container (and the scheduler) alive.
    cmd=("$@"); [ "${1:-}" = "daemon" ] && cmd=(sleep infinity)
    gosu agent "${cmd[@]}" <&0 &
    child=$!
    drained=""
    drain() { [ -n "$drained" ] || { drained=1; superagent-ctl drain || true; }; }
    on_term() { kill -TERM "$child" 2>/dev/null || true; drain; }
    trap on_term TERM
    trap : INT       # Ctrl-C belongs to the foreground harness, not to us
    status=0
    while kill -0 "$child" 2>/dev/null; do wait "$child" || status=$?; done
    drain
    redis-cli -p "$REDIS_PORT" shutdown nosave >/dev/null 2>&1 || true
    exit "$status"
fi

# Optional cron. Install a crontab for the agent from a mounted file
# (standard user crontab format, no user column), then start the daemon.
if [ "${ENABLE_CRON:-false}" = "true" ]; then
    if [ -f "${CRONTAB_FILE:-/config/crontab}" ]; then
        crontab -u agent "${CRONTAB_FILE:-/config/crontab}"
    fi
    cron
fi

exec gosu agent "$@"
