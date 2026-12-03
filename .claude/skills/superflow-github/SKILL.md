---
name: superflow-github
description: GitHub Issues source adapter for the superflow workflow. Creates superflow tasks (superflow/task-{id}.md + attachments) from GitHub issues, links the PR to the issue, and optionally mirrors progress as labels. Use it whenever superflow works on a task with `source: github`, or when the user gives a GitHub issue reference (`#123`, `owner/repo#123`, or a github.com/.../issues/123 URL) to start or sync a task.
---

# superflow-github

Adapter between GitHub Issues and the `superflow` skill. The core workflow lives in `superflow`; load that skill too. This skill implements the adapter contract in `superflow/references/source-adapters.md`.

Uses the `gh` CLI (`gh issue view/comment/edit`). If `gh` is missing or not authenticated (`gh auth status`), tell the user once and let `superflow` continue locally (see *Resync*). Never ask for or handle tokens.

## Reference normalisation

Accepted input:
- `123` or `#123` → issue in the current repo (`gh repo view --json nameWithOwner -q .nameWithOwner`, or from `git remote get-url origin`)
- `owner/repo#123`
- `https://github.com/owner/repo/issues/123` (also with trailing path/anchor)

A pull-request URL/number is not an issue: say so and ask. Do not guess the repo when it cannot be derived.

- `source: github`
- `source-id: owner/repo#123`
- `source-url: https://github.com/owner/repo/issues/123`
- task ID: `gh-123` for the current repo; `gh-{owner}-{repo}-123` (lowercased, `[a-z0-9-]`) for another repo.

## Hook: create

1. `gh issue view {number} --repo {owner/repo} --json number,title,body,state,labels,assignees,comments,url,author`.
2. Branch: `fix/` if labels/title say bug/defect (`bug`, `defect`, `regression`), otherwise `feat/`; short-title = 2-4 words from the title. Ask if unclear.
3. Write `task-{id}.md` per the template in `superflow`: `title` = issue title, `## Description` = the issue body verbatim, `## Comments` = relevant comments with author and date, labels noted as a line under *Description* if they help (e.g. `Labels: bug, billing`).
4. Attachments: images/files linked in the body or comments (`user-images`/`user-attachments` URLs) are downloaded into `superflow/tasks/task-{id}/attachments/` with `gh api` or `curl` only if they are on `github.com`/`githubusercontent.com` hosts; list them with relative links. If one cannot be fetched, say so and ask the user to drop it in the folder.
5. If the issue is closed, tell the user and ask before continuing. If `task-{id}.md` exists, do not overwrite it; update only *Description*/*Comments*/*Attachments* if the issue changed and tell the user (an upstream change).
6. Run **sync** once.

### Auto labels

If the issue carries the label named in the project config (`GitHub auto label: …`, default `auto`), set `auto: true` in `task-{id}.md` during **create** and **resync**, as described in the adapter contract. An absent label never switches it off. Tell the user when the flag changes.

A label `{prefix}{phase}` (prefix from `GitHub auto-limit label prefix`, default `auto-limit-`; phase one of `spec`, `plan`, `code`, `test`, `review`) sets `auto-limit: {phase}` and `auto: true`; with several, the earliest phase wins. Never clear a limit because a label is missing.

## Hook: list-assigned

`gh issue list --repo {owner/repo} --assignee "$AUTO_ASSIGNEE" --label "$AUTO_MACHINE_NAME" --state open --json number,title,url` for the current repo (and any repos named in the project's `CLAUDE.md` under `GitHub intake repos:`). Return the issue references (`owner/repo#N`).

## Hook: sync

GitHub issues only have open/closed, so progress mirroring is label-based and optional.

1. Read `status` from the frontmatter of `task-{id}.md`.
2. Set or remove the turn label (`AUTO_TURN_TAG`, default `turn-user`) per the contract in `superflow` *Turn tag* (`gh issue edit --add-label/--remove-label`), always, even without a status mapping.
2b. If the project defines a label mapping, apply it (see *Status mapping*); otherwise do not touch the status labels.
3. When a PR is opened: post one comment on the issue with the PR title and URL. The closing keyword in the PR body does the rest (see *PR reference*).
4. Never close or reopen the issue yourself: merging the PR closes it.
5. Record `synced: {date} {label-or-"pr-linked"}` in the frontmatter. Do not post task files or code unless the user asks.

### Status mapping (optional)

Defined by the project in `CLAUDE.md` / `CLAUDE.local.md` under `superflow`:

```markdown
- GitHub label mapping: spec=status:spec, plan=status:plan, code=status:in-progress, test=status:testing, review=status:in-review, pr=status:in-review
```

Applying a phase sets its label and removes the other mapped labels (only those listed in the mapping). Labels that do not exist are not created: tell the user and skip. With no mapping, skip label updates and say so once.

### Frontmatter owned by this adapter

- `synced: {date} {label}`

## PR reference

Contribution to the PR body, requested by `references/07-pr.md`: add a last line before the attribution:
- default: `Closes {owner/repo#123}` (same repo: `Closes #123`)
- if the project config says `GitHub issue link: refs` (or the work is only part of the issue): `Refs #123`.

## Resync

On "sync" / "resync github" or after a failed sync: run **sync** once for the current state; if a PR exists and no PR comment was posted yet, post it.

## Rules

- Only write to the issue that belongs to the task (`source-id`): comments, the mapped status labels and the turn label only.
- Never change title, body, assignees, milestone or state. Labels: only the mapped status labels and the turn label.
- Report every GitHub write in one line in the turn summary (e.g. "GitHub: commented PR link on #123").
