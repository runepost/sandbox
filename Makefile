IMAGE      ?= ghcr.io/nerdbynature/superagent
# ISO year + ISO week, e.g. 2026.48
TAG        ?= $(shell date +%G.%V)
NODE_MAJOR ?= 22
PLATFORMS  ?= linux/amd64,linux/arm64
BUILDER    ?= superagent
PUSH       ?=

.PHONY: build versions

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
	    $$args $$tags --push build/superagent; \
	else \
	  docker buildx build $$args $$tags --load build/superagent; \
	  echo "Built $(IMAGE):$(TAG) and :latest for this host (not pushed; use PUSH=1)"; \
	fi
