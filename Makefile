IMAGE      ?= ghcr.io/nerdbynature/superagent
# ISO year + ISO week, e.g. 2026.48
TAG        ?= $(shell date +%G.%V)
NODE_MAJOR ?= 22
PLATFORMS  ?= linux/amd64,linux/arm64
BUILDER    ?= superagent
PUSH       ?=

.PHONY: build versions doctor test-up test-daemon test-reset

# Full readiness check in the running container (logins, agents, skills, and a
# live prompt per harness). Add DOCTOR_ARGS=--quick to skip the live prompts.
doctor:
	docker compose exec -u agent superagent superagent-doctor $(DOCTOR_ARGS)

# Print the exact versions a build would use.
versions:
	@NODE_MAJOR=$(NODE_MAJOR) ./scripts/versions.sh

# Build with exact versions (unchanged versions -> cached layers), tagged
# $(TAG) and latest.
#   make build           host architecture only, loaded into local docker
#   make build PUSH=1    linux/amd64 + linux/arm64, pushed to the registry
# (`make build --push` is impossible: make rejects unknown options.)
build:
	@set -e; \
	v="$$(NODE_MAJOR=$(NODE_MAJOR) ./scripts/versions.sh)"; echo "$$v"; \
	args="$$(echo "$$v" | sed 's/^/--build-arg /')"; \
	tags="-t $(IMAGE):$(TAG) -t $(IMAGE):latest"; \
	if [ -n "$(PUSH)" ]; then \
	  docker buildx inspect $(BUILDER) >/dev/null 2>&1 || \
	    docker buildx create --name $(BUILDER) --driver docker-container >/dev/null; \
	  docker buildx build --builder $(BUILDER) --platform $(PLATFORMS) \
	    --cache-from type=registry,ref=$(IMAGE):buildcache \
	    --cache-to type=registry,ref=$(IMAGE):buildcache,mode=max \
	    $$args $$tags --push -f build/superagent/Dockerfile .; \
	else \
	  docker buildx build $$args $$tags --load -f build/superagent/Dockerfile .; \
	  echo "Built $(IMAGE):$(TAG) and :latest for this host (not pushed; use PUSH=1)"; \
	fi

# --- Test sandbox (./test, compose.test.yaml) -------------------------------
SANDBOX_DIR ?= ../superagent-sandbox
export SANDBOX_DIR
TEST_COMPOSE = docker compose -f compose.test.yaml
export PUID ?= $(shell id -u)
export PGID ?= $(shell id -g)

# Shell in the test container (prepares the sandbox git repo first).
test-up:
	$(TEST_COMPOSE) run --rm superagent-test

# Run the runepost loop against the sandbox in the background.
test-daemon:
	$(TEST_COMPOSE) run -d --rm superagent-test bash -c './setup.sh && exec runepost run --watch'

# Throw away task state and worktrees (keeps config, flows, logins).
test-reset:
	cd $(SANDBOX_DIR)/.runepost && rm -rf tasks archive state locks worktrees controller
