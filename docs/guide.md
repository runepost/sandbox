# Guide

Everything the [quick start](../README.md#quick-start) skips. Runepost's own reference (config keys, flows, steps, MCP tools) lives in the [runepost/agent](https://github.com/runepost/agent) repository; this page covers what is specific to the container.

## How the pieces fit

| Where | What |
|-------|------|
| `/workspace` | your project, bind-mounted from the host |
| `/workspace/.runepost/` | config, flows, prompts, task files, locks, worktrees. Created by `runepost init`, git-ignored through the repo's `info/exclude` |
| `/home/agent` | named volume `agent-home`: harness logins, sessions, caches. Survives `docker compose down`; `down -v` wipes it |
| `/config/crontab` | optional crontab (see [Cron](#cron)) |

Runepost config and state live in the project, so they are visible on the host and move with the project. Nothing else needs mounting.

Container user: `PUID`/`PGID` in `.env` map the `agent` user to your host user so files in the project stay yours. Never `0`.

## Task sources

GitHub Issues and ClickUp. Configure exactly one under `sources:` in `.runepost/config.yaml`; the token comes from the environment variable named by `token-env` (`GITHUB_TOKEN`, `CLICKUP_TOKEN`), which the compose files forward from `.env`.

- **GitHub:** the token needs triage or write access. Everything is labels: `machine-tag` claims an issue, `status:<name>` shows the step, `needs-user` means it is your turn. Closing the issue is "done".
- **ClickUp:** needs a list with a status per step and a dropdown custom field for the "your turn" marker. Put the field id in `sources.clickup.turn.id`.

Runepost removes the source token from the harnesses' environment, so an agent can never edit the tracker itself. Select a flow with a `flow:<name>` label on the task; with one flow it is automatic, otherwise `orchestrator.flow` decides.

## Harnesses

The loop can drive `claude`, `opencode` and `copilot` (a step names them as `claude/<agent>/<model>`). `pi` is in the image for interactive use only. Log in once, interactively, for every harness your flows use:

```bash
docker compose run --rm superagent claude
docker compose run --rm superagent opencode auth login
docker compose run --rm superagent copilot
```

Or pass keys instead: uncomment `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `GEMINI_API_KEY` or `OPENROUTER_API_KEY` in the compose file and set them in `.env`.

**Permissions.** Runepost adds no skip-permission flags. A headless run cannot answer prompts, so choose per harness in `.runepost/config.yaml`:

```yaml
harness:
  claude:
    parallel: 2
    args: ["--permission-mode", "acceptEdits"]     # or ["--dangerously-skip-permissions"]
```

`--dangerously-skip-permissions` is reasonable here because the container is the sandbox, but only if the project is all it can reach. Do not combine it with mounted SSH keys or broad tokens.

Share host settings, agents and skills with the optional mounts in the compose file (for example `~/.claude/settings.json`).

## Git access

Runepost commits to task branches inside the container and never pushes. To push yourself from the host, nothing is needed. To let the agents push and open PRs, set a narrow `GH_TOKEN` (push feature branches, open PRs, no merge) and use HTTPS, or uncomment the `~/.ssh` mount.

Worktrees: the default `repo.worktrees-dir` (`../{repo}-worktrees`) is outside the mount and not writable in the container. Use `.runepost/worktrees` (inside the project, already ignored). Worktrees record absolute paths; if you also use them from the host, run `docker compose exec -u agent superagent git worktree repair` once.

## MCP servers

`uvx` and `npx` are installed, so any MCP server distributed through either works in every harness. Configure them in the harness settings (stored in `agent-home`, or mounted from the host). Runepost injects its own MCP server per run for the routing tools (`reject`, `goto_step`, `request_user`, ...).

Set up [MakeMCP](https://github.com/Runepost/makemcp) with a Makefile in your project so agents can run project commands in other containers (lint, migrations, tests in a dev container).

## Running permanently

```bash
docker compose run --rm -d superagent daemon     # ad hoc
```

Or uncomment `command: ["daemon"]` in the compose file and `docker compose up -d`. `daemon` is `runepost run --watch`; `once` is a single pass (`runepost run`).

```bash
docker compose exec -u agent superagent runepost status
docker compose logs -f superagent
```

`docker compose stop` lets running steps finish (grace period 2 h); a second signal aborts them and they resume at the next start. Ctrl-C of a foreground run is safe for the same reason.

## Cron

Set `ENABLE_CRON: "true"`, create a standard user crontab (no user column), and uncomment its mount (`./config/crontab:/config/crontab:ro`). It is installed for `agent` at start, except for `daemon`/`once`.

## Is it ready? `superagent-doctor`

One command that says whether the daemon can really run the flows:

```bash
make doctor                                   # full check, incl. a tiny live prompt per harness
docker compose exec -u agent superagent superagent-doctor --quick   # no tokens spent
```

It is not tied to a project: it reads `.runepost/config.yaml` (merged with `config.local.yaml`) and every flow, collects each harness definition string (`harness/agent/model`, from step `agent:` chains and `orchestrator.flow`) and checks `runepost validate`, that each harness is supported, installed (honouring `harness.<name>.command`) and logged in, that each agent and the skills it lists exist, that each harness has a project MCP config (`.mcp.json` for claude, `opencode.json` or `.opencode/opencode.json` for opencode) and that none of them lists a server named `runepost`, and that the commands of `builtin: run` steps are installed. runepost's own MCP server (`post_comment`, `reject`, `goto_step`, `request_user`) is added to every run automatically, with a fresh URL and token each time, so it is never written into a project config; those files are only for the other MCP servers your agents need. In full mode it also runs every definition once with a tiny prompt, exactly as runepost starts it (same `--agent`, `--model` and `harness.<name>.args`), so `READY` means it will actually run. Failures name the flows and steps that need the missing piece. The quick variant runs at every container start, so `docker compose logs` shows the same report.

## Troubleshooting

| Symptom | Check |
|---------|-------|
| `runepost validate` fails on `harness binary ... not found` | a harness named in a flow is not in the image; fix the flow or the image |
| 401 from GitHub | token missing in `.env`, or wrong variable name vs `token-env` |
| Issue is never picked up | assigned to `assignee`? has the `machine-tag` label? `machine-name` is not the random container id? |
| `another run holds the lock` | `runepost status`; only `runepost unlock <name>` a lock whose pid is dead |
| Files in the project owned by root | `PUID`/`PGID` missing in `.env` |
| A harness asks to log in again | `agent-home` volume was removed (`down -v`) |
| `git worktree add` permission denied | `repo.worktrees-dir` points outside the mount |
