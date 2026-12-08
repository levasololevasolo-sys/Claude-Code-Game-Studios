# Texture audit 2026-12-08: placeholders replaced with Midjourney art

Shots from `tools/ci/run_checks.sh texture-audit` (driver
`tests/integration/world/texture_audit_shot_driver.gd`), `legacy`, and the
stub tour (`--stub-tour=`), downscaled to 1280x720 JPEG.

| Shot | What it shows |
|---|---|
| scree-<loc> | Painted scree at cliff feet (was flat grey discs), one per location |
| water-<loc> | Painted water body (was a flat colour rectangle) |
| koschei-tiles | Koschei platforms/top/edges redrawn (were recolours of bridge/swamp tiles) |
| under-floor-bridge | No stretched vertical streaks under raised floors |
| chest-trophies | Painted trophies on the challenge chest (were pentagon medallions), painted chains, lock and sickle mark |
| legacy-base-tree | Painted Rodovoe drevo at the outpost (was a code-drawn oak) |
| tour-* | Whole-room look after the change, forest / bridge / Koschei |

Sources: `assets/art/incoming/mj/textures/`, processing `tools/asset-pipeline/mj/textures_audit.py`.
