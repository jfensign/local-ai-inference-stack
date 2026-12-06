"""Parametric single source of truth for the Ordinary carousel organizer.

Every number here is transcribed 1:1 from the approved spec:
  docs/superpowers/specs/2026-12-06-ordinary-cabinet-organizer-design.md
Invariants per the plan:
  docs/superpowers/plans/2026-12-07-carousel-organizer.md (Task 1)

Units: mm. Spec errata applied 2026-12-07 (see spec "Errata" note): 7 pockets
per carousel tier (8 overlapped), 10 race rollers per race. Plan invariants
that contradicted the spec's geometry were arbitrated, not silently resolved.
"""

import itertools
from math import pi, sin

# --- bottles (spec "Constraints" rows 1-2) ---------------------------------
BOTTLE30 = (33, 114)  # 30 ml dropper: Ø33 × 114 mm tall
BOTTLE60 = (38.9, 131)  # 60 ml dropper: Ø38.9 × 131 mm tall

# --- carousel disc (spec: Ø142 × 10; 7 pockets Ø40 × 6 deep at r = 48.5) ---
DISC_D = 142
DISC_T = 10
POCKET_R = 20  # Ø40 pocket
POCKET_DEPTH = 6
POCKET_RING_R = 48.5
N_POCKETS = 7  # errata: 8 overlapped (chord 37.1 mm)

# --- hub per tier (spec: Ø37 OD × Ø17 bore on Ø16 post, ±0.5 radial play) --
HUB_OD = 37
HUB_BORE = 17
HUB_H = (125, 133, 15)  # T1 125, T2 133, T3 stub 15 (Task 4 re-derives)

# --- center post (spec: Ø16 tube, two 163 mm segments, base z=5, top z=331) -
POST_D = 16
POST_BASE_Z = 5  # stands in Ø16 × 3 recess in the base plate
POST_TOP_Z = 331

# --- bearing race (spec: PCD Ø27, rollers Ø6 × 5, channel walls 3 tall) -----
RACE_PCD = 27
ROLLER_D = 6
ROLLER_H = 5
N_ROLLERS = 10  # per race; errata: 24 cannot fit PCD 27
RACE_FLOOR_Z = 6  # errata: floor + ROLLER_H == TIER_Z[0]; channel r 10.2-16.6
RACE_R_IN = 10.2
RACE_R_OUT = 16.6
PLATE_D = 150
PLATE_T = 8
POST_RECESS_D = 16
POST_RECESS_DEPTH = 3
CH_WALL_H = 3

# --- tier planes, disc underside (spec: T1 z=11, T2 z=149, T3 z=295) --------
TIER_Z = (11, 149, 295)

# --- fixed-block tray (spec: 230 W × 46 D × 10 base; pocket body 174 mm;
#     4 pockets Ø40 × 6 at 43 mm pitch, centers ±21.5 / ±64.5 about the
#     tray center (x=115 from the x=0 end); flanges 28 × 28 × 10 flush with
#     both ends; post centers x = ±101 about tray center) --------------------
TRAY_LEN = 230
TRAY_BODY = 174
TRAY_D = 46
TRAY_BASE_T = 10
PITCH = 43
# NOTE: the plan literal CELL_X=(50.5, 93.5, 136.5, 178.5) contradicts the
# spec: ±64.5 about center 115 gives 179.5, and 178.5 breaks the 43 mm pitch.
# Spec wins; see test_tray_fit_flange_overlap / contradictions report.
CELL_X = (50.5, 93.5, 136.5, 179.5)  # from tray x=0 end
POST_X = (14, 216)  # = 115 ± 101
FLANGE_W = 28
FLANGE_T = 10
POST_SQ = 28  # block post: 28 × 28 hollow tube

# --- locating tongue (spec: 22 × 22 × 3 on post top; flange recess
#     22.4 × 22.4 × 3.2 → 0.4 mm/side clearance) -----------------------------
TONGUE = 22
TONGUE_H = 3
TONGUE_CLR = 0.4

# --- collar, ONE design every pocket ----------------------------------------
# (skirt Ø40.5, flange Ø41.5, throat Ø34, skirt height 6, flange thickness 2.5)
# Spec: skirt Ø40.5 × 6 press into Ø40 pocket; flange Ø41.5 × 2.5; throat Ø34.
COLLAR = (40.5, 2.5, 41.5, 34, 6)
(
    COLLAR_SKIRT_D,
    COLLAR_FLANG_T,
    COLLAR_FLANG_D,
    COLLAR_THROAT_D,
    COLLAR_SKIRT_H,
) = COLLAR

# --- derived invariants (plan Task 1; AssertionError on import if wrong) -----

# post: base + two 163 mm segments reach the stated top
assert POST_BASE_Z + 2 * 163 == POST_TOP_Z, "post segment stack != POST_TOP_Z"

# T3 block post: stands on T2 flange top (TIER_Z[1] + TRAY_BASE_T = 159)
assert TIER_Z[2] - (TIER_Z[1] + TRAY_BASE_T) == 136, "T3 block post != 136"

# tallest case: 60 ml on T1 tops at z=146 -> 3 mm under the T2 disc
assert TIER_Z[1] - (TIER_Z[0] + DISC_T - POCKET_DEPTH + BOTTLE60[1]) == 3, (
    "60 ml on T1 clearance to T2 != 3 mm"
)

# tray ends flush: body + two flanges spans the tray length exactly.
# (Errata: the plan's `- 0.5` cheek-overlap form was wrong; spec numbers
# 174 + 2×28 = 230 sum exactly, flanges flush with both tray ends.)
assert TRAY_BODY + 2 * FLANGE_W == TRAY_LEN, "tray body + flanges != TRAY_LEN"

# pocket pitch: CELL_X spacing equals the 43 mm spec pitch
assert all(round(b - a, 9) == PITCH for a, b in itertools.pairwise(CELL_X)), (
    "CELL_X spacing != PITCH"
)

# carousel pocket ring (errata 2026-12-07): 7 pockets at r = 48.5 give chord
# 42.09 mm -> 2.09 mm webs and keep the 2.5 mm rim wall. Eight Ø40 pockets
# would overlap by 2.9 mm; POCKET_RING_R is fixed by the rim/hub clearance.
assert abs(2 * POCKET_RING_R * sin(pi / N_POCKETS) - 42.09) <= 0.05, (
    "pocket chord != 42.09 mm"
)
assert 2 * POCKET_RING_R * sin(pi / N_POCKETS) - 2 * POCKET_R >= 2.0, "web < 2 mm"
assert POCKET_RING_R + POCKET_R <= DISC_D / 2 - 2.0, "pocket breaches rim wall"
assert POCKET_RING_R - POCKET_R >= HUB_OD / 2 + 2.0, "pocket breaches hub wall"

# race rollers: 10 × Ø6 on PCD Ø27 clear each other (adjacent chord 8.34 mm)
assert 2 * (RACE_PCD / 2) * sin(pi / N_ROLLERS) > ROLLER_D + 1.0, "race rollers touch"
