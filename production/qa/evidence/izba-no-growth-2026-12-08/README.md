# Nothing grows on an izba, 2026-12-08

Owner: «тут почему-то дерево растёт из избушки, бот принял это за норму?»
(koschei-tiles.jpg: a glowing stump on the ridge of a Koschei izba).

Cause: the glowing stumps, candles and torches (VfxLamps) and the living grass
(VfxGrass) stood on LevelRoom.surfaces, every floor top with air over it. That
list counts one-way cells too: planks, the izba roof cells (`r`) and the floor
inside a house. On a Koschei izba the stump stood on the roof cells' flat top,
which the painted roof puts at its ridge.

Why it was missed: the placement rules covered the chests (stand_problem), the
dressing (LevelDecor._spot, ground only) and lamps near a chest (KEEP_OFF), but
no check asked where the lamps and the grass stand. The roof checks looked at
the hero only, and the koschei-tiles shot was reviewed for the tiles.

Fix: LevelRoom.layout.ground (surfaces(..., ground_only = true)): `#` cells under
open air, not under a house. Lamps and grass use it.

Tests: vfx_growth_ground_test (every lamp and tuft over 40 levels stands on
ground; watched failing on the old code: lamps on `=` and inside houses). The
location-bugs check asks that no lamp and no grass grows on any walk-in izba
(watched failing on the old code: two lamps on the Koschei izba).
`before-after-koschei-izba.jpg`: the same view before and after; `roof-<loc>.jpg`.
