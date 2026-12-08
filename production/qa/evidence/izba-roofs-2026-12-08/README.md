# Izba chests and roofs, 2026-12-08

Owner reports on the redraw evidence (2026-12-08):
1. «сундуки летают и должны находиться в избе, а не на ступеньке» — the first
   redraw shots staged chests by hand on an izba's porch step and over a ledge
   end. In the game every chest was already placed right (251 chests of 40
   levels: none over air or a ledge end, none on a porch; the house chests
   stand inside their izba). Now `Chest.spawn_spot` (World uses it) and
   `Chest.stand_problem` are the one rule; tests/unit/world/chest_stand_test.gd
   checks every chest of 40 levels, and the shot driver checks every chest it
   shows and shows only real ones.
2. «герой бегает по крышам по воздуху» — the izba roof was a flat one-way
   plank over the painted slopes. Now the walk-in izba roof is the facade's
   painted roof line (izba_art.json `roof`, traced by tools/level-proto/izba_art.py
   `--roofs`), the flat planks are gone there, and the way up is by the
   window sills and frame tops (and Morena's porch roof).
   tests/unit/world/izba_roof_test.gd: no plank over a painted roof, every
   roof run walkable (≤ floor_max_deg), a chain of jumps from the ground over
   the ledges onto the roof for every izba of 20 levels.

Shots (location-bugs check, all five locations):
- `redraw-<loc>` — a real outdoor chest of the level, the hero on the floor beside it.
- `izba-<loc>` — a real house chest, the hero inside the izba.
- `roof-<loc>` — the hero walked up the roof slope (feet on the painted line).
- `ledge-<loc>` — the hero standing on a window sill (the window glow fades off him).
- `climb-<loc>` — the hero after a jump from the frame top: on the roof.

Checks green: location-bugs, decor, loot, arrival, level, level2, ld9-shots,
features, route, crossroads, overlap, room-frame. gdUnit 2922/2922.
