import sys
from pathlib import Path

# Make `organizer/` importable (params, gen_scad) when pytest runs from repo root.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
