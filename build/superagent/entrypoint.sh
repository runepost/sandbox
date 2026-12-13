#!/usr/bin/env bash
# Runs as root: match the agent user to the host UID/GID, optionally start
# cron or the runepost loop, then drop privileges and exec the requested command.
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

# `daemon` (= runepost run --watch), `once` (= runepost run) and `runepost run`
# start the runepost loop. The entrypoint stays PID 1's child so SIGTERM
# (docker stop) reaches it: the first signal drains running steps, a second
# one aborts them (they resume on the next start).
if [ "${1:-}" = "daemon" ] || [ "${1:-}" = "once" ] || { [ "${1:-}" = "runepost" ] && [ "${2:-}" = "run" ]; }; then
    case "$1" in
        daemon) set -- runepost run --watch ;;
        once)   set -- runepost run ;;
    esac
    shift   # drop "runepost"; the binary is called by absolute path below
    # runepost writes its log to a file, not to stdout. Stream it so errors
    # (failed pickups, failed steps) show up in `docker logs`.
    runepost_log="$AGENT_HOME/.local/state/runepost/runepost.log"
    gosu agent mkdir -p "$(dirname "$runepost_log")"
    gosu agent touch "$runepost_log"
    gosu agent tail -n 0 -F "$runepost_log" &
    tailer=$!
    # Report anything that would stop the flows from running (static checks
    # only: no tokens spent). Run `superagent-doctor` for the full check.
    gosu agent /usr/local/bin/superagent-doctor --quick || true
    gosu agent /usr/local/bin/runepost "$@" <&0 &
    child=$!
    on_term() { kill -TERM "$child" 2>/dev/null || true; }
    trap on_term TERM
    trap : INT       # Ctrl-C belongs to the foreground process, not to us
    status=0
    while kill -0 "$child" 2>/dev/null; do wait "$child" || status=$?; done
    kill "$tailer" 2>/dev/null || true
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
