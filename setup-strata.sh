#!/usr/bin/env bash
# setup-strata.sh — one-time prep for the Strata backend (llama-swap).
#
# What it does:
#   1. Clones Niko1221/Strata into ./strata and pins it to STRATA_REV
#   2. (added in a later phase) runs Strata's in-container setup inside the
#      llama-swap:local image; setup.py downloads the model pack itself into
#      ./strata/data (idempotent, resumable, sha256-verified) and produces
#      ./strata/strata-nvfp4-nvfp4.json
#
# The pack is NOT pulled via the hf-downloader compose service: its ./models
# layout cannot feed setup.py's data/packs/nvfp4 layout, and a second copy
# would waste 119 GiB + ~2h (partner decision 2026-11-15).
#
# Idempotent: every phase skips itself when its output already exists.
#
# Usage: ./setup-strata.sh
set -euo pipefail
cd "$(dirname "$0")"

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

# --- Pinned values -----------------------------------------------------------
# Strata source checkout (pin — a drifting rev changes the generated config,
# the engine contract, and the pack layout).
STRATA_REV="${STRATA_REV:-13eedf552417a6a791a7d13c6597e24300ee3a09}"
STRATA_URL="https://github.com/Niko1221/Strata"
STRATA_DIR="strata"

# --- 1. Strata clone + pin ---------------------------------------------------
if [ ! -f "$STRATA_DIR/setup.py" ]; then
  say "Cloning $STRATA_URL into ./$STRATA_DIR"
  git clone "$STRATA_URL" "$STRATA_DIR"
else
  say "strata checkout present — checking pin"
fi
if [ "$(git -C "$STRATA_DIR" rev-parse HEAD)" != "$STRATA_REV" ]; then
  say "Pinning ./$STRATA_DIR to $STRATA_REV"
  git -C "$STRATA_DIR" fetch --depth 1 origin "$STRATA_REV"
  git -C "$STRATA_DIR" checkout "$STRATA_REV"
else
  say "strata checkout present at pinned rev — skipping clone"
fi
[ "$(git -C "$STRATA_DIR" rev-parse HEAD)" = "$STRATA_REV" ] \
  || fail "strata checkout is not at pinned rev $STRATA_REV"

# --- 2. In-container setup ---------------------------------------------------
# Runs Strata's own setup.py INSIDE the llama-swap:local image so the venv and
# generated config match the runtime interpreter (Python 3.12). setup.py:
#   * creates /strata/.venv
#   * fetches the prebuilt engine (signed feed, digest-verified)
#   * downloads the ~119 GiB NVFP4 pack into /strata/data (resumable, sha256)
# The image lacks ensurepip, so python3.12-venv + git are installed via apt
# first (cheap, re-run every time; the whole phase skips once done).
# NOTE: --entrypoint sh is required — the image's ENTRYPOINT is the llama-swap
# server binary, which eats all arguments.
if [ ! -f "$STRATA_DIR/strata-nvfp4-nvfp4.json" ]; then
  say "Running Strata in-container setup (~119 GiB download, can take hours)"
  docker run --rm --entrypoint sh --gpus all \
    -v "$PWD/$STRATA_DIR:/strata" \
    -w /strata \
    llama-swap:local \
    -c 'apt-get update -qq >/dev/null && apt-get install -y -qq python3.12-venv git >/dev/null && exec ./setup.sh --yes --no-start --family nvfp4 --model NVFP4 --data-dir /strata/data'
else
  say "strata-nvfp4-nvfp4.json present — skipping in-container setup"
fi

# --- 3. Verify ----------------------------------------------------------------
# setup.py exits 0 even when a download step fails, so the presence of the
# generated config is the honest completion signal the gate above keys on.
python3 - "$STRATA_DIR/strata-nvfp4-nvfp4.json" <<'EOF'
import json, sys
path = sys.argv[1]
cfg = json.load(open(path))
assert cfg.get("exe"), f"{path}: missing exe"
assert cfg.get("args"), f"{path}: missing args"
print(f"config OK: {path} exe={cfg['exe']}, model={cfg.get('model_name')}, args={len(cfg['args'])} items")
EOF