# Visual uplift, 2026-12-01

Owner approved the mock-up (`mockup-swamp-approved.jpg`, built from painted art only:
`nav_tiles_swamp.png`, `nav_bg_swamp_*`, hero and shishiga sheets) with edits: no cattails, sparse
logical decor. Terrain from painted blocks is done by the backgrounds thread (PR #36).

This change (branch claude/project-thread-6za39l):
- camera closer in rooms: `tuning.json camera_view_zoom 1.4` (hero 1.4x bigger) — `closer-camera-L1..5-surface.jpg`
- a little further back while an awake boss lives: `camera_boss_view_zoom 0.9` — `boss-camera-all-six.jpg`
  (Горыныч, Кощей, Кикимора, Лихо, Морена, Яга via `--boss-fight=<dir> --boss=<id>`)
- floor mist between the painted backdrop and the room: `visuals.json mist` — `mist-L1-surface.jpg`

Captured on Linux, Godot 4.7.1, lavapipe, 1920x1080 (`-- --bg-check=<dir> --bg-tiers=1,2,3,4,5 --fresh`).
