# Source adapters

A source adapter connects superflow to a task system (ClickUp, Jira, Linear, GitHub Issues, …). The core workflow never talks to a source directly; it only calls the adapter's hooks.

## Naming

- Skill name: `superflow-{source}` (lowercase), e.g. `superflow-clickup`.
- `source: {source}` in `task-{id}.md` frontmatter selects it. `source: none` means a local task (no adapter, sync is a no-op).
- The adapter's `description` must say which ticket references trigger it (ID formats, URLs).

## Contract

An adapter skill must define:

### 1. Reference normalisation
How any accepted input (bare ID, prefixed ID, URL) becomes:
- the **task ID** (lowercase `[a-z0-9-]`, used as folder name),
- `source-id` and `source-url` for the frontmatter.

Reject invalid input and ask again; never guess.

### 2. Hook: create
Called for a new task, or when the user asks to refresh `task-{id}.md`.
- Fetch title, description, status, comments, attachments (and type/tags, to help derive `fix`/`feat`).
- Write `task-{id}.md` using the template in `superflow` (`status: task`, `for-agent: false`, `agent-message: needs approval`), with the description verbatim, relevant comments with author and date, and attachments downloaded into `attachments/`.
- **Auto limit** (optional): if the ticket carries a tag/label `auto-limit-{phase}` (prefix configurable, `{phase}` one of `spec|plan|code|test|review`), set `auto-limit: {phase}` **and** `auto: true` in `task-{id}.md`. Several limit tags: the earliest phase wins. A newly present or changed limit tag updates the field on create/resync and tells the user; an absent tag never clears it.
- **Auto tag** (optional): if the project config names a tag/label for it (see the adapter), and the ticket has it, set `auto: true` in `task-{id}.md` (default is `false`). On refresh or **resync**, a newly present tag sets it to `true` and tells the user; an absent tag never turns an already-true flag off (the local choice wins).
- Never overwrite an existing `task-{id}.md`: update only *Description*/*Comments*/*Attachments* if the ticket changed, and tell the user (an upstream change, see *Status and approval rules* in `superflow`).
- Run **sync** once at the end.

### 3. Hook: sync
Called after every change of `status` or `for-agent`, and when a PR is opened.
- **Turn tag**: add the tag/label `AUTO_TURN_TAG` (default `turn-user`) when the current phase file has `for-agent: false` or the task is `done`; remove it when `for-agent: true` or a phase starts (see *Turn tag* in `superflow`). Create the tag/label if the source allows and it does not exist.
- Read `status` from `task-{id}.md` (and `for-agent`/`agent-message` from the file of that status if the source needs them); mirror the progress to the source (status mapping, PR link).
- Never move a ticket backwards past a state a human set later than the last sync without asking.
- Never post task files or code to the source unless the user asks.
- Record the result in an adapter-owned frontmatter field (e.g. `synced: {date} {source-status}`).

### 3b. Hook: list-assigned
Called by `/superflow intake`. Return the open tickets assigned to `$AUTO_ASSIGNEE` that carry the tag/label `$AUTO_MACHINE_NAME` (case-insensitive), as references the adapter's own normalisation accepts. Read-only. Skip closed/done tickets. If either variable is empty, do nothing.

### 4. Hook: resync
On "sync" / "resync {source}" or after a failed sync: run **sync** once for the current state, no history replay.

### 5. Optional hook: PR reference
If the source can link a PR to the ticket through the PR body (e.g. GitHub's `Closes #123`), the adapter defines the line to add. `references/07-pr.md` asks the adapter for it when it writes the PR body. Adapters that link through a comment instead (e.g. ClickUp) omit this.

### 6. Status mapping
A mapping `superflow status → source status` (statuses, labels, …). Empty cells mean "not configured yet": on first use, fetch the available statuses, propose a mapping, and persist it. Persist it somewhere that survives skill updates when possible: the project's `CLAUDE.md` under `superflow` (preferred, because statuses are per project/list), otherwise in the adapter skill.

### 7. Rules
- Write only to the ticket that belongs to the task (`source-id`).
- Do not change the ticket name, description, assignees or due dates.
- Report every write to the source in one line in the turn summary.
- If the adapter's tools (usually an MCP server) are unavailable, say so once and let the core continue locally.

## Template for a new adapter

```markdown
---
name: superflow-{source}
description: {Source} adapter for superflow. Creates tasks from {source} tickets and mirrors status/PR link. Use when a task has `source: {source}` or the user gives {ID format / URL}.
---

# superflow-{source}
Uses: {MCP server or CLI used for access}.
## Reference normalisation
## Hook: create
## Hook: sync
## Status mapping
## Resync
## Rules
```
