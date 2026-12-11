#!/usr/bin/env bash
# Make /workspace a git repository with one commit, so runepost can create
# task branches and worktrees. Safe to run again.
set -euo pipefail
cd "$(dirname "$0")"
if [ ! -d .git ]; then
  git init -q -b main
fi
# .runepost holds runepost's state; keep it out of the repo before the first commit.
grep -qxF '/.runepost/' .git/info/exclude 2>/dev/null || echo '/.runepost/' >> .git/info/exclude
if ! git rev-parse --verify -q HEAD >/dev/null; then
  git add -A
  git commit -q -m "Sandbox baseline"
fi
echo "sandbox ready: $(git rev-parse --short HEAD) on $(git branch --show-current)"
