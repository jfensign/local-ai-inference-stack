import sys
from pathlib import Path

# Make `organizer/` importable (params, gen_scad, build) when pytest runs from repo root.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

# Make Pyright resolve the same import surface pytest sees at runtime.
STL_DIR = Path(__file__).resolve().parents[1] / "stl"


def build_part(stem: str) -> Path:
    """Render one part via make.py and return its STL path."""
    import make

    make.build([stem])
    return STL_DIR / f"{stem}.stl"
