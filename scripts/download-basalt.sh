#!/usr/bin/env bash
# Download Basalt assets: runtime (GitHub release, linux-x64) + .basalt model
# packs for Qwen3.8-Flash-Next, Qwen3.8-Flash-Next-Uncensored and
# Qwen4-35B-A3B-Unbound (NVFP4 variants, 32GB-VRAM friendly).
#
# Layout produced:
#   ./basalt/                                    <- extracted runtime, bin/basalt is the engine
#   models/Qwen3.8-FN-NVFP4-DQ6_K.basalt         (131.68 GB)
#   models/Qwen3.8-FN-Uncensored-NVFP4-DQ6_K.basalt (131.68 GB)
#   models/Qwen4-35B-A3B-Unbound-NVFP4.basalt    (34.38 GB)
#
# Idempotent: re-running skips completed steps. Pin a release with BASALT_TAG=vX.Y.Z.
set -euo pipefail
cd /home/joseph/llama-stack

# Releases move fast — resolve the latest tag via the API once and cache it
# (unauthenticated GitHub API is 60 req/h).
ENVF=downloads/basalt-release.env
mkdir -p downloads
if [ -s "$ENVF" ]; then
  # shellcheck disable=SC1090
  source "$ENVF"
fi
if [ -n "${BASALT_TAG:-}" ]; then
  TAG="$BASALT_TAG"
elif [ -z "${TAG:-}" ]; then
  for try in 1 2 3 4 5; do
    REL_JSON=$(curl -fsSL https://api.github.com/repos/jesdga95/basalt/releases/latest) && break
    echo "release API attempt $try failed; sleeping 60s"; sleep 60
  done
  TAG=$(printf '%s\n' "$REL_JSON" | grep -m1 '"tag_name"' | cut -d'"' -f4)
  [ -n "$TAG" ] || { echo "release resolution failed"; exit 1; }
  printf 'TAG=%s\n' "$TAG" > "$ENVF"
fi
PRE="basalt-${TAG}-linux-x64"
URL="https://github.com/jesdga95/basalt/releases/download/${TAG}/${PRE}.tar.gz"

echo "== [1/3] Basalt runtime $TAG"
if [ -x basalt/bin/basalt ] && grep -q "TAG=${TAG}" downloads/basalt-runtime.env 2>/dev/null; then
  echo "-- basalt/bin/basalt already at $TAG, skipping"
else
  mkdir -p downloads/basalt
  curl -fL --retry 3 -C - -o "downloads/basalt/${PRE}.tar.gz" "$URL"
  rm -rf basalt
  tar xzf "downloads/basalt/${PRE}.tar.gz"
  # tarball extracts to ${PRE}/ with bin/, serve/, tools/, data/ inside
  mv "$PRE" basalt
  printf 'TAG=%s\n' "$TAG" > downloads/basalt-runtime.env
  echo "-- installed $(./basalt/bin/basalt --version 2>/dev/null || echo "$TAG (version check needs CUDA 13 libs; expected on host)")"
fi

echo "== [2/5] Qwen3.8-FN-NVFP4-DQ6_K.basalt (131.68 GB)"
if [ -s models/Qwen3.8-FN-NVFP4-DQ6_K.basalt ]; then
  echo "-- models/Qwen3.8-FN-NVFP4-DQ6_K.basalt exists, skipping"
else
  hf download jesdga/Qwen3.8-Flash-Next-Basalt Qwen3.8-FN-NVFP4-DQ6_K.basalt --local-dir models
fi

echo "== [3/5] Qwen3.8-FN-Uncensored-NVFP4-DQ6_K.basalt (131.68 GB)"
if [ -s models/Qwen3.8-FN-Uncensored-NVFP4-DQ6_K.basalt ]; then
  echo "-- models/Qwen3.8-FN-Uncensored-NVFP4-DQ6_K.basalt exists, skipping"
else
  hf download klee100/Qwen3.8-Flash-Next-Uncensored-Basalt \
    Qwen3.8-FN-Uncensored-NVFP4-DQ6_K.basalt --local-dir models
fi

echo "== [4/5] Qwen4-35B-A3B-Unbound-NVFP4.basalt (34.38 GB)"
if [ -s models/Qwen4-35B-A3B-Unbound-NVFP4.basalt ]; then
  echo "-- models/Qwen4-35B-A3B-Unbound-NVFP4.basalt exists, skipping"
else
  hf download nokeepai/Qwen4-35B-A3B-Unbound-Basalt \
    Qwen4-35B-A3B-Unbound-NVFP4.basalt SHA256SUMS.txt \
    --local-dir models --revision v1.4
fi

echo "== [5/5] verify Unbound pack checksum"
# SHA256SUMS.txt also lists a PLE-Q8_0 variant we do not download; check only
# the NVFP4 pack we fetched, or --check fails on the missing file.
(cd models && grep ' Qwen4-35B-A3B-Unbound-NVFP4.basalt$' SHA256SUMS.txt | sha256sum --check -)

echo "ALL DOWNLOADS DONE $(date)"
