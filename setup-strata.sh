#!/usr/bin/env bash
# setup-strata.sh — one-time prep for the Strata backend (llama-swap).
#
# What it does:
#   1. Clones Niko1221/Strata into ./strata and pins it to STRATA_REV
#   2. (added in a later phase) runs Strata's in-container setup inside the
#      llama-swap:local image; setup.py downloads the model pack itself into
#      ./strata/data (idempotent, resumable, sha256-verified) and produces
#      ./strata/strata-nvfp4.json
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

# (Phase 2 — in-container setup — appended in a later task.)