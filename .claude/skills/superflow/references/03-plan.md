# Phase 3: PLAN

Output: `superflow/tasks/task-{id}/03-PLAN.md`

Precondition: `02-SPEC.md` exists. Being asked to create the plan approves the SPEC (see SKILL.md).

Goal: a technical spec-to-code plan concrete enough that CODE can execute it without redesigning anything, and small enough to review in a few minutes.

## Process

1. **Re-read the SPEC** and process any comments/questions first.
2. **Explore the codebase for real.** Find the actual files, classes, services, routes, migrations, config and tests involved. Follow existing patterns (naming, directory layout, DI, error handling, how similar features were built). Cite real paths.
3. **Choose the simplest approach that satisfies the SPEC.** If there are genuinely different options with trade-offs, list 2 to 3 in the file with a recommendation. If the choice is significant, add a `question` block. Note anything that looks ADR-worthy for the PR phase.
4. **Break the work into small ordered steps**, each independently verifiable, each tied to requirements.
5. **Write the file.**

## Template

```markdown
# PLAN — {task-id}: {title}

- Source: {source-url | local}
- Updated: {date}
- Branch: {branch}

## Approach
Short description of the chosen design and why. Alternatives considered (only if real).

## Affected areas
| Path | Change |
|------|--------|
| path/to/existing-file | modify: add … |
| path/to/new-file | new |
| path/to/test-file | new |

## Steps
- **P1** (R1, AC1) — What to do, in which file(s). How to verify (test name / command).
- **P2** (R2) — …

## Data & configuration
Migrations (up and down), new config keys/env vars, DI/service registration, queues/cron, feature flags.

## Dependencies
New third-party packages, if any: name, why, license, maintenance status, compatibility with the project's runtime/language version. Default: none.

## Test plan
- Unit: …
- Integration/functional: …
- Commands to run: (use the project's real commands from its configuration; never invent one)

## Risks & rollback
What could break, who is affected, how to revert (migration down, flag off).

## Traceability
| Requirement | Steps |
|-------------|-------|
| R1 | P1, P3 |
| R2 | P2 |

## ADR candidates
Decisions in this plan that may deserve an ADR (or "none").
```

## Planning guidance

- Check the language/runtime constraint in the project manifest (`composer.json`, `package.json`, `pyproject.toml`, `go.mod`, …). Plan only features the project's minimum version supports.
- Follow the patterns the codebase already uses (dependency injection style, immutability, error handling, layering).
- Plan boundary validation (request/CLI/queue input) and where authorisation is checked.
- Plan tests first for each step where practical: what proves R/AC is met.
- Database changes: migration + rollback, index implications, backward-compatible deploy order (expand, migrate, contract).
- Apply the project's own standards (`CODING-STANDARD.md`, `CLAUDE.md`/`AGENTS.md` and local files) before generic ones; mention the rule IDs a step must respect.

## Quality bar

- Every `R#` appears in the traceability table. Every step references at least one `R#`.
- No step says "refactor as needed" or similar. Each is specific.
- No scope creep: anything not in the SPEC goes to a "Follow-ups" note, not a step.
- Paths and symbols in the plan exist (or are explicitly marked "new").