# Building and versions

The image is Debian trixie with Node 22, `uv`, git, ripgrep, jq, openssh-client, cron, four harnesses and the `runepost` binary (downloaded from a [runepost/agent](https://github.com/runepost/agent) release).

| Harness | Command | npm package |
|---------|---------|-------------|
| Claude Code | `claude` | `@anthropic-ai/claude-code` |
| OpenCode | `opencode` | `@opencode/cli` |
| GitHub Copilot CLI | `copilot` | `@github/copilot` |
| Pi | `pi` | `@mariozechner/pi-coding-agent` |

## Build

```bash
make versions            # print the latest exact version of each tool
make build               # host architecture, loaded into local docker, tags {year}.{week} and latest
make build PUSH=1        # linux/amd64 + linux/arm64, pushed to the registry
```

`make build` resolves exact versions first, so unchanged versions hit the layer cache. Plain `docker compose build` also works and uses the `:-latest` defaults.

Pin a tool:

```bash
docker compose build --build-arg CLAUDE_VERSION=2.0.0
```

Build arguments: `NODE_VERSION`, `UV_VERSION`, `OPENCODE_VERSION`, `CLAUDE_VERSION`, `COPILOT_VERSION`, `PI_VERSION`, and for the binary `AGENT_REPO` (default `runepost/agent`) and `AGENT_VERSION` (a release tag, default `latest`). Pin the binary with `docker compose build --build-arg AGENT_VERSION=v1.0.0`.

### The runepost binary

The image downloads `https://github.com/<AGENT_REPO>/releases/<version>/runepost-linux-<amd64|arm64>`: one static, executable asset per architecture. To try an unreleased build, put a file named `runepost` in a directory and build with `--build-context agent-dl=/path/to/dir` (a plain `docker buildx build`, not `make build`).

> **Not available yet.** `runepost/agent` has no release, so the default build fails at the download step until the first release publishes these assets. See [TODO.md](../TODO.md).

Global installs are root-owned, so harnesses cannot self-update (`DISABLE_AUTOUPDATER=1`). Rebuild instead.

## CI

[.github/workflows/build.yml](../.github/workflows/build.yml) builds and pushes `ghcr.io/nerdbynature/superagent` every Friday 21:00 UTC (or manually), then deletes weekly tags older than the last 26. The cleanup job needs a `PACKAGES_TOKEN` secret (classic PAT with `read:packages` and `delete:packages`).

## Entrypoint

[build/superagent/entrypoint.sh](../build/superagent/entrypoint.sh) starts as root only to remap `agent` to `PUID`/`PGID`, fix ownership of the home volume, optionally start cron, then drops privileges with `gosu`. It keeps the command as its child to handle `docker stop`: it waits for every running `runepost run` and otherwise exits right away, hanging up interactive shells (which ignore SIGTERM).

`docker exec` would use that root user too, so interactive `bash` and the harness and tool commands (`claude`, `runepost`, `git`, …) switch to `agent` by themselves ([as-agent.sh](../build/superagent/as-agent.sh)). Other commands, such as `ls` or `sh`, still run as root; add `-u agent` for those. For a root shell: `docker exec -it -e SUPERAGENT_ROOT=1 <container> bash`.
