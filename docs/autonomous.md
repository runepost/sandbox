# Autonomous processing

The superagent container can work through superflow tasks on its own: cron starts one job per
worktree, each job asks the superflow scanner for the open task closest to done and hands it to a
harness (claude, opencode, copilot, pi) as `/superflow {task-id} {step}`.

## Spec

**R1 Next task.** `open-tasks.sh --next-autonomous-task [--exclude id,id]` prints one JSON line
(`task_id, step, class, status, reason, branch, title, workdir`) or nothing with exit 1. Only
`READY` and `COMMENTS` tasks qualify; never step `pr`, never tasks active in another workdir.
Highest = furthest in the workflow (review > test > code > plan > spec > task), then COMMENTS
before READY, then lowest id. `step` is the phase to run (for COMMENTS: the phase to redo).

**R2 Config (compose env).** `AUTO_ENABLED` (default false, this spends money),
`AUTO_WORKTREE_PATH` (default `.ai/worktrees`, relative to `/workspace`),
`AUTO_{CLAUDE,OPENCODE,COPILOT,PI}_PARALLEL` (default 1, 0 = off), `AUTO_INTERVAL_MINUTES` (5),
`AUTO_SHUTDOWN_TIMEOUT` (7200), `AUTO_FAIL_COOLDOWN` (900), `AUTO_<HARNESS>_ARGS` (extra flags),
`AUTO_ROUTES_FILE` (default `/config/autonomous.sh`).

**R3 Cron.** The entrypoint starts Redis (127.0.0.1, no persistence) and cron. `superagent-sync-cron`
writes the agent's crontab: one `superagent-tick <worktree>` per directory in `AUTO_WORKTREE_PATH`
that is a git worktree, plus itself every minute so added/removed worktrees are picked up.

**R4 Locks (Redis `SET NX EX`, 120s TTL, 30s heartbeat that dies with its owner).**
`lock:wt:{name}` one run per worktree; `lock:task:{id}` one run per task across worktrees;
`slot:{harness}:{n}` for n in 1..PARALLEL, so a harness never exceeds its limit.
A killed job loses its locks within two minutes.

**R5 Routing.** `/config/autonomous.sh` (default in the image) defines `route()`, which sees
`STEP TASK_ID PROMPT WORKTREE TASK_JSON` and calls `run_harness <harness> [model]`. `run_harness`
returns 75 without running when the harness is off or full; the task is retried next tick.
Example: `plan) run_harness claude haiku ;;`.

**R6 Failures.** A non-zero harness exit puts the task in a cooldown (excluded from the scan),
so one broken task cannot starve the rest. Output goes to `~/.superagent/logs/{worktree}/`.

**R7 Graceful shutdown.** On SIGTERM the entrypoint stops cron, sets the drain flag (jobs that
start after it exit immediately), waits until no `lock:wt:*` exists (max `AUTO_SHUTDOWN_TIMEOUT`),
then exits. `stop_grace_period` in compose is 2h. `superagent-ctl drain` / `status` do the same by hand.

**R8 Intake.** With `AUTO_ASSIGNEE` and `AUTO_MACHINE_NAME` set, `superagent-sync-cron` adds one
job (`AUTO_INTAKE_INTERVAL_MINUTES`, default 10) running `claude -p "/superflow intake"` on
`AUTO_INTAKE_MODEL` (haiku). Intake asks each adapter (**list-assigned**: ClickUp tag / GitHub
label = machine name) for open tickets, and creates tasks only for tickets without a task
file. It never claims, branches or works on them. Needs the ClickUp MCP login / `GH_TOKEN` in the container.

**R9 Turn tag.** Every adapter sync sets the tag/label `AUTO_TURN_TAG` (default `turn-user`) while
the task waits for the user (`for-agent: false`, or done) and removes it when the agent has it.
Filter: assignee + machine tag + `turn-user`.

**R10 Obsidian vault.** State lives in the project's folder of a single vault, mounted at
`/workspace/superflow` (`SUPERFLOW_DIR`): `task-{id}.md`, `tasks/task-{id}/`, `archive/`. It is
git-ignored via `.git/info/exclude`. A task is claimed by the `workdir:` field of its task file
(`BUSY` for other workdirs); there are no symlinks. `workspace.sh migrate` moves the old layout.

**Not automatic:** the PR step. Claude runs with `--dangerously-skip-permissions` in the container;
the mounted workspace is the blast radius.

## Plan (as implemented)

1. `open-tasks.sh`: `--next-autonomous-task`, `--exclude`; workdir name via `workspace.sh`.
2. `build/superagent/autonomous/`: `lib.sh` (locks, slots, `run_harness`), `superagent-tick`,
   `superagent-sync-cron`, `superagent-ctl`, default `autonomous.sh`.
3. Dockerfile: redis, copy scripts. Entrypoint: autonomous mode + drain. compose: env, grace period.
4. Use: `AUTO_ENABLED=true docker compose run --rm -d superagent daemon` (or `command: ["daemon"]`).
