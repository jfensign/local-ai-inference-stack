# The Ordinary Cabinet Organizer — Design (Carousel + Fixed Block)

Date: 2026-12-06 · Revised: 2026-12-07
Status: rewritten after carousel pivot — awaiting user approval
History: v1 was a full-width collar-grid tray system (renders: `assets/ordinary_A_front.png`, `assets/ordinary_A_34.png`). User approved v1, then changed direction: *"i want a stackable carousel"*. v2 (this document) is the hybrid the user picked: one spinning carousel + a fixed side block. The v1 renders show retired architecture and are kept for reference only.

## Intent

The cabinet collects The Ordinary bottles loose on one shelf: they topple when the door swings, labels in the back are invisible, and daily-use bottles get buried. The user wants the buried-bottle problem solved the carousel way — **spin the tier until the label you want faces you** — while keeping enough capacity for the whole collection.

**Why modular:** tiers lift off the shared center post to reconfigure (2 tiers in a shorter cabinet); the fixed block grows or shrinks by adding tray tiers; collars make any slot fit either bottle size.

## Layout (one 450 × 150 mm shelf, ≥ 500 mm tall)

```
←────────────────────────── 450 mm ──────────────────────────→
┌──────────────────┐ 11mm ┌──────────────────────────────────┐
│   CAROUSEL       │      │  FIXED SIDE BLOCK                │
│   Ø142 disc ×3   │      │  4-cell trays ×3 tiers (12 slots)│
│   7 pockets/tier │      │  Ø40 pockets @ 43 mm pitch       │
│   (21 slots, any │      │  takes the 60 ml bottles         │
│    size incl.    │      │  held by end-post stacks         │
│    60 ml)        │      │  (2 × 149 + 2 × 136 mm posts)    │
└──────────────────┘      └──────────────────────────────────┘
 center x = −140          block x −58…+172 (53 mm to wall)
```

Two **independent units**, each optionally fixed to the shelf with two Command
strips (no drilling). A 440 mm shared base plate was rejected: it doesn't fit a
250 mm-class bed and buys nothing for a static cabinet.

**Capacity: 21 spinning + 12 fixed = 33 slots** for ~30 bottles (mostly 30 ml).

> **Errata 2026-12-07 (plan Task 1 review):** pockets/tier 8→7 — eight Ø40 pockets at r 48.5 overlap (chord 2·48.5·sin(π/8) = 37.1 mm); seven give chord 42.09 mm, 2.1 mm webs, same 2.5 mm rim wall. Roller BOM 24→30: 24 cannot fit a PCD Ø27 race (adjacent chord 3.5 mm < Ø6); 10 per race × 3 races. Hub heights re-derived for the roller stack: hub top + ROLLER_H(5) must equal the next tier's z — 136−13 = **123** (T1) and 270−139 = **131** (T2), not 125/133; BOM row and post length (331 mm, cap flange top z=333) follow.

## Goals

- Every bottle upright, captive in a pocket; door swing cannot topple anything.
- Daily bottles reachable by a one-finger spin instead of reaching behind rows.
- One-hand removal; the collar stays in the pocket when the bottle comes out.
- 3 tiers here, 2 in a shorter cabinet (lift tier 3 + its race rollers off).
- Every part prints on a 250–350 mm FDM bed, **no supports**, ≤ 170 mm tall prints, no glue or fasteners (snap-fit + gravity only).

## Non-goals

- Jars, pumps, toners taller than 135 mm (they sit beside the system).
- Travel kits, fridge storage, dosing aids.
- Lifting the organizer out of the cabinet loaded — **user confirmed static use only**.

## Anti-goals

- Collars that deform the dropper bulb (throat centers, never grips).
- Per-bottle sanding/tuning. One collar design fits every pocket in the system.
- Bearing designs needing bought parts.

## Constraints (verified numbers)

| Item | Dimension |
|---|---|
| 30 ml dropper bottle | Ø33 mm × 114 mm tall (incl. dropper cap) |
| 60 ml dropper bottle | Ø38.9 mm × 131 mm tall |
| Cabinet interior | ≥ 445 × 150 mm clear, ≥ 500 mm tall (user-confirmed) |
| Carousel disc | Ø142 × 10 mm; 7 pockets at r = 48.5 mm, Ø40 × 6 mm deep. Chord pitch 42.09 mm → 2.1 mm webs, 2.5 mm rim wall |
| Center post | Ø16 mm tube, in two 163 mm segments joined by a Ø10 mm internal pin socket; stands in a Ø16 × 3 recess in the base plate (post base z = 5); top at z = 331 |
| Base plate | Ø150 × 8 mm with bearing race, post recess; sits under the disc (disc overhangs 4 mm/side) |
| Hub (per tier) | Ø37 OD × Ø17 bore on the Ø16 post → ±0.5 mm radial play; heights: T1 125 mm, T2 133 mm, T3 stub 15 mm |
| Bearing | printed ring race + loose flat rollers: Ø6 × 5 mm cylinders lying flat on a recessed channel floor, **pitch circle Ø27**, 8 per ring, 3 rings (base plate, T1 hub top, T2 hub top). Channel walls 3 mm tall; rollers protrude 3 mm above the walls, so the tier above sweeps 3 mm clear of the walls — no underside features needed anywhere (bed-face constraint) |
| Tier planes (disc underside) | T1 z = 11, T2 z = 149, T3 z = 295 (pitch 138 / 146). Tallest case: 60 ml on T1 tops at z = 146 → 3 mm under T2 disc. T3 60 ml tops at z = 430 → 70 mm headroom |
| Snap cap | grips the post, not the hub (nothing presses a rotating face): top flange Ø40 × 3 rests on the T3 stub hub top (z = 320), skirt Ø24 OD / Ø15 bore with 4 slit-flex fingers biting the Ø16 post over z = 320…330 (post top 331) |
| Fixed-block tray | 230 W × 46 D × 10 base: pocket body 174 mm (4 pockets Ø40 × 6 at 43 mm pitch, centers at ±21.5 / ±64.5 from tray center, end cheeks 2.25 mm past the Ø41.5 collar flanges) + 28 × 28 × 10 landing flanges flush with both tray ends, post centers at x = ±101; front wall 15 tall, rear wall 46 tall. Block placement: tray center x = +57 (left edge −58 = disc edge −69 + 11 mm gap). (188 mm total was wrong: the Ø40 envelope is 169 mm + 2 × 28 flanges + cheeks ≈ 230 mm.) |
| Fixed-block posts | 28 × 28 hollow tube at each end outside the trays: T2 post 147 mm tube + 22 × 22 × 3 locating tongue on top → post top (tongue top) z = 149–152; T3 post 136 mm, stands on the T2 flange top face (z = 159) with its own tongue → tongue top z = 295–298. Tray flange underside has a 22.4 × 22.4 × 3.2 recess over each post (recess floor = tray underside; post shoulders the load). The original Ø8 × 6 horizontal pin is impossible — flange and post footprints are identical, so there is no lateral face to pin into; the tongue is top-facing and printable without supports |
| Collar (ONE design, every pocket) | press-fit centering ring: skirt Ø40.5 × 6 into the Ø40 pocket (light interference), flange Ø41.5 × 2.5 lying on the disc/tray top (≥ 0.5 clearance to neighbouring flange at the 42 mm carousel chord), Ø34 throat. Centers only — never grips |
| Carousel position | center x = −140 → disc spans −211…−69: 14 mm to the left wall, 11 mm to the block; base plate −215…−65 |

## Corrections made while detailing (vs. what was said in chat)

1. **Bearing pitch circle Ø27, not Ø43.2.** At the chat number the rollers sat outside the Ø37 hub they were supposed to carry — nothing above them. Ø27 puts the rollers under the hub's load annulus. Same flat-roller ring-race concept as approved.
2. **Carousel pockets are standard Ø40, not slim Ø37.** At 7 pockets the chord is 42.1 mm, which fits the standard Ø40 pocket and standard Ø41.5-flange collar with a 2 mm web on a Ø142 disc (cabinet is 150 deep; ±0.5 wobble still clears). Consequence: **60 ml bottles DO fit the carousel** — the chat's "30 ml-only, 24 slim collars" constraint is gone. One collar design for the whole system; flange standardized at Ø41.5 (was Ø43 in the tray design, which touched at 43 pitch).

## Mechanics as decided

- **Stacking:** one fixed post; each tier's hub rides the post and the roller race below it. Reconfigure by unclipping the snap cap and lifting tiers off — no tools.
- **Spinning the tower:** tiers are independent on their races, but rubbing and the user's reach will move neighbors — the whole tower co-rotating under load is inherent to the shared-post design that was chosen. With rollers it is a light push; the cabinet is static so nothing else pushes back.
- **Bearing honesty:** 1.5–3.5 kg per race, PETG rollers, ~1° wobble expected, lubrication optional (dry PTFE lube). A printed race was the user's explicit choice over a ¥20 steel lazy-susan bearing; if it wears or grinds, the race parts reprint and the geometry is unchanged if a steel bearing is swapped in later (same Ø27 pitch circle territory).
- **Load path, fixed block:** trays land on end-post tops (tongue locates and prevents walk; post shoulders vertical load through the flange). The T3 post stands on the T2 flange top face, not on the T2 post — the T2 flange occupies the post footprint at z 149–159. Posts stand on the shelf; static use means no racking loads.
- **Print orientation, everything:** discs flat with hub standing up; base plate flat; post segments and risers standing; trays flat; collars flat; cap standing (skirt up). All recesses (pockets, races, pin holes) are top-facing features or bed-face flats — **no supports on any part**.

## Print BOM (3-tier carousel + 3-tier block)

| Part | Qty | Bed | Est. time |
|---|---|---|---|
| Carousel disc + hub (3 distinct: hub 123/131/stub 15) | 3 | flat Ø142 | ~2.5 h ea |
| Base plate Ø150 × 8 (race) | 1 | flat | ~0.8 h |
| Post segment Ø16 × 163 (socket ends) | 2 | standing | ~0.7 h ea |
| Snap cap | 1 | standing | ~0.3 h |
| Rollers Ø6 × 5 | 30 (10/race × 3) + spares | a batch, standing | ~0.4 h total |
| Trays (230 × 46, 4 cells) | 3 | flat | ~1 h ea |
| Block posts 149 / 136 | 2 + 2 | standing | ~1 h ea |
| Collars | 33 + spares | flat batch | ~15 min ea |

Total ≈ 18–20 h, PETG (or PLA) — 3 walls, 10 % infill, 0.2 mm layers.

## Tolerance coupon (print first, before the fleet)

One 2-pocket disc segment + one collar + one race strip (channel, 2 rollers):
fit-test a real 30 ml and a real 60 ml, spin by hand. Adjust ±0.1 on: collar
skirt Ø40.5 (interference), throat Ø34, roller Ø6 (fit in channel).

## Risks

| Risk | Mitigation |
|---|---|
| Printed race grinds/wobbles worse than ~2° | reprint rollers (Ø6.2), dry lube; fallback = drop-in steel Ø27-pitch bearing, races unchanged in CAD |
| 60 ml on T1 clears T2 by only 3 mm | tolerance coupon verifies pocket depth; if tight, shallow T1 pockets to 5 mm |
| Snap cap flex fingers fatigue | Ø15 bore on Ø16 post = 0.5 mm radial deflection, inside PETG strain limit; cap is a cheap reprint |
| Tower co-rotation surprises the user | accepted at design review (shared-post choice); light push, static cabinet |

## Left to the builder

- Wall count/infill/filament (suggestions embedded above)
- Optional Command strips under base plate and block posts
- Optional extras (door-rack strip, spare-collar tray) — out of scope
