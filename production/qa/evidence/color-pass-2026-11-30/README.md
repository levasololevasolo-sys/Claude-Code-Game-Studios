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
