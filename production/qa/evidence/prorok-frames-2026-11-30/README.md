# Пророк plays painted frames (Н4), 2026-11-30

Run: `NAVI_CHECKS_ALLOW_SLOTS=1 bash tools/ci/run_checks.sh lobby` (GREEN, 0 fails).
The lobby check now beats a boss before the first death, so the late stations
(Пророк, Офеня) stand in the yard and get their dialogue shots too.

- `yard-prorok.png`: Пророк at his station at play zoom (idle sheet, 16 frames).
- `dialogue-prorok.png`, `dialogue-prorok-150.png`: his talk box at 100% and 150% text.

Sheets: `tools/asset-pipeline/navart/prorok_frames.py` from
`assets/art/incoming/w5-cloud/npc/prorok/` (idle 16, talk 8, react 10, cell 208x307).
- `prologue-old-man.png`: the same frames as the old man in the prologue (`story` check, GREEN).
