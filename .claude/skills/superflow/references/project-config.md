# Project configuration for superflow

superflow is project-agnostic. Everything specific to a project belongs in a section titled `superflow` in the project's `CLAUDE.md` (or `AGENTS.md`), or in the local, uncommitted `CLAUDE.local.md` (or `AGENTS.local.md`). Add only what cannot be detected from the repo; delete lines that do not apply.

## Which file for what

Precedence, lowest to highest: `CLAUDE.md`/`AGENTS.md` → local files (`CLAUDE.local.md`, `AGENTS.local.md`, other `*.local.md` they reference). Later wins.

| Put it in | What |
|-----------|------|
| `CLAUDE.md` (committed) | Default branch, test/lint commands, docs locations, PR settings, ClickUp/other status mapping, short rules. Things every developer shares. |
| `CLAUDE.local.md` (git-ignored) | Command runner and path mapping (container names, host paths), local URLs, personal tool paths, a different default branch on your machine. |
| `CODING-STANDARD.md` (committed) | The detailed coding rules, see below. |

## Template

```markdown
## superflow

- Default branch: main
- Command runner: run project commands on the host.
    # or, e.g. in a container; {workdir} is the workdir path, {container-workdir} its path inside the container:
    # docker exec -i -w {container-workdir} app-web-1 <command>
    # Path mapping: host /Users/me/dev/app → container /var/www/app (worktrees: …/.ai/worktrees/<name>/…)
- Commands:
    - Test: `composer test`
    - Lint/format: `composer lint`
    - Static analysis: `vendor/bin/phpstan analyse`
    - Dependency audit: `composer audit`
- Local run / manual test hints: web app at http://localhost:8080, CLI `php bin/console …`, seed with `…`
- Docs: ADRs in `docs/adr/`, wiki in `docs/wiki/`, changelog `CHANGELOG.md` (or "none")
- Auto-advance: code→test   # transitions that need no approval; default code→test; none = always ask; allowed: task→spec, spec→plan, plan→code, code→test, test→review (review→pr is never automatic)
- Auto tag: ClickUp tag `auto` / GitHub label `auto`   # ticket tag/label that sets `auto: true`; leave out to disable
- Auto-limit tag prefix: `auto-limit-`   # `auto-limit-review` sets `auto-limit: review` (and `auto: true`)
- PR: tool `gh`, base = default branch, title format `{type}({area}): {summary} [{task-id}]`, draft: no
- Branch types: feat | fix (add others if the project uses them)
- Coding standard: `CODING-STANDARD.md` (default location; set another path here if needed)
- Standards: short project rules and things never to do (long rules go in the coding standard file)
```

## How the phases use it

| Phase | Uses |
|-------|------|
| SPEC  | local run / manual test hints, domain rules |
| PLAN  | coding standard, docs (ADR candidates), commands for the test plan |
| CODE  | command runner, lint/static analysis commands, coding standard |
| TEST  | command runner, test command, local run hints |
| REVIEW | coding standard (checked rule by rule) and security rules, checks to re-run |
| PR    | PR settings, docs locations, changelog |

## When something is missing

1. Detect it from the repo (manifests, scripts, CI config, README).
2. Otherwise ask the user once, and offer to add the answer to the `superflow` section so it is never asked again.
3. If it still cannot be determined, write `not run: no {test|lint|…} command known` in the phase file. Never invent a command.

## CODING-STANDARD.md

The project's rulebook for code, used by PLAN, CODE and REVIEW. Keep it short, checkable and project-specific; do not restate what a linter already enforces (reference the tool instead). Give every rule an ID so reviews can cite it.

```markdown
# Coding standard

## Tooling
- Formatter/linter: `…` (config: `…`), static analysis level `…`. Must pass with no new baseline entries.

## Rules
- **S1** Types: every function has full type declarations; no untyped public API.
- **S2** Errors: throw specific exceptions; never swallow; no internals in user-facing messages.
- **S3** Data access: only via repositories; parameterised queries only.
- **S4** Tests: every bug fix has a regression test; no tests skipped to get green.
- **S5** Naming/layout: `…`

## Security
- **SEC1** Every endpoint checks authorisation server-side.
- **SEC2** No secrets in code, logs or fixtures.

## Forbidden
- `…` (e.g. global state, dynamic code execution, new service-locator calls)

## Exceptions
Legacy areas where the rules are relaxed: `path/…` (why, until when).
```

Review findings cite these IDs (e.g. `F3 [standards: S2]`).
