#!/usr/bin/env bash
# setup-strata.sh — one-time prep for the Strata backend (llama-swap).
#
# What it does:
#   1. Clones Niko1221/Strata into ./strata and pins it to STRATA_REV
#   2. (added in a later phase) runs Strata's in-container setup inside the
#      llama-swap:local image; setup.py downloads the model pack itself into
#      ./strata/data (idempotent, resumable, sha256-verified) and produces
#      ./strata/strata-nvfp4-nvfp4.json
#   3. same in-container setup for the Qwen4-35B-A3B family (v0.2.26 shape
#      engine q4_lite): produces ./strata/strata-qwen4-35b-a3b-<build>.json —
#      the build (Compact/Balanced/Ultra) is Strata's own VRAM fit rule, which
#      picks Ultra on this 32 GB 5090.
#
# The pack is NOT re-downloaded into ./models: a second copy would waste
# 119 GiB + ~2h and its layout cannot feed setup.py's data/packs/nvfp4
# layout anyway (partner decision 2026-11-15).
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
# v0.2.26: adds the Qwen4-35B-A3B family (shape engine q4_lite, component
# strata-q4-lite) — required by the strata-qwen4 llama-swap backend.
STRATA_REV="${STRATA_REV:-119f81f2eff98c9a4516fe563c90cb51ff9fd9f3}"
STRATA_URL="https://github.com/Niko1221/Strata"
STRATA_DIR="strata"

# --- 1. Strata clone + pin ---------------------------------------------------
# v0.2.16 moved setup.py under terminal/; setup.sh is the stable entry point.
if [ ! -f "$STRATA_DIR/setup.sh" ]; then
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

# --- 2b. Qwen4-35B-A3B in-container setup (v0.2.26) ---------------------------
# Same image/venv as above. No --model: Strata's fit rule picks the build that
# fits this card (Ultra at >= 30 GiB VRAM). The .strata build downloads
# ~40 GiB (resumable, sha256) into /strata/data and writes
# /strata/strata-qwen4-35b-a3b-<build>.json + run-qwen4-35b-a3b-<build>.sh.
QWEN4_CFG=$(ls "$STRATA_DIR"/strata-qwen4-35b-a3b-*.json 2>/dev/null | head -n1 || true)
if [ -z "$QWEN4_CFG" ]; then
  say "Running Strata in-container setup for Qwen4-35B-A3B (~40 GiB download)"
  docker run --rm --entrypoint sh --gpus all \
    -v "$PWD/$STRATA_DIR:/strata" \
    -w /strata \
    llama-swap:local \
    -c 'apt-get update -qq >/dev/null && apt-get install -y -qq python3.12-venv git >/dev/null && exec ./setup.sh --yes --no-start --family qwen4-35b-a3b --data-dir /strata/data'
else
  say "qwen4-35b-a3b run config present ($QWEN4_CFG) — skipping in-container setup"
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