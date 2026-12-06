# Ordinary Carousel Organizer — Implementation Plan

**Goal:** Parametric OpenSCAD models + STLs for the approved carousel + fixed-block organizer (36 slots: Ø142 spinning tower + 3-tier fixed block).

**Architecture:** `params.py` is the single source of truth (every spec number + derived clearance invariants as Python assertions). Each part is one `.scad` that `include`s generated `scad/params.scad`. `build.py` renders all STLs; `tests/` verify geometry two ways: pure-param invariants (fast) and STL mesh checks via trimesh (bbox, pocket raycasts).

**Tech Stack:** OpenSCAD 21.01 (`/usr/bin/openscad`, headless), Python 3.12, pytest 9, trimesh 5.2.2 (installed `--user --break-system-packages`).

**Spec:** `docs/superpowers/specs/2026-12-06-ordinary-cabinet-organizer-design.md` — approved 2026-12-07. The spec's Constraints table is the sole dimension source; `params.py` transcribes it 1:1. Do not restate or "improve" numbers here.

**For agentic workers:** every task = write failing test → implement → verify → commit. Print-orientation rule from spec: all recesses top-facing or bed-face flats, zero supports — geometry tests encode this (no feature below z=0, no overhang-only undersides).

## Global Constraints

- Units mm; bed ≤ 230 × 230 × 250 mm for every part; print height ≤ 170 mm.
- Tolerances exactly as spec: collar skirt Ø40.5 press / throat Ø34 / flange Ø41.5; hub Ø37/Ø17; race PCD Ø27, rollers Ø6×5, channel walls 3; tier planes 11/149/295; post Ø16 top z=331 base z=5.
- Commit ONLY files under `organizer/` + this plan + the spec. Never stage unrelated modified files in this repo.
- Test command: `python3 -m pytest organizer/tests -q`. Full STL build: `python3 organizer/build.py` (~20 s total).

## Review Focus

1. Every number in `params.py` must match the spec table exactly (transcription audit).
2. Clearance invariants (T1-60ml→T2 = 3 mm; tongue/recess 0.4; hub play ±0.5) must be asserted, not assumed.
3. No part may have a cavity feature whose opening faces sideways or downward (supports rule).

---

## Task 1 — params.py + params.scad + invariant tests

**Files:** `organizer/params.py`, `organizer/gen_scad.py`, `organizer/tests/test_params.py`; generates `organizer/scad/params.scad`.

**Interfaces:**
- `params.py` → module-level constants (names in `UPPER_SNAKE`, e.g. `DISC_D=142, DISC_T=10, POCKET_R=20, POCKET_DEPTH=6, POCKET_RING_R=48.5, N_POCKETS=7, HUB_OD=37, HUB_BORE=17, POST_D=16, POST_TOP_Z=331, POST_BASE_Z=5, RACE_PCD=27, ROLLER_D=6, ROLLER_H=5, CH_WALL_H=3, TIER_Z=(11,149,295), HUB_H=(125,133,15), TRAY_LEN=230, TRAY_BODY=174, TRAY_D=46, TRAY_BASE_T=10, PITCH=43, CELL_X=(50.5,93.5,136.5,179.5)` measured from tray x=0 end (= spec's ±21.5/±64.5 about center 115; 178.5 was a plan typo — breaks 43 pitch), `POST_X=(14,216), FLANGE_W=28, FLANGE_T=10, POST_SQ=28, TONGUE=22, TONGUE_H=3, TONGUE_CLR=0.4, BOTTLE30=(33,114), BOTTLE60=(38.9,131), COLLAR=(40.5,2.5,41.5,34,6)` = (skirt_d, skirt_h=6? see spec: skirt Ø40.5×6, flange Ø41.5×2.5, throat Ø34)).
- Derived + asserted invariants (raise `AssertionError` on import if wrong): post sum `POST_BASE_Z + 2*163 == POST_TOP_Z`; tier stack `TIER_Z[2] - (TIER_Z[1]+TRAY_BASE_T) == 136` (T3 block post); tray fit `TRAY_BODY + 2*FLANGE_W == TRAY_LEN` (flush ends; the old −0.5 cheek-overlap form was an errata); 60ml-on-T1 clearance `TIER_Z[1] - (TIER_Z[0]+DISC_T-POCKET_DEPTH+BOTTLE60[1]) == 3`; carousel chord `2*POCKET_RING_R*sin(pi/7) == 42.09 (±0.05)`; web = chord−2*POCKET_R ≥ 2.0.
- `gen_scad.py` → `write_params_scad(path)` emits `p_name = value;` lines for every float/int constant (tuple constants expanded as `p_tier_z_0` etc.).

**Steps:** write `test_params.py` (invariants above + a transcription spot-check dict spec-string→value) → run, see fail → implement `params.py` + `gen_scad.py` → run gen, commit.

**Commit:** `feat(organizer): parametric single source of truth with spec invariants`

---

## Task 2 — Collar (one design, every pocket)

**Files:** `organizer/collar.scad`, `organizer/tests/test_collar.py` (+ `organizer/build.py` skeleton: `build_part(name)->stl path` invoking openscad with `--DSCADpaths`).

**Interfaces:**
- `collar.scad`: skirt Ø40.5 h6 (press into Ø40 pocket), flange Ø41.5 t2.5 on top of skirt, through-bore Ø34. Overall h8.5, footprint Ø41.5.
- `test_collar.py` (trimesh): bbox 41.5×41.5×8.5 (±0.05); raycast down at (0, r=19.0) [annulus between throat 17 and flange edge 20.75] hits solid at z≈8.5 → 60 ml (Ø38.9, r19.45) is supported by the flange annulus; raycast at r=10 passes through to z=0 (Ø34 throat open); skirt cylinder r20.25 present at z=2.
- Param test: 30 ml (r16.5) inside throat clearance 34−33 = 1.0 mm dia (centers, never grips — assert < 1.5).

**Steps:** fail-test → implement scad → `build.py collar` → mesh tests green → commit.

**Commit:** `feat(organizer): universal collar (press-fit skirt + support flange)`

---

## Task 3 — Base plate + race + rollers

**Files:** `organizer/base_plate.scad`, `organizer/roller.scad`, `organizer/tests/test_base.py`.

**Interfaces:**
- `base_plate.scad`: Ø150×8 disc; center Ø16×3 post recess (top-facing); race channel: annular, floor at z=2 (i.e. 6 deep from top face), walls 3 mm tall (inner+outer ring walls rise to z=5? NO — support rule: channel is a top-facing pocket; walls are the pocket's own inner/outer material, pocket floor z=2, pocket rim z=8; rollers Ø6×5 lie on floor → roller tops z=7, above nothing — tier hub rides on roller tops at z=7… spec: T1 disc underside z=11, roller top z=2+5=7 → 4 mm gap?! Use spec's own numbers: rollers must carry T1 at z=11 → floor z=6, roller top z=11. Assert: `RACE_FLOOR_Z + ROLLER_H == TIER_Z[0]`.) Race at PCD Ø27: pocket ID = 27−3−? → channel = annulus Ø21.4…Ø32.6 (rollers Ø6 on PCD 27: inner edge 27/2−3−0.3=10.2, outer 32/2… define channel as annulus r 10.2…23.8? overkill — simpler: circular channel r_out=16.6, r_in=10.2? spec says walls 3 mm tall, rollers protrude 3 above walls: walls top z=8=plate top ⇒ walls are the rim itself.) Implementation: channel floor z=6, annulus r∈[10.2, 16.6], cut from z=6 up through top face; plate top face acts as the "wall" clearance; rollers modeled standing on floor. Test asserts floor+roller=TIER_Z[0], post recess Ø16×3, bbox Ø150×8, 10 roller stl instances fit on PCD 27 without touching (adjacent chord 2·13.5·sin(π/10) = 8.34 > Ø6).
- `roller.scad`: Ø6×5 cylinder, flat top/bottom.

**Steps:** fail-tests (esp. `RACE_FLOOR_Z + ROLLER_H == TIER_Z[0]` — this catches a real stacking bug) → implement → green → commit.

**Commit:** `feat(organizer): base plate with printed roller race + loose rollers`

---

## Task 4 — Carousel disc (parameterized tier)

**Files:** `organizer/disc.scad`, `organizer/tests/test_disc.py`.

**Interfaces:**
- `disc.scad` openscad vars: `TIER` (0/1/2) selects hub height `HUB_H[TIER]` and race ring presence. Geometry: Ø142×10 disc; 8 pockets Ø40×6 top-facing at r=48.5; hub Ø37 OD, Ø17 bore, standing under? NO — hub stands UP from disc underside: hub is a tube from disc bottom face downward? Load path: rollers push hub bottom, hub carries disc. Hub below disc: T1 hub length 125 reaches from disc underside z=11 down to roller tops z=… base race at z=11 ✓ (T1 hub bottom z=11−? hub bottom floats above base race rollers: hub bottom face z=11, rollers under it). Wait HUB_H=125/133/stub15 = vertical CLEARANCE the hub provides between this disc's top and tier above: define hub as upward tube on disc top face? Spec: hub Ø37×Ø17 "rides the post", heights 125/133/15. Correct reading: hub is UPWARD tube around post; its TOP face carries the race for the tier above. T1: disc top z=21, hub top 21+? T2 underside 149 minus roller 5 → hub top 144 → H=123? Spec says 125 → hub top 146, rollers on it z146–151, T2 disc underside must be 151 not 149 — CONFLICT with tier planes. Task 4 step 1 resolves this on paper first: recompute `HUB_H` from invariants `hub_top(T1)+ROLLER_H == TIER_Z[1]` and `hub_top(T2)+ROLLER_H == TIER_Z[2]` and stub: `TIER_Z[2]+DISC_T+15 == 320` (cap flange plane; spec ✓ 295+10+15=320). If recomputed HUB_H ≠ spec (125,133): spec numbers win ONLY where spec states planes (11/149/295 fixed); hub heights become derived (123, 131) and the spec table gets an errata line. Assert in test.
- Race ring on hub top (T1, T2): annular channel floor on hub top face, PCD Ø27 scaled to hub r18.5 — PCD 27 → r13.5±3 fits hub r18.5 ✓; channel cut top-facing ✓.
- `test_disc.py`: bbox Ø142×(10+hub_h); 7 raycasts down at r48.5 every 360/7° pass through pocket to depth 6 (hit z=4 surface? pocket floor = disc_top−6); between-pocket raycast at chord mid hits solid; hub bore ray center passes full height; hub_top+ROLLER_H == next tier z (T1,T2); stub top == 320; collar sits in pocket: raycast at r=20.9 (flange edge) at disc_top+0 passes over neighbor flange: assert min flange gap ≥0.5 via chord math.

**Steps:** paper-resolve hub heights + spec errata edit → fail-tests → implement → green → commit.

**Commit:** `feat(organizer): three-tier carousel disc with per-tier race hub`

---

## Task 5 — Center post segments + snap cap

**Files:** `organizer/post_segment.scad`, `organizer/snap_cap.scad`, `organizer/tests/test_post_cap.py`.

**Interfaces:**
- `post_segment.scad`: Ø16×163 tube; bottom Ø10×12 pin socket, top Ø10×14 pin (printed pin = separate 5-line `post_pin.scad` Ø9.8×24) — segments stand on bed, prints in one piece each.
- `snap_cap.scad`: flange Ø40×3 (rests on T3 stub top z=320), skirt Ø24 OD/Ø15 bore with 4 slit-flex fingers gripping Ø16 post over 10 mm (z320–330); slits cut top-facing during print standing skirt-up.
- Tests: post pair + base: `POST_BASE_Z + 2*163 == POST_TOP_Z` with pin overlap ≥12; cap: bore 15 < post 16 (0.5 radial interference), flange Ø40 > hub stub Ø37 (rests on hub not through-bore), total tower height check `POST_TOP_Z + cap overhang ≤ 341` and `< 500 − 131` headroom invariant.

**Commit:** `feat(organizer): two-piece center post and flex-finger snap cap`

---

## Task 6 — Fixed-block trays + posts

**Files:** `organizer/block_tray.scad`, `organizer/block_post.scad`, `organizer/tests/test_block.py`.

**Interfaces:**
- `block_tray.scad`: per spec row (230×46×10 base, 4 pockets Ø40×6 at CELL_X, front wall 15, rear wall 46, flanges 28×28×10 flush ends at POST_X, flange underside recess 22.4×22.4×3.2 top-facing from underside = printed as upward pedestal? NO support rule: recess facing down = overhang. FIX: flange is built from base top z=0 to z=10 with recess cut only where post tongue lands... implement recess as CUT from flange BOTTOM = downward-facing cavity → violates zero-support rule. Resolution (task 6 step 1, paper): flip to tongue-on-flange (male pin Ø…upward from flange top z=10 into matching recess in post TOP — post top is bed-face-last? post prints standing, its top features are top-facing ✓. So: flange top face has 22×22×3 TONGUE (spec's tongue moves from post to flange top); post is plain tube whose TOP face has 22.4×22.4×3.2 recess. Tray sits flange-on-post; tongue enters post bore region... post is hollow 28×28 tube wall ~2: recess floor must close the 24 bore → recess floor = a printed lid inside tube top, printable (top-facing, 2 mm web). Update spec row with this flip + rationale.
- `block_post.scad`: `H` param 147/136 (tube) + closed top with recess; T3 post bottom flat (stands on T2 flange top).
- Tests: TRAY envelope fits bed; pocket raycasts ×4; flange tongue bbox 22×22 above z=10; post heights: `147 + 2(tongue? none) + tray…` assert stack `TIER planes` with tray base thickness: post top z=149 = TIER_Z[1], T3: `159+136==295==TIER_Z[2]`; bottle clearance block: tray-top+131 ≤ next underside −0? (T1 top 10 +131=141 ≤149 ✓ 8mm).

**Commit:** `feat(organizer): fixed-block trays and stacking end posts`

---

## Task 7 — Tolerance coupon + build orchestration + docs

**Files:** `organizer/coupon.scad`, `organizer/build.py` (full manifest), `organizer/README.md`, `organizer/tests/test_build_all.py`.

- `coupon.scad`: 2-pocket disc arc segment + 1 collar + race strip (channel + 2 rollers) per spec coupon section, single 90×90 bed plate.
- `build.py`: manifest dict part→(scad, openscad vars, out stl); renders all 11 STLs to `organizer/stl/`; prints BOM table w/ bed-size check per part (asserts ≤230×230×250 from spec constants, not mesh).
- `test_build_all.py`: runs build once (session-scoped fixture), trimesh-loads every STL: watertight, bbox within bed, z≥0 all verts (print orientation sanity).
- `README.md`: print order (coupon FIRST, fit-test, then fleet), orientation per spec, BOM w/ times, assembly sequence (post → T1 → rollers → T2 → rollers → T3 → cap; block: posts → tray T1 on shelf? no—trays land on posts: build block from shelf up: T2 posts → tray2 → T3 posts → tray3, tray1 base on shelf), Command-strip note.

**Commit:** `feat(organizer): tolerance coupon, STL build manifest, build guide`

---

## Self-review checklist (executor runs before declaring done)

- [ ] `python3 -m pytest organizer/tests -q` green; every spec number appears in `params.py` (grep audit table in PR body).
- [ ] Spec errata applied: hub heights derived (Task 4), tongue flip post↔flange (Task 6), race wall wording (Task 3).
- [ ] Only `organizer/`, plan, spec committed (`git show --stat` per commit).
- [ ] All 11 STLs watertight + bed-fit per `test_build_all.py`.
