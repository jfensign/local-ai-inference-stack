import math

import numpy as np
import params
import pytest
import trimesh
from conftest import build_part


@pytest.fixture(scope="module")
def plate():
    return trimesh.load(build_part("base_plate"), force="mesh")


@pytest.fixture(scope="module")
def roller():
    return trimesh.load(build_part("roller"), force="mesh")


def firsthit(mesh, origin, direction):
    # trimesh 5.x returns (locations, ray_indices, triangle_indices)
    loc, _ray, _tri = mesh.ray.intersects_location([origin], [direction], multiple_hits=False)
    return np.asarray(loc[0]) if len(loc) else None


def test_the_invariant_that_catches_the_real_stacking_bug():
    # the plan's headline check: race floor + roller height must equal tier-1 z
    assert params.TIER_Z[0] == params.RACE_FLOOR_Z + params.ROLLER_H


def test_plate_bbox_and_bed(plate):
    (x0, _y0, z0), (x1, _y1, z1) = plate.bounds
    assert x1 - x0 == pytest.approx(params.PLATE_D, abs=0.1)
    assert z1 - z0 == pytest.approx(params.PLATE_T, abs=0.05)
    assert z0 == pytest.approx(0, abs=1e-6)
    assert z1 == pytest.approx(params.PLATE_T, abs=0.05)


def test_race_channel_floor_and_rim(plate):
    # a ray down just off the roller centreline (inside the channel, between
    # rollers) should hit the channel floor, not the rim
    r_mid = (params.RACE_R_IN + params.RACE_R_OUT) / 2
    hit = firsthit(plate, (r_mid, 0, 20), (0, 0, -1))
    assert hit is not None
    assert hit[2] == pytest.approx(params.RACE_FLOOR_Z, abs=0.05)
    # rim (top face) outside the channel
    hit = firsthit(plate, (params.RACE_R_OUT + 3, 0, 20), (0, 0, -1))
    assert hit is not None
    assert hit[2] == pytest.approx(params.PLATE_T, abs=0.05)
    # and inside the channel inner wall (clear of the Ø16 post recess)
    hit = firsthit(plate, (params.RACE_R_IN - 1.0, 0, 20), (0, 0, -1))
    assert hit is not None
    assert hit[2] == pytest.approx(params.PLATE_T, abs=0.05)


def test_post_recess(plate):
    # centre: recess floor at PLATE_T - POST_RECESS_DEPTH
    hit = firsthit(plate, (0, 0, 20), (0, 0, -1))
    assert hit is not None
    assert hit[2] == pytest.approx(params.PLATE_T - params.POST_RECESS_DEPTH, abs=0.05)
    # post base stands at PLATE_T - depth == POST_BASE_Z (5): cross-check
    assert params.PLATE_T - params.POST_RECESS_DEPTH == params.POST_BASE_Z


def test_roller_dims(roller):
    (x0, y0, z0), (x1, y1, z1) = roller.bounds
    assert x1 - x0 == pytest.approx(params.ROLLER_D, abs=0.05)
    assert y1 - y0 == pytest.approx(params.ROLLER_D, abs=0.05)
    assert z1 - z0 == pytest.approx(params.ROLLER_H, abs=0.05)
    assert z0 == pytest.approx(0, abs=1e-6)


def test_rollers_fit_the_race_without_touching(plate, roller):
    # 10 rollers on PCD 27: adjacent chord 2*13.5*sin(pi/10) = 8.34 > dia 6
    chord = 2 * (params.RACE_PCD / 2) * math.sin(math.pi / params.N_ROLLERS)
    assert chord > params.ROLLER_D + 1.0
    # rollers stand on the race floor within the channel annulus
    lo = params.RACE_FLOOR_Z + params.ROLLER_H
    assert lo == params.TIER_Z[0]  # roller tops carry tier 1 exactly
    assert params.RACE_R_OUT - params.RACE_PCD / 2 >= params.ROLLER_D / 2 - 0.5
    assert params.RACE_PCD / 2 - params.RACE_R_IN >= params.ROLLER_D / 2 - 0.5
