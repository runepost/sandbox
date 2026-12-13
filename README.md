# Superagent

One container with four coding-agent harnesses (Claude Code, OpenCode, GitHub Copilot CLI, Pi), the [Runepost agent](https://github.com/runepost/agent) and `uvx`/`npx` for MCP servers.

Runepost watches a task source (GitHub Issues or ClickUp), and walks each task you assign to it through a flow of steps (spec, plan, implement, test, ...) in its own git worktree. Every step is run by the harness you choose. It commits locally and never pushes.

> **Safety.** The agents edit files and spend money unattended, and the container is their sandbox: the mounted project is the blast radius. Give the harnesses a narrow `GH_TOKEN` (push branches, open PRs, nothing else), and limit who can add the machine label to an issue: that is permission to run code.

## Quick start

Needs Docker with Compose v2, a git repository (your *project*) and a GitHub repo with Issues. Run everything from the project root.

**1. Get the compose file and your tokens.**

```bash
curl -fsSL https://raw.githubusercontent.com/nerdbynature/superagent/main/config/compose.example.yaml -o compose.yaml
printf 'PUID=%s\nPGID=%s\nGITHUB_TOKEN=\nGH_TOKEN=\n' "$(id -u)" "$(id -g)" > .env
```

Fill in `.env`: `GITHUB_TOKEN` (issues: triage or write access, used by Runepost only) and `GH_TOKEN` (a narrow token for the agents: push branches, open PRs). Add `.env` to your `.gitignore`.

**2. Log in a harness once** (or set `ANTHROPIC_API_KEY` in `.env` and skip this). The login is kept in a Docker volume.

```bash
docker compose run --rm superagent claude
```

**3. Create the config.**

```bash
docker compose run --rm superagent runepost init
```

Edit `.runepost/config.yaml`, four values:

```yaml
machine-name: superagent            # label that claims an issue (the default is the random container id)
sources:
  github:
    repo: your-org/your-repo        # owner/name of the repo with the issues
    assignee: your-github-login
repo:
  worktrees-dir: .runepost/worktrees   # must be inside the mount
```

`init` writes a ClickUp sample; replace the `sources.clickup` block by `sources.github` as shown in the comments of that file, and use `github:` instead of `clickup:` in the `status:` and `done:` maps of `.runepost/flows/*.yaml`. Statuses are labels (`status:Spec`, ...), GitHub creates them on first use.

**4. Check it.**

```bash
docker compose run --rm superagent runepost validate
```

**5. Start.**

```bash
docker compose run --rm -d superagent daemon
```

Now assign an issue to yourself and add the label `superagent` (your `machine-name`). Runepost picks it up within a minute; follow along with `docker compose exec -u agent superagent runepost status`. The branch it creates is in your project, ready for you to push and open the PR.

That is the whole loop. Stop with `docker compose stop` (running steps finish first).

## Try it without risk

The sandbox is its own repository, `superagent-sandbox`, expected at `../superagent-sandbox` (see [docs/testing.md](docs/testing.md)). It is a project with a finished `.runepost/` (five flows from "free, no AI" to "three harnesses reviewing each other") and its own compose file:

```bash
make test-up       # shell in a throwaway container with the sandbox mounted
```

[docs/testing.md](docs/testing.md) has the walkthrough.

## Going deeper

| Doc | Covers |
|-----|--------|
| [docs/guide.md](docs/guide.md) | mounts, harness logins and API keys, git/SSH access, MCP servers, ClickUp, cron, running permanently, troubleshooting |
| [docs/testing.md](docs/testing.md) | the test sandbox and its flows |
| [docs/building.md](docs/building.md) | building the image, pinning versions, CI |
| [Runepost docs](https://github.com/runepost/agent) | the config, flow and step reference |

## In the image

Debian trixie, Node 22, `uv`, git, ripgrep, jq, openssh-client, cron, the harnesses `claude`, `opencode`, `copilot` and `pi`, and the `runepost` binary.
