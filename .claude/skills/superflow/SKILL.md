---
name: superflow
description: Structured, source-agnostic and project-agnostic coding workflow per task (TASK → SPEC → PLAN → CODE → TEST → REVIEW → PR → done). State lives in a vault folder mounted at superflow/ in the repo (the project's folder in the user's Obsidian vault, git-ignored): a task file superflow/task-{id}.md (frontmatter tracks status/approval, links to all phase files, usable in Obsidian Bases) plus a folder superflow/tasks/task-{id}/ with one markdown file per phase; finished tasks move to superflow/archive/. All code work happens on the task branch {feat|fix}/{short-title}. Tasks can come from a source system (via an superflow-{source} adapter skill, e.g. superflow-clickup or superflow-github) or be local. Project specifics (commands, environment, docs locations) come from the project's CLAUDE.md/AGENTS.md, local overrides (CLAUDE.local.md) and CODING-STANDARD.md (used for review). Use this skill whenever the user wants to start, switch to, continue, resume, or redo work on a task, ticket, feature, or bug; mentions a ticket reference; says "spec", "plan", "implement", "test", "review", or "PR" a task; asks to "pick up" or take the next open task, or asks to process comments/questions in a task file. Use it even if the user only describes a feature or bug without naming the workflow, as long as the work is meant to end up as code in the repository.
---

# superflow

Takes a task through seven phases. Each task has a task file `superflow/task-{id}.md` (status, links) and its own folder `superflow/tasks/task-{id}/`; each phase writes one markdown file in that folder, and attachments (screenshots, exports, logs) go in `superflow/tasks/task-{id}/attachments/`. `superflow/` is the vault folder, see *Locations*. The files are the shared state between you and the user: the user reads them, edits them, and leaves `comment` blocks in them.

This skill knows nothing about any specific language, framework, environment or ticket system. Those come from two places:
- **Project configuration**: the project's `CLAUDE.md`/`AGENTS.md` (see *Project configuration*).
- **Source adapters**: skills named `superflow-{source}` (see `references/source-adapters.md`).

| # | Status (phase) | File                | Reference to read        |
|---|----------------|---------------------|--------------------------|
| 1 | `task`         | `task-{id}.md` (one level up) | (this file, *Task file*) |
| 2 | `spec`         | `02-SPEC.md`        | `references/02-spec.md`  |
| 3 | `plan`         | `03-PLAN.md`        | `references/03-plan.md`  |
| 4 | `code`         | `04-CODE.md`        | `references/04-code.md`  |
| 5 | `test`         | `05-TEST.md`        | `references/05-test.md`  |
| 6 | `review`       | `06-REVIEW.md`      | `references/06-review.md`|
| 7 | `pr`           | `07-PR.md`          | `references/07-pr.md`    |
| – | `done`         | –                   | –                        |

Only read the reference file for the phase you are about to run.

## Invocation

What follows `/superflow` selects the action. Every form starts with Step 1 (switch to the task) for the task it selects, in the **current workdir** only.

| You type | Does |
|----------|------|
| `/superflow` | Continue the current workdir's task (the task whose `workdir:` is this workdir): reports the switch response, or runs the next phase if `for-agent: true` |
| `/superflow {task-id \| ticket ID \| ticket URL}` | **Load/switch** to that task: Step 1 only, replies with the switch response, runs no phase |
| `/superflow {task} spec\|plan\|code\|test\|review\|pr` | Switch, then run that phase |
| `/superflow new {description}` | Create a local task and switch to it |
| `/superflow next` (or "pick up an open task") | Pick up mode, see below |
| `/superflow {task} auto on\|off` | Set `auto` in `task-{id}.md` |
| `/superflow {task} auto-limit {phase}\|none` | Set `auto-limit` in `task-{id}.md` |
| `/superflow intake` | Fetch tickets assigned to `$AUTO_ASSIGNEE` and tagged `$AUTO_MACHINE_NAME` and create tasks for the new ones, see *Intake* |
| `/superflow list` | Run the scanner and print its table, nothing else |
| `/superflow help [topic]` | Print the help from `references/help.md` verbatim (or just the part for the topic), nothing else |

Free-form requests ("work on 1240npfcra7", "plan it") are handled the same way.

## Project configuration

Before the first phase of a task, gather the project configuration from these files, later ones overriding earlier ones (skip those that do not exist):

1. `CLAUDE.md` / `AGENTS.md` (shared, committed).
2. Local, uncommitted overrides: `CLAUDE.local.md`, `AGENTS.local.md`, and any other local file those files point to (e.g. `.claude/*.local.md`). Machine-specific things belong here: container names, path mappings, local URLs, personal tool paths. If a local file is not git-ignored, tell the user once; never commit it.
3. Files referenced from them (`@path` imports, links to `docs/` pages).

Look for a section titled `superflow` (template: `references/project-config.md`) in them. It may define:

- **Default branch** (otherwise `git symbolic-ref --short refs/remotes/origin/HEAD`).
- **Command runner**: how to run project commands (e.g. directly on the host, or via a container/VM/wrapper, with the path mapping for worktrees).
- **Commands**: test, lint/format, static analysis, build, dependency audit.
- **Local run / manual test hints**: URLs, CLI entrypoints, seed data.
- **Docs locations**: ADRs, wiki, changelog.
- **PR settings**: tool (default `gh`), base branch, title format, draft by default.
- **Auto-advance**: which phase transitions need no approval for every task (default: `code→test`); plus the per-task flag `auto` and the source tag that sets it. See *Status and approval rules*.
- **Coding standard**: path to the project's coding standard file (default: `CODING-STANDARD.md` in the repo root, else `docs/CODING-STANDARD.md`). See *Coding standard* below.
- **Standards and security rules** specific to the project (short rules may live in `CLAUDE.md` itself).

If there is no such section: detect what you can from the repo (`composer.json`, `package.json`, `pyproject.toml`, `go.mod`, `Cargo.toml`, `Makefile`, CI config, `phpunit.xml*`, linter/formatter configs, README). Existing project conventions beat generic best practice. For what you cannot detect and need, ask once and offer to add the answer to `CLAUDE.md` under `superflow`, so no later task has to ask again. Do not invent commands.

**Coding standard**: if a coding standard file exists, read it before PLAN, CODE and REVIEW. It is the project's rulebook: CODE follows it, REVIEW checks the diff against it rule by rule. When it conflicts with generic guidance in this skill, the file wins; when it conflicts with `CLAUDE.md`, the more specific or more local one wins, and the conflict is mentioned to the user. If none exists, use the project's linters/configs and neighbouring code, and do not invent rules.

**Running commands**: run project commands the way the config says, in the **current workdir**. If the environment they need is unavailable (container not running, tool missing, no network), tell the user instead of starting or installing things on your own. Then record the affected check as `not run: {reason}` in the phase file. Never claim a check passed that you did not run. A TEST phase whose tests could not run is not approvable unless the user explicitly accepts that gap.

## Locations

- **Main root**: the main checkout, also when the session runs in a worktree. Resolve it with `dirname "$(git rev-parse --path-format=absolute --git-common-dir)"`.
- **Vault folder**: `{main root}/superflow/`, always. It is the project's folder in the user's single Obsidian vault, mounted into the repo from the host (in the container: `/workspace/superflow`). On the host the vault looks like `{vault}/{host}/projects/{project}/` with `tasks/`, `archive/` and the `task-{id}.md` files in it, plus `{project}.base` one level up. It must be git-ignored so it never ends up in commits: `scripts/workspace.sh ensure` adds `/superflow/` (and `/.ai/`, used for worktrees) to `.git/info/exclude` (local only, shared by all worktrees, no tracked file is edited) and creates `tasks/` and `archive/`. If `superflow/` does not exist or is not the mounted vault, tell the user; do not create a substitute silently.
    - `superflow/task-{id}.md`: the **task file**. One per task, directly in the vault folder so a Base can list and filter all tasks of the project on its frontmatter.
    - `superflow/tasks/task-{id}/`: the phase files `02-SPEC.md` … `07-PR.md` and `attachments/`.
    - `superflow/archive/`: finished tasks (`task-{id}.md` and `task-{id}/`).
- **Task ID**: `{id}` in these paths is the task ID (see *Task ID and sources*); folder and file names carry the prefix `task-`.
- **Workdir**: the directory the session runs in. It is either the main checkout (workdir name `main`) or a git worktree (name = a short lowercase `[a-z0-9-]` label for it: the folder name under `.ai/worktrees/` if the project uses that layout, otherwise the worktree's top-level folder name). `scripts/workspace.sh name` prints it. Confirm with `git rev-parse --show-toplevel`. Code and git commands run in the workdir. Never switch to another worktree on your own.
- **Claim**: the `workdir:` field of the task file names the workdir currently working on the task; it is empty when the task is released. A task claimed by another workdir is `BUSY`: never take it over. There are no symlinks.
- `scripts/workspace.sh`: `name`, `root`, `vault`, `ensure`, `archive {id}` (moves a task to `archive/`), `migrate` (moves tasks of the old layout `.ai/tasks/{id}/01-TASK.md` into the vault and removes the old symlinks). After `migrate`, add the `project:` field and the *Files* section to each moved task file.

## Intake

`/superflow intake` (run by cron in the autonomous container, but usable by hand) finds new tickets for this machine and creates local tasks for them. Settings come from the environment: `AUTO_ASSIGNEE` (the assignee, as the source system names them) and `AUTO_MACHINE_NAME` (the tag/label that marks tickets for this machine). If either is empty, say so and stop.

1. For each source adapter the project uses (`superflow-clickup`, `superflow-github`; ask which if unclear), call its **Hook: list-assigned**: open tickets assigned to `AUTO_ASSIGNEE` and tagged `AUTO_MACHINE_NAME`, not yet done.
2. Skip tickets that already have a task folder (match on `source-id`). Never refresh existing tasks here.
3. For each new ticket run the adapter's **create** hook: this writes `task-{id}.md` (`status: task`, `for-agent: false`), runs **sync** (which tags the ticket `turn-user`, see *Turn tag*) and nothing else. Do not switch the workdir, do not create branches, do not link: intake only captures. The user approves the task (`for-agent: true`) like any other.
4. Report one line per created task. No new tickets: say so in one line.

Run it with a cheap model; it does no code work.

## Turn tag

Every task from a source system carries a tag/label that says whose turn it is, so a developer can filter on assignee + machine tag + `turn-user` for everything that needs them. Name: `AUTO_TURN_TAG`, default `turn-user`. The adapter's **sync** hook maintains it: **add** it whenever the current phase file has `for-agent: false` (the agent is waiting: approval, open questions, PR not opened) or `status: done`; **remove** it whenever it has `for-agent: true` (handed to the agent) or a phase starts running. Local tasks (`source: none`) have no tag. This is in addition to the status mapping, and every sync does both.

## Task ID and sources

- **Task ID**: lowercase `[a-z0-9-]`, used as folder name and in headings.
    - From a source system: the normalised source ID (the adapter defines how to normalise it).
    - Local task (no source): `{yyyymmdd}-{short-title}`, e.g. `20261124-invoice-currency-suffix`.
- **Source systems** are pluggable. `source` in `task-{id}.md` names one (e.g. `clickup`) or is `none`. For a source `X`, the skill `superflow-X` is the adapter, and it must follow the contract in `references/source-adapters.md` (hooks **create**, **sync**, **resync**, plus the frontmatter fields it owns). If the user gives a ticket reference (ID or URL) that belongs to a source, load that adapter and let it create/fill the task. If no adapter is installed for the reference, say so and offer a local task with the reference pasted into the description. The core workflow never talks to a source system directly.
- **Sync** is triggered after every change of `status` or `for-agent`, and when a PR is opened. For `source: none` it is a no-op.
- If the adapter skill or its tools are unavailable, continue locally and tell the user once that the source was not updated.

## Task file

`superflow/task-{id}.md` holds the frontmatter that manages the task, the original task description (verbatim from the source, or the user's words) and links to all other files of the task. It is the single source of truth for where the task stands, and its frontmatter is what Obsidian Bases filter on.

```markdown
---
title: Invoice amounts show the currency
project: cottoncast-studio   # folder name of the main root; lets one Base span all projects
status: task            # task | spec | plan | code | test | review | pr | done
for-agent: false        # false = waiting for the user; true = handed to the agent (= approved)
agent-message: needs approval   # short note from the agent to the user (what is pending)
auto: false             # true = continue to the next phase on its own while nothing needs the user (never into PR)
auto-limit:             # last phase that may run automatically: spec | plan | code | test | review (empty = no cap)
branch: feat/invoice-currency
workdir: main           # workdir currently working on the task; empty when released
source: none            # none | clickup | github | … (an superflow-{source} adapter)
source-id:              # adapter-defined; empty for none
source-url:
created: 2026-11-24
updated: 2026-11-24
# adapters may add their own fields below (e.g. synced:), documented in their SKILL.md
---

# Invoice amounts show the currency

## Files
- [02-SPEC](tasks/task-{id}/02-SPEC.md)
- [03-PLAN](tasks/task-{id}/03-PLAN.md)
- [Attachments](tasks/task-{id}/attachments/)

## Description
{original description, unchanged}

## Comments
{relevant comments from the source, with author and date, if any}

## Attachments
- [mockup.png](tasks/task-{id}/attachments/mockup.png)
```

- **Files**: list only the phase files that exist, in order, with plain relative markdown links (they work from any vault root). Whenever a phase file is created, add its link in the same step; when the PR is open, add the PR URL as a last line. Never leave a link to a file that does not exist.
- Links in the task file are relative to the task file. Phase files link back with `../../task-{id}.md`.
- When a task reaches `status: done` (PR open and approved, see *Status and approval rules*), clear `workdir:` and archive it with `scripts/workspace.sh archive {id}`. Archived tasks are not scanned.

TASK phase = the task is captured: frontmatter complete, description present, branch chosen. Ask the user for the branch type/title if they cannot be derived. When it is drafted, set `for-agent: false`, `agent-message: needs approval`.

`status`, `auto` and `auto-limit` live only in the task file. `for-agent` and `agent-message` live in the file of the current status (for status `task`: the task file), so the file you open is the one that tells you whose turn it is.

### Phase file frontmatter

Every phase file (the task file and `02-SPEC.md` … `07-PR.md`) carries these two fields (in the task file among the task fields, in the others as their own frontmatter block above the title):

```markdown
---
for-agent: false        # false = the user's turn; true = the agent's turn
agent-message: needs approval | 2 open questions | PR not opened yet | …
---
```

- `for-agent: false`: the agent is done with this phase and waits for the user. `agent-message` says what the user should do (approve, answer questions, tick scenarios).
- `for-agent: true`: the user has handed over; for the file of the current status this means **approved**, the agent continues with the next phase. `agent-message` is empty.
- The user flips it by editing the file or by telling the agent in chat ("approve", "plan it"); then the agent sets it.
- Files of earlier phases keep `for-agent: true` as the record of approval.
- **Invariant: `for-agent: true` ⇒ `agent-message` is empty.** The message only exists while the user has something to do. The user may flip the field in the file without clearing the message, so whenever you touch a task (Step 1) and whenever you start a phase (Step 3), normalise: every file with `for-agent: true` and a non-empty `agent-message` gets the message cleared. A message is always rewritten (not appended) when a phase is run or redone, and never carries history ("F1 fixed, needs approval" → just "needs approval").

## Status and approval rules

- `status` (in `task-{id}.md`) is the phase currently being worked on. `for-agent` and `agent-message` in the file of that status say whose turn it is. Every file before `status` is approved (`for-agent: true`); every file after it is not.
- **Running a phase** sets `status` to it, writes the file with `for-agent: false`, and sets `agent-message`: the number of open `question` blocks if any (`2 open questions`), otherwise `needs approval`.
- **Approval** = `for-agent: true` on the file of the current status. It is given only when the user explicitly says so ("approve", "looks good", or flips the field themselves) or asks for the next phase ("plan it", "implement", "test", "review", "make the PR"); asking for the next phase approves the current one first (set `for-agent: true`, clear `agent-message`), unless a `question` block with an empty `A:` remains: then do not approve, list the open questions and ask whether to proceed anyway. Silence or a thumbs-up on a side remark is not approval.
- **Auto-advance / auto**: some transitions need no approval because the user said so in advance. A transition is automatic when **either** `auto: true` in `task-{id}.md` (this task: every transition below) **or** the transition is listed in the project's `Auto-advance` setting (default `code→test`; allowed: `task→spec`, `spec→plan`, `plan→code`, `code→test`, `test→review`). When a phase has just finished and its outgoing transition is automatic and its **conditions** hold, continue straight into the next phase in the same turn: set the finished file to `for-agent: true` with `agent-message: auto-advanced`, then run the next phase normally. **Conditions** (all must hold, otherwise stop and wait for the user as usual): the agent is at least 98% confident the finished phase is complete and correct (a well-written spec can lead straight to a thorough plan, a simple task needs only a simple spec, finished coding can go straight to testing; when below 98%, write the doubt as a `question` block instead of advancing), no open `question` or `comment` blocks, no assumptions the agent had to make that need the user (these are `question` blocks), no significant deviation recorded, no check or test failing, no check marked `not run` (unless the user accepted the gap), no open user scenarios, and for anything after REVIEW a verdict of plain **Approve** (not "with changes"/"required"). **Never automatic**, whatever the flags say: `review→pr` and anything that pushes, opens a PR or writes to a source system beyond status sync. The PR phase always needs explicit approval. A review that requires changes never loops back by itself. **`auto-limit`** caps all automation for the task, including the project's `Auto-advance` list: the named phase is the last one that may start automatically; when it has finished, stop and wait for the user, whatever the other flags say (e.g. `auto-limit: review` runs up to and including REVIEW; `auto-limit: code` stops after CODE even though `code→test` is otherwise automatic). Allowed values: `spec`, `plan`, `code`, `test`, `review`; empty = no cap (PR is still never automatic). A limit does not switch `auto` on by itself, except when it comes from a source tag (see the adapters). Stop after the first transition that is not automatic or whose conditions fail, and say in the summary which phases ran automatically and why it stopped.
- **Definition of done (per file)**: the file has no `comment` or `question` blocks left, AND it is processed as its reference describes, AND `for-agent: true` (approved).
- **Upstream change**: if a file of an earlier phase changes after it was approved, rewind `status` to that phase, set that file to `for-agent: false` with an `agent-message`, and tell the user which later files must be reprocessed and why (e.g. "SPEC changed after PLAN was written: R3 is new, PLAN has no step for it"). When the flow reaches a later phase again, re-read the upstream files and update that file instead of starting over. Never silently rewrite downstream files.
- After the PR phase is approved and the PR is open: `status: done` (the PR file stays `for-agent: true`). If the PR could not be opened (see `references/07-pr.md`), `status` stays `pr` with `for-agent: false`.
- Update `updated:` in `task-{id}.md` on every change, then trigger the source's **sync** hook.

## Step 0: Identify the task

1. If the user gave a ticket reference for a source system → let the source adapter normalise it to a task ID.
2. If they gave a task ID or a folder name → use it (`superflow/tasks/task-{id}/` or `superflow/task-{id}.md` should exist).
3. If they described new work without a source → create a local task ID.
4. If nothing was given: use the task whose `workdir:` is the current workdir (`scripts/workspace.sh name`; check the `workdir:` field of `superflow/task-*.md`); if there is none, ask which task, listing the existing `superflow/task-*.md` with their `status` as suggestions.

Do not guess IDs.

## Pick up an open task

Trigger: the user says "pick up a task", "next task", "continue with whatever is open", without naming a task. This replaces Step 0 and stays cheap: do **not** read task folders yourself, run the scanner, which reads only the frontmatter and block markers:

```bash
bash {skill-dir}/scripts/open-tasks.sh      # {skill-dir} = the folder this SKILL.md lives in
```

Output is one tab-separated line per task: `CLASS  task-id  status  next  reason  branch  title`.

| CLASS | Meaning | Action |
|-------|---------|--------|
| `COMMENTS` | the user left a `comment` block or answered a `question` | redo the current phase (Step 2 processes the blocks) |
| `READY` | `for-agent: true` on the current phase file, nothing pending | run the `next` phase |
| `BUSY` | active in another workdir | skip, never take over |
| `WAITING` | `for-agent: false`, nothing new from the user | skip |
| `DONE` | finished | skip |

Pick the first `COMMENTS` task, otherwise the first `READY` one; prefer the task claimed by the current workdir, then the oldest. Say in one line which task and phase you took and why (e.g. "Picked 1240npfcra7: PLAN approved → starting CODE"), then continue with Step 1 and run that single phase (Step 3, Step 4). Do not chain phases, except by auto-advance/auto.

For unattended runners: `bash {skill-dir}/scripts/open-tasks.sh --next-autonomous-task [--exclude id,id]` prints the single best task as JSON (`task_id`, `step`, `class`, `status`, `reason`, `branch`, `title`, `workdir`) or nothing (exit 1). It takes the task furthest in the workflow (review > test > code > plan > spec), COMMENTS before READY, and never returns the PR step or BUSY tasks. The runner then invokes `/superflow {task_id} {step}`.

If nothing qualifies, print the `WAITING`/`BUSY` lines compactly (task, status, reason) and stop. If the script cannot run (no bash, no git), fall back to reading only the frontmatter of each `superflow/task-*.md`.

## Step 1: Switch to the task (always first, before any phase work)

Run this on every invocation (start, switch, continue, redo, comment processing), before writing any task or code file.

1. **Check the workdir.** `git rev-parse --show-toplevel`, `git branch --show-current`, `git status --short`. If there are uncommitted changes that do not belong to this task, tell the user before switching. If they belong to the task you are leaving, commit them on its branch first (`{task-id}: wip`) so nothing is lost or carried over.
2. **Keep the agent branch current.** Each workdir has a base branch `agent-{workdir-name}` (`agent-main`, …). It follows the default branch `{default}` (from project configuration, else `git symbolic-ref --short refs/remotes/origin/HEAD` with the `origin/` prefix removed):
    ```bash
    git fetch origin
    git switch agent-{workdir-name} 2>/dev/null || git switch -c agent-{workdir-name} origin/{default}
    git rebase origin/{default}
    ```
    Only do this when you need to leave the current branch (creating a new task branch, or switching away from a task). If the rebase conflicts, `git rebase --abort` and tell the user. Never rebase a task branch on your own. If there is no `origin` remote, skip the fetch and use the local default branch.
3. **Pull, create, switch the task branch** `{feat|fix}/{short-title}`:
    - The name is in `task-{id}.md` (`branch:`). For a new task choose it: `fix` for a bug/defect, `feat` for everything else (ask if unclear; follow the project's branch convention if its docs define another); short-title = 2-4 lowercase words joined by hyphens, from the task title (ask if you cannot derive one). Write it to `branch:`.
    - Exists locally → `git switch {branch}`, then `git pull --ff-only` if it has an upstream.
    - Exists only on origin → `git switch --track origin/{branch}`.
    - Does not exist → create it from the freshly rebased agent branch: `git switch -c {branch}`.
    - If `git switch` refuses because the branch is checked out in another worktree, stop and tell the user which workdir has it.
    - Verify with `git branch --show-current`. If it failed, stop; do not continue on another branch.
4. **Folder and claim.** Run `scripts/workspace.sh ensure` (git excludes, `tasks/`, `archive/`), ensure `superflow/tasks/task-{id}/attachments/` exists, and set `workdir:` in the task file to this workdir's name (the claim). If the task is claimed by another workdir, stop and tell the user. Make sure the task file has `project:` and a *Files* section matching the files that exist.
5. **Legacy layout.** If the task still lives in `.ai/tasks/{id}/` (with `01-TASK.md`), run `scripts/workspace.sh migrate` and tell the user. If the folder contains old `NN-PHASE-STATUS.md` files, migrate them: create the task file (status = latest phase present; `for-agent` from its old approval), rename `01-SPEC-*` → `02-SPEC.md`, `02-PLAN-*` → `03-PLAN.md`, `03-CODE-*` → `04-CODE.md`, `04-REVIEW-*` → `06-REVIEW.md`, and fold `05-DOCS-*` into `07-PR.md` (*Documentation* section). Tell the user what you migrated.
6. **Legacy fields.** If `task-{id}.md` still has `approved`, `needs-input` or `input-reason`: move them to the file of the current status as `for-agent` (= `approved`, and only when `needs-input` is false) and `agent-message` (= `input-reason`), remove them from `task-{id}.md`, and tell the user.

**Leaving a task** (user switches to another task, or the task is `done`): switch the workdir back to `agent-{workdir-name}` (rebased as in 2), and clear `workdir:` in its task file (the claim is released). If the task is `done`, archive it as described under *Task file*.

**Switch response** (when the user only switched): reply with
- task ID, title and `status` (plus `for-agent` and `agent-message` of the current phase file)
- branch and workdir
- which phase files exist and the suggested next step.

## Step 2: Process `comment` and `question` blocks (every time, before any phase work)

Read the task file and every `superflow/tasks/task-{id}/[0-9][0-9]-*.md` and handle fenced blocks tagged `comment` or `question` first; they may change what the phase should do.

**comment**: a remark or instruction from the user for you to process.

````
```comment
Also cover the case where the user is soft-deleted.
```
````

Apply it to the document so the content simply reflects it, then **delete the block**. If it affects another phase's file, apply it there too (or add a `question` block there if unsure). Leave no "per comment…" traces.

**question**: a question from you to the user, open or multiple choice. The user answers after `A:`.

Multiple choice: lettered options (`a)`, `b)`, …), always ending with one **empty** last option, which means "custom answer". Blank line between question, options and `A:`.

````
```question
Should soft-deleted users still receive the email?

a) yes
b) no, skip them
c)

A:
```
````

Open question: no options, just the question and `A:`.

How the user answers (after `A:`):
- a letter: `A: b` (several allowed if the question says so: `A: a, b`);
- the custom option: `A: c) only users deleted in the last 30 days`, or just free text;
- any other free text is also an answer; interpret it.

If you proceed on an assumption, mark that option `(assumed)` in the block, e.g. `b) no, skip them (assumed)`.

- Answered → fold the answer into the document body, then **delete the block**.
- `A:` empty → leave it untouched.
- Unclear answer or new question → replace with a sharper `question` block.

**Where to ask**: cannot continue without the answer → ask in chat (use the interactive choice tool when available) and wait. Can continue on a stated assumption → add a `question` block next to the relevant text, continue, and list the assumption under *Assumptions & Open Questions*.

## Step 3: Run the phase

Pick the phase: the one the user named (its predecessor must be approved or be approved by this request), otherwise: current phase file `for-agent: true` → the next phase; `for-agent: false` with new `comment`/answered `question` blocks → redo the current phase; `for-agent: false` with nothing new → report what is pending (`agent-message`) and stop. If `status: done`, say so and offer a summary.

Read its reference and follow it. Every phase file (02-07) starts with the two-field frontmatter (see *Phase file frontmatter*) and then:

```markdown
# {PHASE} — {task-id}: {title}

- Source: {source-url | local}
- Branch: {branch}
- Updated: YYYY-MM-DD
```

When the phase file is created, add its link to the *Files* section of the task file. Before starting, normalise the previous files (see the invariant under *Phase file frontmatter*). Then set `status` and `updated` in `task-{id}.md` (see *Status and approval rules*) and trigger the source **sync**.

## Step 4: Finish the turn

End every phase run with a short message:
1. What you produced (file path), the new `status` and the `agent-message`.
2. The 2 to 4 things the user most needs to check or decide.
3. Open `question` blocks, if any.
4. "Say *approve* (or ask for {next phase}) to move on, or add `comment` blocks and tell me to process them."

Do not start the next phase unless auto-advance/auto applies. Report every phase that ran automatically (one line each: phase, result).

## Ground rules

- **Project context first**: apply *Project configuration* (including local files and the coding standard) before the first phase of a task. The project's own conventions, commands and docs beat anything generic in this skill or its references.
- **Do not invent**: no made-up URLs, identifiers, routes, APIs or commands. Search the codebase or the web, or mark it as an assumption.
- **Traceability**: SPEC requirements `R1…`, acceptance criteria `AC1…`; PLAN steps `P1…`; tests `T1…`; review findings `F1…`. Each references the IDs it covers.
- **Keep files tidy**: documents are living text, not changelogs. Rewrite sections instead of appending patches, except in 04-CODE (decision log) and 06-REVIEW (findings).
- **Git**: all code work happens on the task branch in the current workdir. Re-check `git branch --show-current` before editing code. Never code on the default branch or an `agent-*` branch. **Commit locally as you go**: every phase that changes files in the repository ends with its work committed on the task branch (CODE per plan step, TEST for tests, review fixes, PR-phase docs). No approval is needed for local commits on the task branch. Stage explicit paths only (never `git add -A` / `git add .`), never `superflow/`, `.ai/`, local config files, secrets or unrelated changes; prefix messages with the task ID (`{task-id}: P2 validate currency code`). Committed work is what lets a task be picked up from another workdir (worktrees share the repo; a separate clone needs the push) and keeps switching and rebasing clean. **Push and open PRs only in the PR phase** after the user approved it (or when asked). Do not rewrite history (amend, rebase, squash) of the task branch unless asked. Do not use `git worktree add` or touch other worktrees.
- **Language**: write documents in the language the user writes in (default English). Code and identifiers in English.
