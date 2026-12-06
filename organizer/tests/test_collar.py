"""Task 2 — universal collar mesh tests.

Source of truth: spec collar row + plan Task 2 interfaces.
Geometry under test: organizer/stl/collar.stl built by organizer/make.py.
"""

import math

import params
import pytest

trimesh = pytest.importorskip("trimesh")

from conftest import build_part

STL = "collar"


@pytest.fixture(scope="module")
def mesh():
    return trimesh.load(build_part(STL), force="mesh")


def test_bbox_is_flange_footprint_and_total_height(mesh):
    # Plan: bbox 41.5 x 41.5 x 8.5 (±0.05); height = skirt 6 + flange 2.5
    mx, my, mz = mesh.bounds[1] - mesh.bounds[0]
    assert abs(mx - params.COLLAR_FLANG_D) <= 0.05
    assert abs(my - params.COLLAR_FLANG_D) <= 0.05
    assert abs(mz - (params.COLLAR_SKIRT_H + params.COLLAR_FLANG_T)) <= 0.05


def test_no_geometry_below_zero_print_orientation(mesh):
    assert mesh.bounds[0][2] >= -1e-6


def test_60ml_is_supported_on_flange_annulus(mesh):
    # 60 ml body Ø38.9 (r 19.45) overhangs the throat (r 17) and must land on
    # the flange annulus: solid material at the annulus top face z = 8.5.
    r = (params.COLLAR_THROAT_D / 2 + params.COLLAR_FLANG_D / 2) / 2  # r=19.0
    locs = [[r * math.cos(a), r * math.sin(a), 20.0] for a in range(0, 360, 60)]
    hits, _ray, _tri = mesh.ray.intersects_location(
        locs, [[0, 0, -1]] * 6, multiple_hits=False
    )
    assert len(hits) == 6, "flange annulus not continuous"
    assert max(h[2] for h in hits) == pytest.approx(8.5, abs=0.05)


def test_throat_is_open_through_bore(mesh):
    # Ø34 throat: a ray at r=10 must pass through to z=0 (nothing inside).
    locs = [[10.0, 0, 20.0], [-10.0, 0, 20.0], [0, 10.0, 20.0], [0, -10.0, 20.0]]
    hits, _ray, _tri = mesh.ray.intersects_location(
        locs, [[0, 0, -1]] * 4, multiple_hits=False
    )
    if hits:
        assert max(h[2] for h in hits) < 0.05, "throat obstructed above bed"


def test_skirt_wall_annulus_dimensions(mesh):
    # skirt wall = annulus r 17..20.25 at mid height z=3. Probe from INSIDE
    # the material: radial rays at z=3 must exit at the OD (20.25) and the
    # bore (17.0). Vertical rays there are degenerate (curved surfaces only).
    for a in range(0, 360, 45):
        d = [math.cos(a), math.sin(a), 0.0]
        o0 = [18.6 * d[0], 18.6 * d[1], 3.0]
        o1 = [18.6 * d[0], 18.6 * d[1], 3.0]
        for origin, direction, expect in (
            (o0, d, params.COLLAR_SKIRT_D / 2),  # outer surface
            (o1, [-d[0], -d[1], 0.0], params.COLLAR_THROAT_D / 2),  # bore
        ):
            hits, _ray, _tri = mesh.ray.intersects_location(
                [origin], [direction], multiple_hits=False
            )
            assert len(hits) == 1, f"no wall hit at azimuth {a}"
            r_hit = math.hypot(hits[0][0], hits[0][1])
            assert r_hit == pytest.approx(expect, abs=0.05)


def test_30ml_throat_clearance_centers_never_grips():
    # diametral clearance 34 - 33 = 1.0 mm: centering only, never grips (<1.5)
    clr = params.COLLAR_THROAT_D - params.BOTTLE30[0]
    assert clr == pytest.approx(1.0)
    assert clr < 1.5


def test_skirt_is_press_fit_in_pocket():
    # skirt Ø40.5 into Ø40 pocket = 0.5 mm diametral interference (press)
    assert pytest.approx(0.5) == params.COLLAR_SKIRT_D - 2 * params.POCKET_R
