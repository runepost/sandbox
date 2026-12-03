# Phase 5: TEST

Output: test code in the repository (where feasible), plus `superflow/tasks/task-{id}/05-TEST.md`.

Precondition: `04-CODE.md` exists. Being asked to test approves CODE (see SKILL.md). Re-read SPEC (`R#`/`AC#`), PLAN (*Test plan*) and CODE, and process comments/questions first.

Goal: prove every `R#`/`AC#` with the cheapest reliable test: automated unit tests where the code allows, scenario tests run by you, and scenario tests the user has to run (browser, real data, third parties).

## Process

1. **Find the test setup.** Use the test command from *Project configuration*; otherwise look for test configs, test directories, manifest scripts and CI config. If the project has no working test harness, say so in the file and do not build one unless the PLAN or the user asks for it.
2. **Map coverage.** For each `AC#` decide: unit test, agent scenario, or user scenario. Prefer a unit test for pure logic (helpers, calculations, model methods with no request context).
3. **Write unit tests** (if a harness exists): failure and edge cases, not only the happy path; deterministic (no real time, network or randomness); assert behaviour, not implementation. Run them via the project's command runner.
4. **Run agent scenarios** yourself: the project's CLI entrypoints (see its `CLAUDE.md`), `curl` against local routes, read-only data checks. Record the exact command and the observed result.
5. **List user scenarios** that only a human can do, as a checklist with concrete steps, test data and the expected result. The user ticks them; while boxes are unticked keep `for-agent: false` with `agent-message: scenarios open`.
6. **Fix or report.** A failing test caused by the change: fix the code (log it in `04-CODE.md`) and re-run. A failure unrelated to the change: report it, do not fix the world. Never weaken or skip tests to get green.
7. **Commit** on the task branch: tests as `{task-id}: tests T1-T3`; code fixes made because of a failing test as their own commit (`{task-id}: fix {what} (T2)`). Stage explicit paths only.

## Template

```markdown
# TEST — {task-id}: {title}

- Source: {source-url | local}
- Branch: {branch}
- Updated: {date}

## Coverage
| Test | Covers | Type | Result |
|------|--------|------|--------|
| T1 | AC1 | unit: `application/tests/…::testX` | pass |
| T2 | AC2 | agent scenario | pass |
| T3 | AC3 | user scenario | open |

## Unit tests
Files added/changed, and the command (as run through the project's command runner) → result. Or: "No unit-test harness; covered by scenarios."

## Agent scenarios
- **T2** (AC2) — `{exact command}` → expected …, observed …

## User scenarios
- [ ] **T3** (AC3) — Log in as … on `http://…`, open …, do …. Expected: …

## Not tested
What is not covered and why (risk accepted by the user, or follow-up).
```

## Quality bar

- Every `AC#` appears in the coverage table.
- Results are your own observations; never mark something passed that you did not run or the user did not tick.
- Anything that could not run (environment down, tool missing) is recorded as `not run: {reason}` and stays an open user scenario. The phase is approvable only when all tests pass or the remaining gaps are explicitly accepted by the user.
