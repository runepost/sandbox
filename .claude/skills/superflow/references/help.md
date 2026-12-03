# /superflow help

Print the block below to the user as is (no other work, no file reads, no git commands). If the user asked about one topic (`/superflow help approve`), print only the relevant part.

---

**superflow**: takes a task through TASK → SPEC → PLAN → CODE → TEST → REVIEW → PR → done. One markdown file per phase in `superflow/tasks/task-{id}/`.

**Commands**
| Command | What it does |
|---|---|
| `/superflow` | Continue this workdir's task |
| `/superflow {task-id \| ticket ID \| URL}` | Load/switch to a task (no phase is run) |
| `/superflow {task} spec\|plan\|code\|test\|review\|pr` | Switch, then run that phase |
| `/superflow new {description}` | Create a local task |
| `/superflow next` | Pick up an open task: first one with your comments/answers, else one that is `for-agent: true` |
| `/superflow list` | Overview of all tasks and whose turn it is |
| `/superflow help [topic]` | This help (topics: `files`, `approve`, `questions`, `config`, `sources`, `git`) |

**Whose turn is it?** Every phase file starts with:
```
for-agent: false      # false = your turn, true = agent's turn
agent-message: …      # what the agent needs from you
```
`status` (the current phase) lives in `task-{id}.md`. You open the file of the current status and see the rest.

**Approve / hand over.** Set `for-agent: true` in the file, or say "approve" or ask for the next phase ("plan it", "implement", "test", "review", "make the PR"). The agent then runs the next phase and stops after it. It never chains phases. Open `question` blocks with an empty `A:` block approval, and the agent will ask whether to proceed anyway.

**Intake and turn tag.** `/superflow intake` creates tasks for tickets assigned to `AUTO_ASSIGNEE` and tagged `AUTO_MACHINE_NAME`. Every sync sets the tag/label `turn-user` (`AUTO_TURN_TAG`) while the task waits for you and removes it when the agent has it: filter on assignee + machine tag + `turn-user` to see what needs you.

**Auto-advance.** Some transitions need no approval. Default: `code→test` (set `Auto-advance:` in the `superflow` config section to change it, `none` to always ask). It only continues when the phase ended clean and the agent is at least 98% confident it is complete and correct: no open questions or comments, no significant deviation, no failing or unrun checks. `review→pr` is never automatic.

**Auto (per task).** `auto: true` in `task-{id}.md` (or `/superflow {task} auto on`) lets the flow continue into the next phase by itself whenever nothing needs you (98%+ agent confidence, no open questions or comments, no failures, no unrun checks). It never runs `review→pr`, and a review that requires changes stops. `auto-limit: {spec|plan|code|test|review}` (or `/superflow {task} auto-limit review`) caps it: that phase is the last one that runs automatically. Tickets switch these on with tags/labels: `auto`, and `auto-limit-review` etc. (names configurable).

**Comments and questions.** Write a fenced `comment` block anywhere in a task file and tell the agent to process it. It applies the change and deletes the block. Questions from the agent look like this:
````
```question
Question?

a) option A
b) option B
c)

A:
```
````
Answer `A: b`, or `A: c) your own answer`, or just free text. `c)` empty = custom answer.

**Files** (`superflow/tasks/task-{id}/`): `task-{id}` (one level up) · `02-SPEC` (what/why, R#, AC#) · `03-PLAN` (steps P#) · `04-CODE` (decision log) · `05-TEST` (T#) · `06-REVIEW` (findings F#) · `07-PR` · `attachments/`. The task file `superflow/task-{id}.md` sits one level up and links to all phase files, so it works in an Obsidian Base (filter on `status`, `for-agent`, `project`). `superflow/` is the project's folder in your vault (mounted from the host, git-ignored via `.git/info/exclude`). Finished tasks move to `superflow/archive/`.

**Git.** Work happens on `feat|fix/{short-title}`. Each phase commits locally (`{task-id}: …`); push and PR happen only in the PR phase after your approval. The base branch `agent-{workdir}` follows the default branch.

**Project config.** Add a section `## superflow` to the project's `CLAUDE.md` (shared) or `CLAUDE.local.md` (machine-specific): default branch, command runner, test/lint commands, docs locations, PR settings. Detailed rules go in `CODING-STANDARD.md` (checked rule by rule in REVIEW). Template: `references/project-config.md`.

**Task sources.** `superflow-clickup` (ticket ID, `CU-…`, app.clickup.com URL) and `superflow-github` (`#123`, `owner/repo#123`, issue URL) create tasks from tickets and mirror progress. No adapter = a local task. New adapters: `references/source-adapters.md`.
