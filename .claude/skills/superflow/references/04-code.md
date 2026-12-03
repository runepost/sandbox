# Phase 4: CODE

Output: the actual code changes in the repository, plus `superflow/tasks/task-{id}/04-CODE.md`: the remarks and decisions made during coding.

Precondition: `03-PLAN.md` exists. Being asked to implement approves the PLAN (see SKILL.md). Re-read SPEC and PLAN, and process comments/questions first.

Goal: implement the plan faithfully and leave an honest record of what was done and decided. Writing tests is the TEST phase; here you only keep the code runnable (lint, quick CLI checks).

## Process

1. **Check the working tree and branch** (`git status`, `git branch --show-current`): you must be on `{branch}` from `task-{id}.md` (SKILL.md Step 1). If there are unrelated uncommitted changes, tell the user before touching anything (leave them out of your commits).
2. **Execute steps in order** (P1, P2, …). For each step:
    - Make the smallest change that satisfies it.
    - Run the project's cheap checks on the touched files (syntax/lint/compile, a quick CLI or page check) where they exist.
    - Record any decision you made that the plan did not spell out, with the reason.
    - **Commit the step** on the task branch: stage only the files of this step, message `{task-id}: P{n} {short summary}`. Several tiny steps may share a commit. Note the short hash in *Progress*.
3. **Deviations**: if the plan turns out to be wrong or incomplete:
    - Small and obviously right → do it, record it under *Deviations*.
    - Significant (changes design, scope, public API, adds a dependency) → stop, add a `question` block to `04-CODE.md` and ask in chat. Do not push on.
4. **Final checks** (via the project's command runner, see *Project configuration* in SKILL.md; use the project's own commands): lint/syntax/compile on all touched files, static analysis and code style if configured, manifest validation, plus a dependency audit if dependencies changed. If a tool is not installed or the environment is down, record `not run: {reason}` and tell the user. Never claim a check passed that you did not run.
5. **Write/refresh `04-CODE.md`** and finish with a short summary. Before finishing, `git status --short` must show no uncommitted task files (commit stragglers); anything left is unrelated and is mentioned to the user.

## Template

```markdown
# CODE — {task-id}: {title}

- Source: {source-url | local}
- Branch: {branch} (workdir: {main | alpha | bravo | charlie | delta})
- Updated: {date}

## Progress
| Step | Status | Commit | Notes |
|------|--------|--------|-------|
| P1 | done | a1b2c3d | … |
| P2 | skipped | - | reason |

## Files changed
- `path/to/file`: modified (P1)

## Decisions & remarks
- P1: chose X over Y because …

## Deviations from the plan
- None. / P2: used X instead of Y because …

## Checks
| Check | Command | Result |
|-------|---------|--------|
| Lint | `{project lint command, as run through the command runner}` | pass |
| Not run | … | reason |

## Follow-ups
Out-of-scope things noticed (not done).
```

## Coding standards

Follow the project's own standards first (`CODING-STANDARD.md`, `CLAUDE.md`/`AGENTS.md` and local files, linter/formatter configs, neighbouring code). Where they are silent:

- Match the language version and idioms the project already uses; do not introduce newer features than its minimum version supports.
- Full type information wherever the language supports it.
- Small, single-purpose functions/classes, early returns, no deep nesting; constructor/parameter injection over globals and service locators.
- Throw/return specific errors; never swallow them silently; do not leak internals in user-facing messages.
- Use the project's clock/time abstraction if it has one; use a cryptographically secure source for security-relevant randomness.
- Comments explain *why*, not *what*.

## Security while coding

- Database: parameterised queries / query-builder bindings only, never string concatenation.
- Output: escape for the context (HTML, attribute, JS, URL); rely on the template engine's auto-escaping.
- Input: validate at the boundary (type, length, range, allow-list); never trust request data, headers, uploads, queue payloads or third-party responses.
- Authorisation checked server-side for every new action/endpoint; CSRF protection on state-changing web requests.
- No deserialisation of untrusted data; no user-controlled file paths, dynamic code/includes, shell commands or URLs (path traversal, command injection, SSRF).
- Secrets only from env/config, never in code, logs, or test fixtures. Do not log personal data or tokens.

## Rules

- Stay inside the plan's scope. No drive-by refactors, no reformatting unrelated files.
- Don't add baseline ignores or lower tool levels to get green.
- If a check fails for reasons unrelated to your change, report it; do not "fix" the world.