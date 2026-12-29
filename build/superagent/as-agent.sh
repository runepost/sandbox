#!/bin/sh
# `docker exec` uses the image's user, which has to stay root for the
# entrypoint. This is linked into /usr/local/sbin (ahead of the real commands
# on PATH) so that root runs them as agent. `-e SUPERAGENT_ROOT=1` opts out.
# Must stay #!/bin/sh: the entrypoint runs through `env bash`.
name="${0##*/}"
for bin in "/usr/local/bin/$name" "/usr/bin/$name"; do
    [ -x "$bin" ] && break
done
if [ "$(id -u)" -eq 0 ] && [ -z "${SUPERAGENT_ROOT:-}" ]; then
    exec gosu agent "$bin" "$@"
fi
exec "$bin" "$@"
