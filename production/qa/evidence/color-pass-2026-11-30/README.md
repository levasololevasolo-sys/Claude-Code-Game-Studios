# Color pass: saturated night, readable enemies, hero light by charge, slower idle (2026-11-30)

Request (owner): the grade is dull next to the master image, enemies sink into the
background, the hero glows like a firefly at 0% Flare, the idle plays too fast.
Studio opinions (art director, technical artist, animator, game designer) were
collected first; this is the trial of their recommended package. The light pillar
of wave 1 (PR #2: darkness, light radius 210/375/540/600, dark outline rule) is unchanged.

## What changed

| Area | Before | After | Where |
|---|---|---|---|
| Night colour past the light | grey multiply ≈ (0.25, 0.25, 0.30) | `night_hue` per location, luma ≈ 1.0 (moonlit blue in Топь/Бор/Морена, red on the bridge, violet at Кощей) | `darkness.gdshader`, `visuals.json night_hue` |
| Топь dark tint | `#1c1d3e` | `#16124e` | `visuals.json ruins.dark_tint` |
| Post saturation | 0.9–0.95 | 1.1–1.12 (Морена 1.0, base 1.08) | `visuals.json *.post.sat` |
| Split tone | 0.18 (hardcoded) | 0.10 from data | `post.tone`, `post_fx.gd` |
| Bloom threshold | 0.6–0.65 | 0.7 (skin no longer blooms) | `post.glow_thr` |
| Grain | 0.035 | 0.025 | `post.grain` |
| Background grade | sat 0.92, contrast 0.85, pivot 0.3 | sat 1.0, contrast 0.8, pivot 0.25 | `visuals.json layer_grade` |
| Топь fog / mist | `#8c90c8` 0.15/0.13, `#9a9cd4` 0.16 | `#6c6cc8` 0.09/0.08, `#7a7ad0` 0.10 | `visuals.json ruins` |
| Enemy outline | width 4, moon edge 0.34 | width 6, moon edge 0.5 | `visuals.json enemy_rim` |
| Outline outside light | Топь `#4f6d5c` (green on moss), Бор `#5a4a3a`, alpha 0.45 | Топь `#8fa0d8`, Бор `#a8b4d8`, alpha 0.6 | `locations.json look.edge`, `accessibility.json edge_a` |
| Amulet light at 0% | warm `#ffca4a`, energy 0.27 | cool `#dfe6ff`, energy 0.24; gold and stronger with charge | `visuals.json hero_light`, `HeroSprite.amulet_light/amulet_colour` |
| Warm glow around the hero | always on (hero_glow 0.1) | hero_glow × charge: off at 0%, full at 100% | `Atmosphere.glow_alpha` |
| Idle, look t1 (4 drawn poses) | 6 fps = 0.67 s | held poses 0.55/0.35/0.55/0.35 = 1.8 s | `hero_drawn_frames.json durations`, `HeroSprite.frame_at_time`, `frames.py` |
| Idle, shared 12-frame sheet | 10 fps = 1.2 s | 6.5 fps = 1.85 s | `hero_drawn_sheets.json`, `hero2d/poses.py` |

## Evidence

`L<tier>-*.jpg`: before (left) and after (right), Forward+ on lavapipe at 1280×720,
driver `tests/integration/amulet/light_check_driver.gd` (`--light-check=<dir> --tier=N`).
`0pct-enemy-in-dark` = 0% Flare, an enemy at 1.2 R in the dark; `flash-room-lit` =
0.5 s into a Flare (room lit); `100pct` = full charge.

`light-check-L1..L5.txt`: the light gates after the change, all green on tiers 1–5
(past R ≤ 0.33: 0.29 / 0.26 / 0.30 / 0.27 / 0.22; lamp core ≥ 0.80: 0.86 / 0.90 / 0.83 / 0.85 / 0.81).

## Checks

- gdUnit: 1964 tests, 0 failures (new: night_hue, held-pose idle, amulet light and glow by charge).
  The one orphan reported by `combat/break_meter_test.gd` is there on the base branch too.
- `tools/ci/run_checks.sh vfx level settings`: all green.
- Not checked here: the look on a real GPU (RTX 3050), and the idle feel in motion (needs a live run).

## Variant 2: «moon» look toward the master image (trial, off by default)

Owner after variant 1: «still nothing like the master image». `visuals.json looks.moon`
(src/world/visual_look.gd), on with `--look=moon` or the project setting `navi/art/look`:
darkness × 0.32 (Топь 0.78 → 0.25), night_hue [1.0, 0.95, 1.25], background grade
sat 1.2 / bright 1.2 with lavender haze `#7d80c8` stronger on far layers, post sat 1.08,
bloom from 0.55 at 1.0, vignette 0.22.

`moon-L<tier>-vs-reference.jpg`: master image / variant 1 / variant 2, same spot at 0%.
`light-check-moon-L<tier>.txt`: the light gate fails by design in this look: past R
keeps 0.67 / 0.68 / 0.62 of the plain frame (rule ≤ 0.33). The light circle, the
weakness-in-light rule and the Flare wave still run, but the darkness no longer hides
anything, so they barely show.

Not reachable by grading: the master is a single painting with a moon, a close-up
hero and a foreground framed for one shot; the game frame is a level with a HUD, a
small hero and procedural rooms. The moon, the sky and the lush foreground are art.

Checks: gdUnit 1970 / 1970 (the intermittent orphan in combat/break_meter_test and
enemies/lore_rule_test shows on the base branch too).

## Variant 3 (owner's choice): moonlit surface, darkness only underground, no grass stalks

- The «moon» look is the default (`project.godot navi/art/look="moon"`); it no longer
  scales the darkness itself (no dk_mult, and no bloom override so snow does not bloom).
- Surface rooms: darkness × tuning `surface_dark_mult` 0.32 (Топь 0.78 → 0.25), the look's
  night_hue; underground: the full wave-1 darkness and the location night_hue. The blend
  fades over `surface_fade` 0.8 s at a room change (`Darkness.surface_blend`).
- Which room is open sky: `LevelFlow.open_sky(room)` = the room's `sky` flag when the level
  generator sets one (level review LR-3 / LR-40), else depth band 0. Rooms outside a graph
  level count as surface. Room events (`hold`, Лихо's `light_cap`) still darken any room.
- VFX grass stalks removed from every location (`vfx.json world.*.grass`); the vfx check now
  asserts there is none.
- GDD amulet-and-flare §3.9 records the surface / underground rule.

Evidence: `v3-L<tier>-surface-and-cave.jpg` (before / surface now / underground now, 0%),
`bg-L<tier>-<surface|under>-before-after.jpg` (bg-check strips, before on top).
`light-check-L1..L5.txt`: sections 1-4 force the underground rule and stay green
(past R 0.26-0.30, core ≥ 0.80); section 5 is the surface (past R 0.62-0.69, dk 0.25-0.28).

Checks: gdUnit 1974 / 1974; `run_checks.sh vfx level settings` green.
