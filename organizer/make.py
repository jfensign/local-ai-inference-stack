#!/usr/bin/env python3
"""Build orchestrator — regenerate params.scad, render STLs, emit manifest.

Usage:
  python3 organizer/make.py              # full build (all parts -> organizer/stl/)
  python3 organizer/make.py collar       # single part, by STL stem
Plan: docs/superpowers/plans/2026-12-07-carousel-organizer.md (Task 2 skeleton,
Task 7 completes PARTS + test_build_all).
"""

import hashlib
import json
import subprocess
import sys
import time
from pathlib import Path

import gen_scad

ROOT = Path(__file__).resolve().parent
SCAD_DIR = ROOT / "scad"
STL_DIR = ROOT / "stl"

# (stl stem, scad source, extra command-line defines) — Task 7 completes this.
PARTS = [
    ("collar", "collar.scad", []),
    ("base_plate", "base_plate.scad", []),
    ("roller", "roller.scad", []),
]


def openscad_render(scad: Path, stl: Path, defines=()) -> None:
    stl.parent.mkdir(parents=True, exist_ok=True)
    # this OpenSCAD build resolves relative includes only via -I search paths
    cmd = ["openscad", "--hardwarnings", "-o", str(stl), *defines, str(scad)]
    proc = subprocess.run(cmd, check=False, capture_output=True, text=True, timeout=900)
    blob = (proc.stdout + proc.stderr).lower()
    if "parser error" in blob or "can't parse" in blob:
        # This OpenSCAD build resolves relative includes only relative to the
        # CWD, has no -I flag, and misreports the failure as a parse error.
        # Render from inside the scad dir so `include "params.scad"` resolves.
        proc = subprocess.run(
            cmd,
            check=False,
            capture_output=True,
            text=True,
            timeout=900,
            cwd=SCAD_DIR,
        )
        blob = (proc.stdout + proc.stderr).lower()
    if proc.returncode != 0 or "parser error" in blob or "can't parse" in blob:
        raise RuntimeError(
            f"openscad failed for {scad.name} (exit {proc.returncode}):\n"
            f"{(proc.stdout + proc.stderr)[:2000]}"
        )


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build(names=None) -> list[dict]:
    gen_scad.write_params_scad()
    parts = PARTS if names is None else [p for p in PARTS if p[0] in names]
    known = {p[0] for p in PARTS}
    unknown = set(names or ()) - known
    if unknown:
        raise SystemExit(f"unknown part(s): {sorted(unknown)} — known: {sorted(known)}")
    entries = []
    for stem, scad, defines in parts:
        stl = STL_DIR / f"{stem}.stl"
        t0 = time.time()
        openscad_render(SCAD_DIR / scad, stl, defines)
        entries.append(
            {
                "stl": stl.relative_to(ROOT.parent).as_posix(),
                "sha256": sha256(stl),
                "bytes": stl.stat().st_size,
                "seconds": round(time.time() - t0, 1),
            }
        )
    return entries


def main(argv=None) -> int:
    entries = build(argv)
    manifest = {"schema": 1, "parts": entries}
    (STL_DIR / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    for e in entries:
        print(f"{e['stl']}  {e['bytes']}B  {e['seconds']}s")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:] or None))
