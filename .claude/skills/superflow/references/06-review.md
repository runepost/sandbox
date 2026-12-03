# Phase 6: REVIEW

Output: `superflow/tasks/task-{id}/06-REVIEW.md`

Precondition: `05-TEST.md` is approved (asking for the review approves it) and the code changes are in the working tree or branch. Process comments/questions first.

Goal: an honest, independent review of the actual diff against the SPEC, then against code standards, quality and security. Review the code as it is, not as the log says it is. Do not modify code in this phase; report only.

## Process

1. **Get the real diff.** Confirm you are on `{branch}`. Determine the base branch (the default branch from *Project configuration*, unless the user says otherwise). The work should be committed on the task branch, so `git diff <base>...{branch}` is the main diff. Also run `git status --short`: uncommitted tracked changes (`git diff HEAD`) and **untracked files** (`??`, which no diff shows) that belong to the task are read in full too and reported as a Minor `[quality]` finding ("work not committed"). Ignore unrelated files (local config, build artefacts). Name the exact set in the *Reviewed:* line. Read every changed file fully, not just hunks, including new tests. Ignore `.ai/`.
2. **Spec compliance** (code vs SPEC). For each `R#` and `AC#`: find the code and test that satisfy it. Mark `met`, `partially met`, `not met`, or `untestable`, with `file:line` evidence. Also look for the reverse: changes that no requirement asks for (scope creep).
3. **Plan compliance.** Compare against PLAN steps and the log's *Deviations*. Flag undeclared deviations.
4. **Code review**: first the project's coding standard file (`CODING-STANDARD.md`, see *Coding standard* in SKILL.md) rule by rule against the diff, then the project rules in `CLAUDE.md`/`AGENTS.md` and their local files, then the generic checklists below. Cite rule IDs in findings (`[standards: S2]`). If no coding standard file exists, say so in the review and review against linters/configs and neighbouring code. Also check `05-TEST.md`: is every `R#`/`AC#` covered by a passing test or scenario?
5. **Verify claims**: re-run the key checks from `04-CODE.md` and `05-TEST.md` (tests, static analysis, style) if you can, via the project's command runner (see *Project configuration* in SKILL.md). Report your own results, not the log's. If a check cannot run, record `not run: {reason}`; a requirement whose only evidence is an unrun test is at best `met (unexecuted)` and gets a Major finding.
6. **Write the file** with a clear verdict.

## Template

```markdown
# REVIEW — {task-id}: {title}

- Source: {source-url | local}
- Updated: {date}
- Reviewed: {base}...{head or "working tree"}, N files, +X/-Y lines

## Verdict
**Approve** | **Approve with changes** | **Changes required**: one-sentence reason.

## Spec compliance
| ID | Status | Evidence |
|----|--------|----------|
| R1 | met | `path/to/file:42`, `path/to/test::testX` |
| AC2 | not met | no test covers the empty-list case |

Out-of-scope changes: none / list.

## Findings
Ordered by severity. Each has an ID so the user can reference it.

### Blocker
- **F1** `path/to/file:57` [security] Description of the problem, why it matters, suggested fix.

### Major
- **F2** …

### Minor
- **F3** …

### Nit
- **F4** …

## Coding standard
`CODING-STANDARD.md`: {followed | violations: F2, F5 | not present}. Legacy exceptions applied: none / list.

## Checks run
| Check | Result |
|-------|--------|
| Tests | … |
| Static analysis | … |
| Code style | … |
| Dependency audit | … |

## Manual test links
What a human should click/run to confirm (from the SPEC), plus anything extra worth trying.

## Positive notes
Brief; what was done well (keeps the review balanced and tells the author what to keep doing).
```

Severity guide: **Blocker** = wrong behaviour vs the SPEC, security hole, data loss, broken build/tests. **Major** = likely bug, missing test for a requirement, serious maintainability problem. **Minor** = worthwhile improvement. **Nit** = taste; say "optional".

Tag each finding: `[spec]`, `[correctness]`, `[security]`, `[standards]`, `[quality]`, `[performance]`, `[tests]`.

## Checklists

The project's coding standard and security rules (`CODING-STANDARD.md`, `CLAUDE.md`/`AGENTS.md`, local files) come first; the lists below only add what they do not cover. Then, as relevant to the language and stack:

**Correctness**: null/empty handling, off-by-one, time zones and date handling, loose vs strict comparison, integer/float money handling, transactions around multi-write operations, idempotency of retried jobs, error paths and exceptions, resource cleanup, concurrency.

**Standards**: the project's linter/formatter and naming rules, full type information where the language supports it, no deprecated features, no unused or commented-out code, no debug leftovers (stray prints/dumps/log lines).

**Quality**: single responsibility, small functions, no duplicated logic, sensible abstractions (not speculative), clear names, comments explain why, consistent with neighbouring code, simple over clever, public API changes deliberate.

**Security** (OWASP-minded): injection (SQL, command, template), XSS/output escaping, CSRF, authentication and authorisation on every new path (including IDOR: is the object owned by the user?), mass assignment, input validation, file uploads (type, size, storage outside the web root, random names), path traversal, deserialisation/eval/dynamic includes with user data, SSRF and open redirects, secrets/PII in code or logs, weak randomness/hashing, session/cookie flags, rate limiting for sensitive endpoints, new dependencies (audit, maintenance, licence).

**Performance**: N+1 queries, unbounded result sets or loops, missing indexes for new queries, work done in loops that could be batched, heavy synchronous work in request paths.

**Tests**: each `R#`/`AC#` covered; failure and edge cases, not only the happy path; tests assert behaviour rather than implementation; deterministic (no real time, network, or random); no tests weakened or skipped.

## After the review

- **Changes required / with changes**: tell the user which findings to fix. On their go-ahead, rewind `status` to `code`: fix, add a *Review fixes* section to `04-CODE.md` listing the finding IDs resolved (commit as `{task-id}: review fixes F1, F2`), update/re-run the affected tests in `05-TEST.md`, then re-run REVIEW. In the new review, record which earlier findings are `resolved`.
- **Approve**: ask for approval to move to PR.