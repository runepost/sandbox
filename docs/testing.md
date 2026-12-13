# Test sandbox

The sandbox is the separate `superagent-sandbox` repository, expected next to this one (`../superagent-sandbox`; override with `SANDBOX_DIR` in `.env`). It is a small Node project (no dependencies, `make check` runs lint and tests) with a complete `.runepost/` folder. [`compose.test.yaml`](../compose.test.yaml) mounts it at `/workspace` in a separate container with its own login volume (`test-home`), so you can exercise flows without touching a real project, SSH keys or git config.

The sandbox's `.runepost/` holds the config, flows and prompts (tracked in the sandbox repo). Runepost keeps its own state in `.runepost/run/` and your local overrides in `.runepost/config.local.yaml`; both are excluded from git by `./setup.sh` (or `runepost validate --fix`).

## Run it

Clone the sandbox once (its GitHub issues are also the test tasks, so use a repo you can create throwaway issues in):

```bash
git clone git@github.com:<you>/superagent-sandbox.git ../superagent-sandbox
```

You need a throwaway GitHub repo for the issues (the task sources are GitHub and ClickUp) and an image: `make build`, or the published one is pulled automatically.

1. Put `GITHUB_TOKEN` (triage or write on that repo) in `.env`, plus `ANTHROPIC_API_KEY`, or log in once with `claude` in the container. `GH_TOKEN` is only needed for the `quickfix` flow's pull-request step (see Notes), and for copilot.
2. Edit `.runepost/config.yaml` in the sandbox (put your overrides in `.runepost/config.local.yaml`): `sources.github.repo` and `sources.github.assignee`.
3. `make test-up`. This makes sure the sandbox is a git repo (`setup.sh`, idempotent) and opens a shell:

```bash
runepost validate           # config, 5 flows, token, harness binaries
runepost run                # one pass
runepost run --watch        # keep polling (or `make test-daemon` from the host)
runepost status
```

Reset task state (tasks, worktrees; keeps config, flows and logins): `make test-reset`.

## Flows

Create an issue, assign it to yourself, and add the label `superagent-test` (the machine tag, from `machine-name` in the config) and `flow:<name>`.

| Flow | Shows | Cost |
|------|-------|------|
| `check` | `builtin: run` only (lint, test) plus `builtin: rebase`; the whole plumbing, no agent | free |
| `quickfix` | fix, tests (loop back on failure), an AI review that can send the work back to the fix step, rebase, then a `claude/pr` step that pushes the branch and opens a pull request | low |
| `feature` | spec with `approval: always`, fallback chain `opencode` then `claude`, persistent worktree, `can-goto`, `on-error: ask` | high |
| `research` | `worktree: none` (no git), `approval: always` on the summary | low |
| `multi-harness` | opencode builds, copilot and claude review; retries, backward jumps, fallbacks | high |

Suggested order: `check` first (proves labels, worktree, commit and rebase work), then `quickfix`, then whatever you want to evaluate. Example issue for `quickfix`: "slugify should truncate at 50 characters".

Steer a task: remove the `needs-user` label to hand it back, move the `status:` label to jump steps, add comments for the agent to read. Step instructions are in `.runepost/prompts/<step-id>.md` in the sandbox.

## Notes

- The sandbox config runs claude with `--dangerously-skip-permissions` and copilot with `--allow-all-tools`. That is acceptable because only the sandbox is mounted. Do not copy it to a setup with real credentials.
- runepost itself never pushes. The `quickfix` flow's last step runs the `pr` agent, which pushes the task branch and opens a pull request; it needs `GH_TOKEN` (fine-grained, `contents: write` and `pull requests: write` on the sandbox repo) in `.env`. Without it the step asks you with `request_user`. Other flows leave the branch local; look at them with `git -C ../superagent-sandbox branch`.
- Status label names are unique across flows (`check-*`, `quickfix-*`, ...), as Runepost requires.
