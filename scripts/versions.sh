#!/usr/bin/env bash
# Print the latest concrete versions as KEY=VALUE lines (for `env` / compose).
set -euo pipefail
NODE_MAJOR="${NODE_MAJOR:-22}"

echo "OPENCODE_VERSION=$(npm view @opencode/cli version)"
echo "CLAUDE_VERSION=$(npm view @anthropic-ai/claude-code version)"
echo "COPILOT_VERSION=$(npm view @github/copilot version)"
echo "PI_VERSION=$(npm view @mariozechner/pi-coding-agent version)"
# The releases/latest redirect avoids the GitHub API rate limit.
echo "UV_VERSION=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/astral-sh/uv/releases/latest | sed 's#.*/tag/v\{0,1\}##')"
echo "AGENT_VERSION=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/runepost/agent/releases/latest | sed 's#.*/tag/##')"
echo "YQ_VERSION=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/mikefarah/yq/releases/latest | sed 's#.*/tag/v\{0,1\}##')"
echo "NODE_VERSION=$(curl -fsSL https://nodejs.org/dist/index.json \
  | jq -r --arg m "v${NODE_MAJOR}." '[.[] | select(.version | startswith($m))][0].version | ltrimstr("v")')"
