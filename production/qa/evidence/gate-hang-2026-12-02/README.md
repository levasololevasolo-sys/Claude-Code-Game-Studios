# Hang after «зайти в Навь» (2026-12-02)

Owner's report: the game hangs after the gate of the base. Reproduced on the
owner's save (tests/fixtures/saves/gate_hang_v5.json, 4 finished runs) with
`--gate-check`: from the gate to the Доли screen one frame took 4.5-6.5 s
(headless, cloud CPU). The GDScript backtrace taken in that frame
(SIGSEGV on purpose) pointed at LevelArt._draw -> _draw_room -> faces(): every
room's LevelArt (40-50 per level) scanned the whole level grid for rock faces.

Fix: LevelArt.faces_of() finds the faces once per level and keeps them on it.

| | longest frame gate -> first screen |
|---|---|
| before (gate-check-before-fix.txt) | 4522-6542 ms, 6/6 rounds FAIL (> 3000 ms) |
| after (gate-check-log-after.txt, run_checks.sh, xvfb) | 1023-1135 ms, 4/4 rounds OK |

gate-first-screen.png: the Доли screen right after the gate, round 0.
