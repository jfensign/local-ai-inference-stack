#!/usr/bin/env bash
# Build the llama-swap image (llama-swap:local) with a FRESH Basalt runtime.
#
# The root Dockerfile COPYs ./basalt from the host, so a plain
# `docker compose build llama-swap` would silently ship whatever runtime
# happens to sit in ./basalt. This wrapper refreshes it first:
# download-basalt.sh re-resolves the latest GitHub release on every run and
# re-installs ./basalt only when the tag changed. Pin a release with
# BASALT_TAG=vX.Y.Z ./scripts/build-image.sh (passed through).
#
# After the build it prints the Basalt version baked into the image.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/download-basalt.sh --runtime-only "$@"

TAG=$(grep -m1 '^TAG=' downloads/basalt-runtime.env | cut -d'=' -f2)
echo "== Building llama-swap:local with Basalt $TAG"
docker compose build llama-swap

echo "== Image check: basalt --version inside llama-swap:local"
docker run --rm --entrypoint /opt/basalt/bin/basalt llama-swap:local --version \
  || echo "WARNING: version check failed — compare with target tag $TAG"
echo "target tag: $TAG"
