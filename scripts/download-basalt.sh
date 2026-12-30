#!/usr/bin/env bash
# Download Basalt assets: runtime (GitHub release, linux-x64) + the seven
# .basalt model packs registered in llama-swap/config.yaml.
#
# Layout produced:
#   ./basalt/                                          <- extracted runtime
#   models/Qwen3.8-FN-NVFP4-DQ6_K.basalt               (~123 GB)
#   models/Qwen3.8-FN-Uncensored-NVFP4-DQ6_K.basalt    (~123 GB)
#   models/Mistral-5-Nano-Preview-MXFP4.basalt         (~56 GB)
#   models/NemoChonk-Nano-95B-A7B-Heretic-MXFP4.basalt (~56 GB)
#   models/DeepSeek-V4.1-Flash-1214-UD-IQ1_M.basalt    (~243 GB)
#   models/Muse-Glimmer-1.5-30B-NVFP4.basalt          (~18 GB)
#   models/Muse-Glimmer-1.5-30B-Unbound-NVFP4.basalt  (~18 GB)
#
# Idempotent: re-running skips completed steps. Pin a release with
# BASALT_TAG=vX.Y.Z. --runtime-only fetches just the engine into ./basalt/
# (what the Docker image build needs) and skips the model packs.
set -euo pipefail
cd "$(dirname "$0")/.."

RUNTIME_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --runtime-only) RUNTIME_ONLY=1 ;;
    *) echo "unknown argument: $arg"; exit 1 ;;
  esac
done

# Releases move fast — resolve the latest tag via the API on every run so an
# image build can never ship a stale engine. The API result is cached in
# downloads/basalt-release.env only as an offline fallback. BASALT_TAG=vX.Y.Z
# pins a release explicitly and skips the API entirely.
ENVF=downloads/basalt-release.env
mkdir -p downloads
CACHED_TAG=""
if [ -s "$ENVF" ]; then
  CACHED_TAG=$(grep -m1 '^TAG=' "$ENVF" | cut -d'=' -f2)
fi
if [ -n "${BASALT_TAG:-}" ]; then
  TAG="$BASALT_TAG"
else
  TAG=""
  for try in 1 2 3 4 5; do
    REL_JSON=$(curl -fsSL https://api.github.com/repos/jesdga95/basalt/releases/latest) && break
    echo "release API attempt $try failed; sleeping 60s"; sleep 60
  done
  TAG=$(printf '%s\n' "${REL_JSON:-}" | grep -m1 '"tag_name"' | cut -d'"' -f4)
  if [ -z "$TAG" ]; then
    if [ -n "$CACHED_TAG" ]; then
      TAG="$CACHED_TAG"
      echo "WARNING: release API unreachable, falling back to cached $TAG"
    else
      echo "release resolution failed"; exit 1
    fi
  else
    printf 'TAG=%s\n' "$TAG" > "$ENVF"
  fi
fi
echo "target Basalt release: $TAG"
PRE="basalt-${TAG}-linux-x64"
URL="https://github.com/jesdga95/basalt/releases/download/${TAG}/${PRE}.tar.gz"

echo "== [1/9] Basalt runtime $TAG"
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

if [ "$RUNTIME_ONLY" = 1 ]; then
  echo "--runtime-only: skipping model packs"
  exit 0
fi

# One pack per llama-swap/config.yaml entry. Idempotent: a non-empty file
# under models/ is left alone; delete it and re-run to re-fetch.
fetch_pack() { # $1=step label $2=hf repo $3=file [ $4=revision ]
  local step=$1 repo=$2 file=$3 rev=${4:-}
  echo "== [$step] $file"
  if [ -s "models/$file" ]; then
    echo "-- models/$file exists, skipping"
    return 0
  fi
  if [ -n "$rev" ]; then
    hf download "$repo" "$file" --local-dir models --revision "$rev"
  else
    hf download "$repo" "$file" --local-dir models
  fi
}

fetch_pack "2/9" jesdga/Qwen3.8-Flash-Next-Basalt Qwen3.8-FN-NVFP4-DQ6_K.basalt
fetch_pack "3/9" klee100/Qwen3.8-Flash-Next-Uncensored-Basalt Qwen3.8-FN-Uncensored-NVFP4-DQ6_K.basalt
fetch_pack "4/9" jesdga/Mistral-5-Nano-Basalt Mistral-5-Nano-Preview-MXFP4.basalt
fetch_pack "5/9" L3Digital/NemoChonk-Nano-95B-A7B-Heretic-Basalt NemoChonk-Nano-95B-A7B-Heretic-MXFP4.basalt
fetch_pack "6/9" jesdga/DeepSeek-V4.1-Flash-1214-Basalt DeepSeek-V4.1-Flash-1214-UD-IQ1_M.basalt
fetch_pack "7/9" jesdga/Muse-Glimmer-1.5-Basalt Muse-Glimmer-1.5-30B-NVFP4.basalt

# Muse Glimmer Unbound ships a SHA256SUMS.txt; verify against it when the
# pack is freshly fetched (a pre-existing pack is trusted, as above).
echo "== [8/9] Muse-Glimmer-1.5-30B-Unbound-NVFP4.basalt"
if [ -s models/Muse-Glimmer-1.5-30B-Unbound-NVFP4.basalt ]; then
  echo "-- models/Muse-Glimmer-1.5-30B-Unbound-NVFP4.basalt exists, skipping"
else
  hf download nokeepai/Muse-Glimmer-1.5-30B-Unbound-Basalt \
    Muse-Glimmer-1.5-30B-Unbound-NVFP4.basalt --local-dir models
  mkdir -p downloads/muse-glimmer-unbound
  hf download nokeepai/Muse-Glimmer-1.5-30B-Unbound-Basalt SHA256SUMS.txt \
    --local-dir downloads/muse-glimmer-unbound
  (cd models && grep ' Muse-Glimmer-1.5-30B-Unbound-NVFP4.basalt$' \
    ../downloads/muse-glimmer-unbound/SHA256SUMS.txt | sha256sum --check -)
fi

echo "== [9/9] pack inventory"
ls -lh models/*.basalt

echo "ALL DOWNLOADS DONE $(date)"
