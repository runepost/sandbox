# Test sandbox

A tiny Node project (no dependencies) plus a ready-made `.runepost/` folder. It is mounted at `/workspace` by [`compose.test.yaml`](../compose.test.yaml) so you can try superagent without touching a real project.

```bash
make test-up        # from the repo root: prepares the sandbox repo, opens a shell in the test container
runepost validate
```

Full walkthrough: [docs/testing.md](../docs/testing.md).

| Path | What |
|------|------|
| `src/`, `tests/` | the project the agents work on. `make test` (inside) must pass |
| `.runepost/config.yaml` | GitHub Issues source, worktrees inside the mount, claude/opencode/copilot enabled |
| `.runepost/flows/` | five flows, from free to full-price (see the docs) |
| `.runepost/prompts/` | extra instructions per step id |
| `setup.sh` | idempotent: `git init` + first commit, so runepost has a repo to branch from |
