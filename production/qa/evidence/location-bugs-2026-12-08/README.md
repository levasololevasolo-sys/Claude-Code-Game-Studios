# Location bugs (22), 2026-12-08: in-game evidence

Captured by the `location-bugs` and `decor` checks (`tools/ci/run_checks.sh location-bugs decor`).

| Shot | Bug(s) | What it shows |
|---|---|---|
| dress-swamp/forest/frost | 1, 9, 11, 16, 18, 20 | Decor stands on its own floor run, nothing over air, rock or ramps |
| decor-<location> | 1, 7, 9, 18, 20, 21 | Validator view per location: every placement checked |
| drops | 5, 13, 15 | Dropped weapons show their own art, rested on the floor; soft beam |
| label-wall | 4, 6 | A long label wraps and fits inside its room, drawn above walls |
| idle-spare / jump-spare | 22 | Spare weapon on the back in idle and mid-jump |
| icicles | 13 | Tapered icicles under ice platforms |
| shaft | 8 | A vertical shaft painted as one backdrop |
| seam-0..2 | 19 | Near backdrop layer fades at the tile edge, no vertical seam |
