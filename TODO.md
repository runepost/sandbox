# Before the image builds again

The Dockerfile downloads the `runepost` binary from a release of `runepost/agent`. That repository has no release yet, so `make build` and the weekly CI image build fail at the `agent-dl` stage.

Checklist:

- [ ] `runepost/agent` publishes a release with assets `runepost-linux-amd64` and `runepost-linux-arm64` (static, `CGO_ENABLED=0`, executable). A release workflow is prepared there in `.github/workflows/release.yml` (tag `v*`).
- [ ] The repository is public, or the Dockerfile download gets a token (`--secret`).
- [ ] Optional: CI here builds the image on a schedule only; pin `AGENT_VERSION` once releases exist.

Until then, test locally with a self-built binary:

```bash
(cd ../../runepost/agent && GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build -o /tmp/runepost-dl/runepost ./cmd/runepost)
docker buildx build --build-context agent-dl=/tmp/runepost-dl -f build/superagent/Dockerfile -t superagent:dev --load .
```
