---
name: superflow-clickup
description: ClickUp source adapter for the superflow workflow. Creates superflow tasks (superflow/task-{id}.md + attachments) from ClickUp tickets, and updates the ClickUp ticket (status, PR link) as the task moves through TASK → SPEC → PLAN → CODE → TEST → REVIEW → PR → done. Use it whenever superflow works on a task with `source: clickup`, or when the user gives a ClickUp ticket ID (like 1240npfcra7), a `CU-` ID or an app.clickup.com URL to start or sync a task.
---

# superflow-clickup

Adapter between ClickUp and the `superflow` skill. The core workflow (folders, branches, phases, approval rules) lives in `superflow`; load that skill too. This skill implements the adapter contract in `superflow/references/source-adapters.md`: reference normalisation, hooks **create**, **sync**, **resync**, status mapping.

Use the ClickUp MCP tools (server `clickup`). If they need authentication, ask the user to authenticate; if they are unavailable, tell the user once and let `superflow` continue locally (sync can be replayed later, see *Resync*).

## Ticket ID

Normalise every input to the bare ticket ID:
- `1240npfcra7`
- `#1240npfcra7` or `CU-1240npfcra7`
- `https://app.clickup.com/t/1240npfcra7` (also `/t/{team-id}/{id}` forms: take the last segment)

Valid: lowercase letters and digits, 6 to 12 characters. Otherwise say so and ask again; do not guess. Custom task IDs (e.g. `IPS-123`) are allowed if the user's workspace uses them: lowercase them for the task ID and keep the original in `source-id`.

- task ID = the normalised ticket ID
- `source: clickup`, `source-id: {id}`, `source-url: https://app.clickup.com/t/{id}`

## Hook: create

Called by `superflow` Step 0/1 for a new task (or to refresh `task-{id}.md` when the user asks).

1. Fetch the ticket: name, description, status, list, assignees, comments, attachments.
2. Derive the branch for `superflow`: `fix/` for a bug/defect (ticket type, tags or wording), `feat/` otherwise; short-title = 2-4 words from the ticket name. Ask if unclear. `superflow` then switches/creates the branch (its Step 1) before files are written.
3. Write `superflow/task-{id}.md` following the template in `superflow`:
    - `title` = ticket name; `## Description` = the ticket description verbatim; `## Comments` = relevant comments with author and date.
    - Download attachments into `superflow/tasks/task-{id}/attachments/` and list them in the task file with links relative to it (`tasks/task-{id}/attachments/{file}`). If one cannot be fetched, say so and ask the user to drop it in that folder.
    - `status: task`, `for-agent: false`, `agent-message: needs approval`.
4. If `task-{id}.md` already exists, do not overwrite it: update only *Description*/*Comments*/*Attachments* when the ticket changed, and tell the user what changed (an upstream change, see *Upstream change* in `superflow`).
5. Run **sync** once.

### Auto tags

If the ticket carries the tag named in the project config (`ClickUp auto tag: …`, default `auto`; tags are matched case-insensitively), set `auto: true` in `task-{id}.md` during **create** and **resync**, as described in the adapter contract. An absent tag never switches it off. Tell the user when the flag changes.

A tag `{prefix}{phase}` (prefix from `ClickUp auto-limit tag prefix`, default `auto-limit-`; phase one of `spec`, `plan`, `code`, `test`, `review`) sets `auto-limit: {phase}` and `auto: true`; with several, the earliest phase wins. Never clear a limit because a tag is missing.

## Hook: list-assigned

Using the ClickUp MCP search/filter tools, list tasks assigned to `$AUTO_ASSIGNEE` (user name or email as ClickUp knows it) that have the tag `$AUTO_MACHINE_NAME` and a status that is not closed/done (statuses of type `closed`, or the mapping's `done`). Search the workspace the project's mapping/ticket URLs refer to; if there are several, ask once and note it in `CLAUDE.md`. Return the task IDs.

## Hook: sync

Called by `superflow` after every change of `status` or `for-agent`, and when a PR is opened.

1. Read `status` from the frontmatter of `task-{id}.md`.
2. Look up the ClickUp status for `status` in the project's mapping (see *Status mapping*) and set it on the ticket if it differs. Never move a ticket backwards past a status a human set later than the last sync, without asking (e.g. someone set it to "blocked" or "closed" in ClickUp): tell the user and ask.
3. When the PR phase opens a PR: add a ticket comment with the PR title and URL (and set the mapped `pr` status).
4. Set or remove the turn tag (`AUTO_TURN_TAG`, default `turn-user`) per the contract in `superflow` *Turn tag*, in the same sync.
4b. Do not post comments for every phase; status changes carry the progress. Never post the content of task files or code to ClickUp unless the user asks.
5. Record the result in `task-{id}.md` frontmatter: `synced: {date} {clickup-status}`.

### Status mapping

ClickUp statuses are per list/space, so the mapping belongs to the project, not to this skill. It lives in the project's `CLAUDE.md` (or `AGENTS.md`) under `superflow`:

```markdown
- ClickUp status mapping: task=to do, spec=spec, plan=plan, code=in progress, test=testing, review=in review, pr=in review, done=done
```

Any phase may be left out (= do not touch the ticket for it). Statuses are matched case-insensitively.

If the mapping is missing: on the first sync, fetch the statuses available in the ticket's list, propose a mapping to the user (use the choice tool), and on confirmation add the line above to the project's `CLAUDE.md` (ask before editing that file). Until it exists, skip the status update and say so once.

### Frontmatter owned by this adapter

- `synced: {date} {clickup-status}`: written by **sync** after each successful write.

## Resync

If the user says "sync" / "resync ClickUp", or a previous sync failed: read `task-{id}.md` and run **sync** once for the current state (no history replay).

## Rules

- Only write to the ticket that belongs to the task (`source-id`). Never create, delete or reassign ClickUp tickets unless the user asks.
- Do not change the ticket name, description, assignees or due dates.
- Report every ClickUp write in the turn summary in one line (e.g. "ClickUp: status → in review").
