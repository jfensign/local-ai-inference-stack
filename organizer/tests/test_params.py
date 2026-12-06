"""Task 1 invariant + transcription tests.

Dimension source of truth:
  docs/superpowers/specs/2026-12-06-ordinary-cabinet-organizer-design.md
Invariant assertions are transcribed verbatim from the plan:
  docs/superpowers/plans/2026-12-07-carousel-organizer.md  (Task 1 Interfaces)

Where a plan invariant contradicts the spec's own numbers, the test asserts
the invariant AS PLANNED and is left failing; the contradiction is reported
to the human instead of silently resolving or editing the spec.
"""

import math

import pytest

import params
from gen_scad import write_params_scad


# ---------------------------------------------------------------- invariants

def test_post_segment_sum_reaches_top():
    # Plan: POST_BASE_Z + 2*163 == POST_TOP_Z
    assert params.POST_BASE_Z + 2 * 163 == params.POST_TOP_Z


def test_block_t3_post_stack():
    # Plan: TIER_Z[2] - (TIER_Z[1] + TRAY_BASE_T) == 136  (T3 block post;
    # equivalently 159 + 136 == 295: T3 post stands on T2 flange top z=159)
    assert params.TIER_Z[2] - (params.TIER_Z[1] + params.TRAY_BASE_T) == 136
    assert 159 + 136 == params.TIER_Z[2]


@pytest.mark.xfail(
    strict=True,
    reason="CONTRADICTION: plan asserts TRAY_BODY+2*FLANGE_W-0.5==TRAY_LEN "
    "(0.5 mm cheek overlap); spec numbers 174+2*28==230 sum exactly. "
    "Needs human arbitration; spec sum currently implemented.",
)
def test_tray_fit_flange_overlap():
    # Plan (as written): TRAY_BODY + 2*FLANGE_W - 0.5 == TRAY_LEN
    # Spec transcription: 174 + 2*28 == 230 exactly (flanges flush with both
    # tray ends, no overlap stated) -> this planned invariant FAILS by 0.5 mm.
    assert params.TRAY_BODY + 2 * params.FLANGE_W - 0.5 == params.TRAY_LEN


def test_60ml_on_T1_clearance_under_T2():
    # Plan: TIER_Z[1] - (TIER_Z[0] + DISC_T - POCKET_DEPTH + BOTTLE60[1]) == 3
    # Spec: "60 ml on T1 tops at z = 146 -> 3 mm under T2 disc"
    clearance = params.TIER_Z[1] - (
        params.TIER_Z[0] + params.DISC_T - params.POCKET_DEPTH + params.BOTTLE60[1]
    )
    assert clearance == 3


@pytest.mark.xfail(
    strict=True,
    reason="CONTRADICTION: plan requires chord 2*r*sin(pi/8)==42.0 +/-0.05 "
    "(2.0 mm webs); with the spec's own r=48.5 and 8 pockets the chord is "
    "37.12 mm and D40 pockets overlap ~2.9 mm. No ring radius satisfies both "
    "chord 42.0 and the spec's 2.5 mm rim wall. Needs human arbitration.",
)
def test_carousel_chord_pitch_is_42():
    # Plan: 2*POCKET_RING_R*sin(pi/8) == 42.0 (+/-0.05)
    # Spec: "8 pockets at r = 48.5 mm ... Chord pitch 42.0 mm"
    chord = 2 * params.POCKET_RING_R * math.sin(math.pi / 8)
    assert abs(chord - 42.0) <= 0.05


def test_collar_throat_centers_30ml_never_grips():
    # Spec collar row: throat D34; 30 ml bottle D33.
    # Plan review focus: clearance 34-33 = 1.0 mm dia, centers never grips (< 1.5).
    throat = params.COLLAR[3]
    dia = throat - params.BOTTLE30[0]
    assert dia == pytest.approx(1.0)
    assert dia < 1.5


def test_pocket_pitch_on_tray():
    # Spec fixed-block tray row: "4 pockets D40 x 6 at 43 mm pitch,
    # centers at +/-21.5 / +/-64.5 from tray center" (center = TRAY_LEN/2 = 115)
    center = params.TRAY_LEN / 2
    assert params.CELL_X == (
        center - 64.5,
        center - 21.5,
        center + 21.5,
        center + 64.5,
    )
    steps = [b - a for a, b in zip(params.CELL_X, params.CELL_X[1:])]
    assert all(s == params.PITCH for s in steps)


# ------------------------------------------------------- transcription audit

# spec table row (verbatim fragment) -> constant value
SPEC_TRANSCRIPTION = {
    "30 ml dropper bottle D33 x 114": params.BOTTLE30,
    "60 ml dropper bottle D38.9 x 131": params.BOTTLE60,
    "carousel disc D142 x 10": (params.DISC_D, params.DISC_T),
    "8 pockets at r = 48.5": (params.N_POCKETS, params.POCKET_RING_R),
    "pockets D40 x 6 mm deep": (params.POCKET_R, params.POCKET_DEPTH),
    "center post D16 tube": params.POST_D,
    "post base z = 5": params.POST_BASE_Z,
    "top at z = 331": params.POST_TOP_Z,
    "tier planes T1 z=11, T2 z=149, T3 z=295": params.TIER_Z,
    "hub D37 OD x D17 bore": (params.HUB_OD, params.HUB_BORE),
    "hub heights T1 125 T2 133 T3 stub 15": params.HUB_H,
    "pitch circle D27": params.RACE_PCD,
    "rollers D6 x 5": (params.ROLLER_D, params.ROLLER_H),
    "channel walls 3 mm tall": params.CH_WALL_H,
    "tray 230 W x 46 D x 10 base": (params.TRAY_LEN, params.TRAY_D, params.TRAY_BASE_T),
    "pocket body 174 mm": params.TRAY_BODY,
    "43 mm pitch": params.PITCH,
    "28 x 28 x 10 landing flanges": params.FLANGE_W,
    "post centers at x = +/-101 (from tray center 115)": params.POST_X,
    "22 x 22 x 3 locating tongue": (params.TONGUE, params.TONGUE_H),
    "collar skirt D40.5 x 6, flange D41.5 x 2.5, throat D34": params.COLLAR,
}


def test_transcription_spot_check():
    expected = {
        "30 ml dropper bottle D33 x 114": (33, 114),
        "60 ml dropper bottle D38.9 x 131": (38.9, 131),
        "carousel disc D142 x 10": (142, 10),
        "8 pockets at r = 48.5": (8, 48.5),
        "pockets D40 x 6 mm deep": (20, 6),
        "center post D16 tube": 16,
        "post base z = 5": 5,
        "top at z = 331": 331,
        "tier planes T1 z=11, T2 z=149, T3 z=295": (11, 149, 295),
        "hub D37 OD x D17 bore": (37, 17),
        "hub heights T1 125 T2 133 T3 stub 15": (125, 133, 15),
        "pitch circle D27": 27,
        "rollers D6 x 5": (6, 5),
        "channel walls 3 mm tall": 3,
        "tray 230 W x 46 D x 10 base": (230, 46, 10),
        "pocket body 174 mm": 174,
        "43 mm pitch": 43,
        "28 x 28 x 10 landing flanges": 28,
        "post centers at x = +/-101 (from tray center 115)": (14, 216),
        "22 x 22 x 3 locating tongue": (22, 3),
        "collar skirt D40.5 x 6, flange D41.5 x 2.5, throat D34": (40.5, 2.5, 41.5, 34, 6),
    }
    assert SPEC_TRANSCRIPTION == expected


# --------------------------------------------------------------- gen_scad

def test_write_params_scad_emits_expected_lines(tmp_path):
    out = tmp_path / "params.scad"
    write_params_scad(out)
    text = out.read_text()
    for line in (
        "p_disc_d = 142;",
        "p_disc_t = 10;",
        "p_pocket_ring_r = 48.5;",
        "p_bottle60_0 = 38.9;",
        "p_bottle60_1 = 131;",
        "p_tier_z_0 = 11;",
        "p_tier_z_1 = 149;",
        "p_tier_z_2 = 295;",
        "p_collar_0 = 40.5;",
        "p_post_sq = 28;",
        "p_tongue_clr = 0.4;",
    ):
        assert line + "\n" in text, f"missing line: {line}"


def test_generated_params_scad_in_sync(tmp_path):
    """The committed scad/params.scad matches params.py."""
    from pathlib import Path

    assert params.__file__ is not None, "params must be a real file-backed module"
    committed = Path(params.__file__).parent / "scad" / "params.scad"
    assert committed.exists(), "run organizer/gen_scad.py to generate scad/params.scad"
    fresh = tmp_path / "params.scad"
    write_params_scad(fresh)
    assert fresh.read_text() == committed.read_text()
