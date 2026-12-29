#!/usr/bin/env bash
# Runs as root: match the agent user to the host UID/GID, optionally start
# cron, then run the requested command (or the runepost loop) as agent.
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

# `daemon` (= runepost run --watch) and `once` (= runepost run).
log_runepost=
case "${1:-}" in
    daemon)   set -- runepost run --watch; log_runepost=1 ;;
    once)     set -- runepost run; log_runepost=1 ;;
    runepost) [ "${2:-}" = "run" ] && log_runepost=1 ;;
esac

tailer=
if [ -n "$log_runepost" ]; then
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
elif [ "${ENABLE_CRON:-false}" = "true" ]; then
    # Optional cron. Install a crontab for the agent from a mounted file
    # (standard user crontab format, no user column), then start the daemon.
    if [ -f "${CRONTAB_FILE:-/config/crontab}" ]; then
        crontab -u agent "${CRONTAB_FILE:-/config/crontab}"
    fi
    cron
fi

# The entrypoint stays the command's parent so it decides what SIGTERM (docker
# stop) does: wait for every `runepost run` (the command itself, cron's, or one
# started with `docker exec`) and otherwise exit right away. An interactive
# shell ignores SIGTERM, so it needs a SIGHUP, or stop hangs for the whole
# stop_grace_period.
runs='^([^ ]*/)?runepost( --workdir[ =][^ ]+)? run( |$)'
stopping=
on_term() {
    stopping=1
    # Each process once: runepost must not see this as a second signal.
    for pid in $( { pgrep -f "$runs" || true; echo "$child"; } | sort -u); do
        kill -TERM "$pid" 2>/dev/null || true
    done
}
trap on_term TERM
trap : INT       # Ctrl-C belongs to the foreground process, not to us
# A background job would ignore Ctrl-C and read /dev/null without these.
( trap - INT QUIT; exec gosu agent "$@" ) <&0 &
child=$!

status=0
while [ -z "$stopping" ] && kill -0 "$child" 2>/dev/null; do
    status=0; wait "$child" || status=$?
done
if [ -n "$stopping" ]; then
    while pgrep -f "$runs" >/dev/null; do sleep 1; done
    case "$(cat "/proc/$child/comm" 2>/dev/null || true)" in
        bash|sh|dash) kill -HUP "$child" 2>/dev/null || true ;;
    esac
    status=0; wait "$child" || status=$?
fi
[ -z "$tailer" ] || kill "$tailer" 2>/dev/null || true
exit "$status"
