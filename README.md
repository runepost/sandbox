# Superagent

One container with four coding-agent harnesses, and an optional autonomous mode that works through [superflow](.claude/skills/superflow/SKILL.md) tasks on its own.

| Harness | Command | npm package |
|---------|---------|-------------|
| Claude Code | `claude` | `@anthropic-ai/claude-code` |
| OpenCode | `opencode` | `opencode-ai` |
| GitHub Copilot CLI | `copilot` | `@github/copilot` |
| Pi | `pi` | `@mariozechner/pi-coding-agent` |

Also in the image: Debian trixie, Node 22 (`node`, `npm`, `npx`), `uv`/`uvx`, git, ripgrep, jq, openssh-client, cron and Redis. Agents run as an unprivileged user (`agent`) that is remapped to your host UID/GID, so files in your project stay yours.

- [Quick start](#quick-start)
- [Configuration](#configuration)
- [Logging in and API keys](#logging-in-and-api-keys)
- [Volumes](#volumes)
- [Building and versions](#building-and-versions)
- [Autonomous mode](#autonomous-mode)
- [Plain cron (without autonomous mode)](#plain-cron-without-autonomous-mode)
- [Troubleshooting](#troubleshooting)
- [Repository layout](#repository-layout)

## Quick start

Requirements: Docker with Compose v2.

```bash
# 1. Let files written in the container belong to you (or put these in .env)
export PUID=$(id -u) PGID=$(id -g)

# 2. Build locally (or pull ghcr.io/nerdbynature/superagent:latest)
make build

# 3. Shell in the container, with this directory mounted at /workspace
docker compose run --rm superagent

# ...or go straight into a harness
docker compose run --rm superagent claude
```

`compose.yaml` mounts the directory it lives in as `/workspace`. To work on another project, point the first volume (`./:/workspace`) at it.

Note: bash does not export `UID`, so use `PUID`/`PGID`.

## Configuration

All settings are environment variables in `compose.yaml`. Put your values in a `.env` file next to it, or export them in your shell.

| Variable | Default | Purpose |
|----------|---------|---------|
| `PUID`, `PGID` | `1000` | Host user and group for the `agent` user. Must not be 0. |
| `GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL` | `Superagent`, `superagent@localhost` | Git identity inside the container (also used as committer). |
| `ENABLE_CRON`, `CRONTAB_FILE` | `false`, `/config/crontab` | Plain cron, see [below](#plain-cron-without-autonomous-mode). |
| `AUTO_*` | | [Autonomous mode](#autonomous-mode). |
| `*_VERSION` | `latest` | Build arguments, see [Building and versions](#building-and-versions). |

Optional mounts in `compose.yaml` (commented out): `~/.gitconfig` and `~/.ssh` (read-only, must be readable by `PUID`/`PGID`), your host Claude or OpenCode settings, a crontab, and the autonomous routing file.

`init: true` is set so cron and harness child processes are reaped, and `no-new-privileges` is on. The entrypoint starts as root only to remap the user and start services, then drops to `agent` with `gosu`.

## Logging in and API keys

Either log in interactively once, or pass keys.

- **Interactive:** run the harness (`claude`, `opencode auth login`, `copilot`, `pi`) and log in. Credentials are stored in the `agent-home` volume and survive restarts. `docker compose down -v` wipes them.
- **API keys:** uncomment what you use in `compose.yaml`: `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `GEMINI_API_KEY`, `OPENROUTER_API_KEY`, `GH_TOKEN` (Copilot, and the GitHub CLI for the GitHub task adapter).

Autonomous mode runs headless, so log in once with `docker compose run --rm superagent claude` before enabling it. For the ClickUp adapter, also authenticate the ClickUp MCP server in that session.

## Volumes

| Path | Holds |
|------|-------|
| `/workspace` | The project the agents work on (bind mount of your directory). |
| `/home/agent` | Named volume `agent-home`: logins, sessions, settings, caches of every harness, and autonomous logs. |

## Building and versions

```bash
make versions            # print the latest exact version of each tool
make build               # host architecture, loaded into local docker, tags {year}.{week} and latest
make build PUSH=1        # linux/amd64 + linux/arm64, pushed to the registry
```

Plain `docker compose build` also works and uses the `:-latest` defaults. To pin a tool:

```bash
docker compose build --build-arg CLAUDE_VERSION=2.0.0
```

Changing one version only rebuilds that layer. Global installs are root-owned, so harnesses cannot self-update (`DISABLE_AUTOUPDATER=1`); rebuild instead.

**CI:** [.github/workflows/build.yml](.github/workflows/build.yml) builds and pushes `ghcr.io/nerdbynature/superagent` every Friday 21:00 UTC (or manually), then deletes weekly tags older than the last 26. The cleanup job needs a `PACKAGES_TOKEN` secret (classic PAT with `read:packages` and `delete:packages`).

## Autonomous mode

Cron starts one job per git worktree. Each job asks superflow for the open task closest to done and runs it in a harness as `/superflow {task-id} {step}`. Redis (inside the container) provides the locks. A separate intake job pulls new tickets from ClickUp or GitHub.

Full spec: [docs/autonomous.md](docs/autonomous.md).

### Prerequisites

1. The project uses [superflow](.claude/skills/superflow/SKILL.md): it lives in `/workspace/.claude/skills/superflow` (commit it, or mount it there), with its state in the vault folder mounted at `/workspace/superflow` (see [Obsidian vault](#obsidian-vault)).
2. Worktrees live under `AUTO_WORKTREE_PATH` (default `.ai/worktrees`), e.g. `git worktree add .ai/worktrees/alpha -b agent-alpha`.
3. You are logged in to the harnesses you route to (see above).
4. Worktrees work inside the container. Git stores absolute host paths in a worktree's `.git` file, so for worktrees created on the host run `docker compose exec -u agent superagent git worktree repair` once (or create them inside the container). Until then jobs log `fatal: not a git repository`.

### Start

```bash
AUTO_ENABLED=true docker compose run --rm -d superagent daemon
```

or set `command: ["daemon"]` in `compose.yaml` and use `docker compose up -d`. `daemon` keeps the container (and scheduler) alive. Without `daemon`, the scheduler runs for as long as the command you gave (for example a shell) lives.

> **Safety.** Autonomous mode is off by default because it spends money and edits your files unattended. Claude runs with `--dangerously-skip-permissions` inside the container; the mounted workspace is the blast radius. The PR step is never automatic: it always waits for you.

### How a tick works

```
cron (every AUTO_INTERVAL_MINUTES, per worktree)
  └─ superagent-tick <worktree>
       1. take lock:wt:<worktree>          (one run per worktree)
       2. open-tasks.sh --next-autonomous-task  → {"task_id": …, "step": …}
       3. take lock:task:<id>              (one run per task across worktrees)
       4. route()                          (your step → harness/model rules)
       5. run_harness → takes slot:<harness>:<n> (≤ AUTO_<HARNESS>_PARALLEL)
          └─ claude -p "/superflow <id> <step>" …
```

The next task is the one furthest along in the workflow (review > test > code > plan > spec), tasks with new user comments before ready ones. It never returns the PR step or a task active in another workdir. A superflow task phase only becomes runnable once you approved the previous one (`for-agent: true`), or an [auto-advance](.claude/skills/superflow/SKILL.md) rule applies.

Locks are Redis `SET NX EX` keys with a 120 s TTL and a 30 s heartbeat that stops when the job dies, so a crashed job frees its locks within two minutes. A failed harness run puts that task in a 15-minute cooldown so it cannot starve other tasks.

### Settings

| Variable | Default | Purpose |
|----------|---------|---------|
| `AUTO_ENABLED` | `false` | Master switch. Owns the agent's crontab (`CRONTAB_FILE` is ignored). |
| `AUTO_WORKTREE_PATH` | `.ai/worktrees` | Where worktrees live. Relative to `/workspace`, or absolute. |
| `AUTO_INTERVAL_MINUTES` | `5` | Worktree job frequency. |
| `AUTO_CLAUDE_PARALLEL` `AUTO_OPENCODE_PARALLEL` `AUTO_COPILOT_PARALLEL` `AUTO_PI_PARALLEL` | `1` | Max concurrent runs per harness. `0` disables it. |
| `AUTO_<HARNESS>_ARGS` | empty | Extra CLI flags for a harness, e.g. `AUTO_CLAUDE_ARGS="--max-turns 200"`. |
| `AUTO_FAIL_COOLDOWN` | `900` | Seconds a failed task is skipped. |
| `AUTO_SHUTDOWN_TIMEOUT` | `7200` | Max seconds to wait for jobs on shutdown. Keep ≤ `stop_grace_period`. |
| `AUTO_ROUTES_FILE` | `/config/autonomous.sh` | Routing overrides. |
| `AUTO_LOG_DIR` | `/home/agent/.superagent/logs` | Per-run logs and `cron.log`. |
| `AUTO_REDIS_PORT` | `6379` | Internal Redis port (127.0.0.1 only, no persistence). |

### Routing: which harness and model per step

The default sends every step to `claude`. To change it, copy [autonomous.sh](build/superagent/autonomous/autonomous.sh) to `config/autonomous.sh`, uncomment the mount in `compose.yaml`, and edit `route()`:

```bash
route() {
  case "$STEP" in
    spec|plan) run_harness claude haiku ;;
    code)      run_harness opencode anthropic/claude-sonnet-4-5 ;;
    review)    run_harness copilot ;;
    *)         run_harness claude ;;
  esac
}
```

Available in `route()`: `STEP`, `TASK_ID`, `PROMPT`, `WORKTREE`, `WORKTREE_PATH`, `TASK_JSON`. `run_harness <claude|opencode|copilot|pi> [model]` starts the harness unless it is disabled or at its parallel limit (then it returns 75 and nothing runs this tick). The command lines per harness are in [lib.sh](build/superagent/autonomous/lib.sh); the flags for OpenCode, Copilot and Pi are defaults you may need to adjust with `AUTO_<HARNESS>_ARGS`.

### Intake: new tickets and the `turn-user` tag

Set these to also pick up new tickets:

| Variable | Default | Purpose |
|----------|---------|---------|
| `AUTO_ASSIGNEE` | | The assignee to fetch tickets for. |
| `AUTO_MACHINE_NAME` | | Tag (ClickUp) or label (GitHub) that marks tickets for this machine. |
| `AUTO_TURN_TAG` | `turn-user` | Tag/label that means "waiting for the user". |
| `AUTO_INTAKE_INTERVAL_MINUTES` | `10` | Intake job frequency. |
| `AUTO_INTAKE_MODEL` | `haiku` | Model for the intake run. |

One extra job runs `/superflow intake` with a cheap model. It lists open tickets assigned to `AUTO_ASSIGNEE` with the tag `AUTO_MACHINE_NAME`, and creates a task for each ticket that has none. It only captures them: you still approve every task.

Every task update is mirrored to the ticket: status (per your mapping) and the tag `turn-user`, which is set while the task waits for you and removed when the agent has it again. A developer filters on **assignee + machine tag + `turn-user`** to see everything that needs attention.

### Operating it

```bash
docker compose exec superagent superagent-ctl status   # running locks, slots, cooldowns
docker compose exec superagent superagent-ctl drain    # stop taking work, wait for running jobs
docker compose stop                                    # same drain, then exits (grace period 2h)
```

Graceful shutdown: on `docker compose stop`, cron is stopped, no new job starts, and running jobs finish (up to `AUTO_SHUTDOWN_TIMEOUT`). Docker waits `stop_grace_period` (2h) before killing; raise both for longer runs.

Logs, inside the container (persisted in the `agent-home` volume):

```
~/.superagent/logs/cron.log                       tick and sync output
~/.superagent/logs/<worktree>/<task>-<step>-<timestamp>.log   one file per harness run
```

### Using the scanner by hand

```bash
bash .claude/skills/superflow/scripts/open-tasks.sh                          # table of all tasks
bash .claude/skills/superflow/scripts/open-tasks.sh --next-autonomous-task   # best task as JSON, exit 1 if none
bash .claude/skills/superflow/scripts/open-tasks.sh --next-autonomous-task --exclude abc123,def456
```

## Plain cron (without autonomous mode)

For your own scheduled jobs: create `config/crontab` (standard user crontab, no user column), mount it, and enable cron.

```cron
0 9 * * 1-5  cd /workspace && claude -p "summarise open TODOs" >> ~/cron.log 2>&1
```

```yaml
# compose.yaml
environment:
  ENABLE_CRON: "true"
volumes:
  - ./config/crontab:/config/crontab:ro   # create the file first, or Docker makes a directory
```

Not combinable with `AUTO_ENABLED=true`, which writes its own crontab.

## Obsidian vault

All projects report to one Obsidian vault. superflow keeps its state in a folder per project and nothing is tracked in git or symlinked:

```
{vault}/
  macbook/                        host
    projects/
      cottoncast-studio/          project/repo  <- SUPERFLOW_DIR, mounted at /workspace/superflow
        task-{id}.md              task file: frontmatter (status, for-agent, project, …) + links to its phase files
        tasks/task-{id}/          02-SPEC.md … 07-PR.md, attachments/
        archive/                  finished tasks
      cottoncast-studio.base      a Base over the task files (filter on status, for-agent, workdir, …)
```

Set `SUPERFLOW_DIR` (shell or `.env`) to the project folder; compose mounts it at `/workspace/superflow`, so the repo always sees it at `superflow/`. superflow adds `/superflow/` to `.git/info/exclude` itself. Without it, `./superflow` is used. Create the folder first, otherwise Docker creates it as root.

Migrating from the old layout (`.ai/tasks/{id}/01-TASK.md` plus `superflow/{project}/` symlinks): `bash .claude/skills/superflow/scripts/workspace.sh migrate`, then add `project:` and a *Files* section to each task file (superflow does this on the next switch). Worktrees stay under `.ai/worktrees`.

## Troubleshooting

| Symptom | Likely cause |
|---------|--------------|
| Files in the project are owned by the wrong user | `PUID`/`PGID` not set to your host IDs. |
| `entrypoint: refusing to run the agent as root` | `PUID` or `PGID` is `0`. |
| Cron job does nothing | `ENABLE_CRON`/`AUTO_ENABLED` not `true`; crontab mounted as a directory; check `~/.superagent/logs/cron.log`. |
| Autonomous: no jobs appear | No directory with a `.git` under `AUTO_WORKTREE_PATH`; run `docker compose exec superagent crontab -l`. |
| Harness exits immediately in a job | Not logged in inside the container, or the CLI flags differ: read the run log under `~/.superagent/logs/<worktree>/`. |
| Task never runs | Its phase is waiting for you (`for-agent: false`), it is in cooldown (`superagent-ctl status`), or the harness is at its `AUTO_*_PARALLEL` limit. |
| `fatal: not a git repository` in `cron.log` | Worktree created on the host: run `git worktree repair` inside the container (see prerequisites). |
| Stuck lock after a crash | Self-heals within two minutes (TTL). |
| `docker stop` kills running jobs | `stop_grace_period` shorter than the job; raise it and `AUTO_SHUTDOWN_TIMEOUT`. |
| Docker build fails with "not enough free space" | Free disk space in Docker (`docker system df`, `docker builder prune`). |

## Repository layout

```
build/superagent/
  Dockerfile              image: base tools, harnesses, Redis, autonomous scripts
  entrypoint.sh           UID/GID remap, Redis + cron, graceful drain
  autonomous/             lib.sh, superagent-tick / -intake / -sync-cron / -ctl, default autonomous.sh
compose.yaml              service, env, volumes
Makefile, scripts/        versioned multi-arch builds
.github/workflows/        weekly image build + cleanup
.claude/skills/           superflow workflow and its ClickUp / GitHub adapters
docs/autonomous.md        spec of the autonomous mode
```
