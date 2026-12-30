# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# Versions. Everything that changes lives here so layers cache well.
# Pin "latest" to an exact version for reproducible builds, e.g.
#   docker compose build --build-arg CLAUDE_VERSION=2.0.0
# Changing one ARG only invalidates the layers that use it.
# ---------------------------------------------------------------------------
ARG NODE_VERSION=22
ARG UV_VERSION=latest
ARG YQ_VERSION=latest

ARG OPENCODE_VERSION=latest
ARG CLAUDE_VERSION=latest
ARG COPILOT_VERSION=latest
ARG PI_VERSION=latest

# The `runepost` binary is built and released from its own repository
# (github.com/runepost/agent) and downloaded here. AGENT_VERSION is a release
# tag such as v1.2.3, or "latest".
ARG AGENT_REPO=runepost/agent
ARG AGENT_VERSION=latest

# Source stages for node and uv, copied into the Debian base below.
FROM node:${NODE_VERSION}-trixie-slim AS node
FROM ghcr.io/astral-sh/uv:${UV_VERSION} AS uv

# The runepost binary: a static linux release asset named
# runepost-linux-<arch> (amd64, arm64). To test an unreleased build, put a
# file named `runepost` in a directory and build with
#   --build-context agent-dl=/path/to/that/dir
FROM debian:trixie-slim AS agent-dl
ARG TARGETARCH
ARG AGENT_REPO
ARG AGENT_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
RUN if [ "$AGENT_VERSION" = "latest" ]; then path="latest/download"; else path="download/$AGENT_VERSION"; fi \
 && curl -fsSL -o /runepost "https://github.com/${AGENT_REPO}/releases/${path}/runepost-linux-${TARGETARCH}" \
 && chmod +x /runepost

# yq (mikefarah): superagent-doctor reads the flows and config with it.
FROM debian:trixie-slim AS yq-dl
ARG TARGETARCH
ARG YQ_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
RUN if [ "$YQ_VERSION" = "latest" ]; then path="latest/download"; else path="download/v${YQ_VERSION#v}"; fi \
 && curl -fsSL -o /yq "https://github.com/mikefarah/yq/releases/${path}/yq_linux_${TARGETARCH}" \
 && chmod +x /yq

# ---------------------------------------------------------------------------
# Base: Debian trixie slim
# ---------------------------------------------------------------------------
FROM debian:trixie-slim

ARG OPENCODE_VERSION
ARG CLAUDE_VERSION
ARG COPILOT_VERSION
ARG PI_VERSION

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8

# System packages (rarely change -> early layer).
#   git, curl, cron       : requested
#   gosu                  : drop root -> agent in the entrypoint
#   ca-certificates       : TLS for curl/npm/git
#   openssh-client        : git over ssh
#   ripgrep, jq, less, procps : tools the harnesses lean on
#   make                  : flows run `make check` and friends
#   gh                    : agents that push a branch and open a pull request
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        ca-certificates curl git gh cron gosu openssh-client make \
        ripgrep jq less procps \
 && rm -rf /var/lib/apt/lists/*

# Node + npx (npm is needed to install the harnesses) and uv + uvx.
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx
COPY --from=uv /uv /uvx /usr/local/bin/

# Harnesses: one layer, one npm cache wipe.
#   opencode -> @opencode/cli (2.x; opencode-ai is the old 1.x line)
#   claude   -> @anthropic-ai/claude-code
#   copilot  -> @github/copilot
#   pi       -> @mariozechner/pi-coding-agent
RUN npm install -g --no-fund --no-audit \
        "@opencode/cli@${OPENCODE_VERSION}" \
        "@anthropic-ai/claude-code@${CLAUDE_VERSION}" \
        "@github/copilot@${COPILOT_VERSION}" \
        "@mariozechner/pi-coding-agent@${PI_VERSION}" \
 && npm cache clean --force \
 && rm -rf /root/.npm /tmp/*

# The unprivileged user. UID/GID 1000 is only a default; the entrypoint
# remaps it to match the host (PUID/PGID) at container start.
RUN groupadd --gid 1000 agent \
 && useradd --uid 1000 --gid agent --create-home --shell /bin/bash agent \
 && mkdir -p /workspace \
 && chown agent:agent /workspace

COPY build/superagent/entrypoint.sh /usr/local/bin/entrypoint.sh
COPY build/superagent/doctor.sh /usr/local/bin/superagent-doctor
COPY build/superagent/as-agent.sh /usr/local/lib/as-agent
COPY --from=agent-dl /runepost /usr/local/bin/runepost
COPY --from=yq-dl /yq /usr/local/bin/yq
RUN chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/superagent-doctor \
 && mkdir -p /config

# Make `docker exec` act as agent, not root: interactive bash switches user
# (HOME is /home/agent even for root, so this has to be the system bashrc),
# and commands run directly go through the as-agent wrapper.
RUN chmod +x /usr/local/lib/as-agent \
 && for c in claude opencode copilot pi runepost superagent-doctor git gh node npm npx uv uvx make; do \
        ln -s ../lib/as-agent "/usr/local/sbin/$c"; \
    done \
 && printf '%s\n' \
        'if [ "$(id -u)" -eq 0 ] && [ -z "${SUPERAGENT_ROOT:-}" ]; then exec gosu agent bash; fi' \
        >> /etc/bash.bashrc

# Global installs are owned by root, so in-place self-updates cannot work.
# Update by rebuilding with a new *_VERSION build arg instead.
ENV DISABLE_AUTOUPDATER=1 \
    HOME=/home/agent

# Paths that hold state and should be volumes (see compose.yaml):
#   /workspace   the project the agents work on (runepost state: /workspace/.runepost)
#   /home/agent  logins, sessions, settings, caches of every harness
#                (~/.claude, ~/.claude.json, ~/.config/opencode,
#                 ~/.local/share/opencode, ~/.copilot, ~/.pi, ~/.cache/uv)
VOLUME ["/workspace", "/home/agent"]
WORKDIR /workspace

# Starts as root so it can remap UID/GID and start cron, then execs as agent.
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["bash"]
