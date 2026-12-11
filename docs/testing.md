# Test sandbox

`./test` is a small Node project (no dependencies, `make check` runs lint and tests) with a complete `.runepost/` folder. [`compose.test.yaml`](../compose.test.yaml) mounts it at `/workspace` in a separate container with its own login volume (`test-home`), so you can exercise flows without touching a real project, SSH keys or git config.

## Run it

You need a throwaway GitHub repo for the issues (the task sources are GitHub and ClickUp) and an image: `make build`, or the published one is pulled automatically.

1. Put `GITHUB_TOKEN` (triage or write on that repo) in `.env`, plus `ANTHROPIC_API_KEY`, or log in once with `claude` in the container. `GH_TOKEN` is optional (the sandbox never pushes).
2. Edit `test/.runepost/config.yaml`: `sources.github.repo` and `sources.github.assignee`.
3. `make test-up`. This prepares `test/` as a git repo (`setup.sh`, idempotent) and opens a shell:

```bash
runepost validate           # config, 5 flows, token, harness binaries
runepost run                # one pass
runepost run --watch        # keep polling (or `make test-daemon` from the host)
runepost status
```

Reset everything (repo, tasks, worktrees; keeps config, flows and logins): `make test-reset`.

## Flows

Create an issue, assign it to yourself, and add the label `superagent-test` (the machine tag, from `machine-name` in the config) and `flow:<name>`.

| Flow | Shows | Cost |
|------|-------|------|
| `check` | `builtin: run` only (lint, test) plus `builtin: rebase`; the whole plumbing, no agent | free |
| `quickfix` | one agent step, tests that loop back on failure (`on-fail`) | low |
| `feature` | spec with `approval: always`, fallback chain `opencode` then `claude`, persistent worktree, `can-goto`, `on-error: ask` | high |
| `research` | `worktree: none` (no git), `approval: always` on the summary | low |
| `multi-harness` | opencode builds, copilot and claude review; retries, backward jumps, fallbacks | high |

Suggested order: `check` first (proves labels, worktree, commit and rebase work), then `quickfix`, then whatever you want to evaluate. Example issue for `quickfix`: "slugify should truncate at 50 characters".

Steer a task: remove the `needs-user` label to hand it back, move the `status:` label to jump steps, add comments for the agent to read. Step instructions are in `test/.runepost/prompts/<step-id>.md`.

## Notes

- The sandbox config runs claude with `--dangerously-skip-permissions` and copilot with `--allow-all-tools`. That is acceptable because only `./test` is mounted. Do not copy it to a setup with real credentials.
- Task branches are created in `test/` and are never pushed; look at them with `git -C test branch`.
- Status label names are unique across flows (`check-*`, `quickfix-*`, ...), as Runepost requires.
