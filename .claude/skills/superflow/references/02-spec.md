# Phase 2: SPEC

Output: `superflow/tasks/task-{id}/02-SPEC.md`

Precondition: `task-{id}.md` is complete (asking for the spec approves TASK, see SKILL.md).

Goal: an enriched, verified and user-grilled description of *what* should change and *why*, including research, with no implementation design. Someone who has never seen the task should be able to verify the result against it.

## Process

1. **Gather input.** Use `task-{id}.md` (description, source comments), the user's description, and any attachments or links they give. Check `superflow/tasks/task-{id}/attachments/` for files and read them (images, PDFs, logs); list the ones used in the SPEC under a **References** section with relative paths.
2. **Look at the codebase briefly** (routes, relevant modules, existing tests) so your questions are informed. Do not design the solution yet.
3. **Grill the user, proportionally.** Verify the task's claims against the code and challenge vague or contradictory points. Ask only what you need:
    - Small bug with clear repro → 0 to 2 questions.
    - Vague or large feature → keep going until goal, scope, edge cases and acceptance are clear.
    - Ask in batches of at most 3 to 5 questions, ordered by importance. Prefer concrete choices ("A or B?") over open questions. If an interactive choice tool is available, use it.
    - Useful angles: who is the user/actor, what triggers it, what does success look like, what happens on failure, permissions, data volume, backward compatibility, what is explicitly NOT wanted.
4. **Research when it pays off.** Search the web for external APIs, RFCs, standards, library behaviour, or known pitfalls (e.g. an email, payment, or date-handling edge case). Prefer official docs. Verify compatibility with the language and library versions the project uses. Record each source with one line on why it matters.
5. **Prepare test links** (see below).
6. **Write the file**, then summarise and ask for review.

## Template

```markdown
# SPEC — {task-id}: {title}

- Source: {source-url | local}
- Updated: {date}
- Type: feature | bug

## Summary
Two or three sentences: what and why.

## Background / Problem
Current behaviour, user impact, context. (Bug: steps to reproduce, expected vs actual, environment, first-seen/regression info. Mark any suspected cause as a *hypothesis*.)

## Goals
- …

## Non-goals / Out of scope
- …

## Requirements
- **R1** — … (one testable statement each, "must"/"should" used deliberately)
- **R2** — …

## Acceptance criteria
- **AC1** (R1) — Given … When … Then …
- **AC2** (R2) — …

## Edge cases & error handling
- …

## Non-functional notes
Security/permissions, performance, backward compatibility, i18n, logging. Only what is relevant.

## Assumptions & Open Questions
- Assumption: …
(Open questions are `question` blocks placed next to the relevant text.)

## Test links
How to verify manually. See rules below.

## Sources
- [Title](url): why it is relevant
```

## Test links rules

Provide whatever lets a human verify the feature quickly. Only include what you can derive from the repo or the user:

- Local routes/pages, e.g. `http://localhost:8080/admin/users/42` (derive host/port from the project configuration, `docker-compose.yml`, `.env.example`, package scripts, README).
- API calls as ready-to-paste `curl` examples with placeholder tokens (`$TOKEN`), never real secrets.
- CLI commands (the project's own entrypoints) and the expected output.
- Test data or fixtures needed (seed commands, example IDs).
- For bugs: a minimal reproduction path that should fail before and pass after.
- Third-party sandboxes or docs relevant for verification.

If you cannot confirm a link or command exists, prefix it with `(assumed)`. If nothing is testable (pure refactor), write "No manual test path; covered by automated tests" and say which.

## Quality bar

- Every requirement is verifiable by an acceptance criterion.
- No solution language (no class names, tables, or libraries), unless the task mandates one. That belongs in the PLAN.
- Ambiguity is either resolved, or listed as an assumption or `question` block. Never silently guessed.
- Short. If the SPEC is longer than about two screens for a small task, cut.