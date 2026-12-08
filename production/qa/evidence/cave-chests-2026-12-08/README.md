# Cave chests, 2026-12-08

Owner: «в пещерах сундуки летают, смотри какое расстояние между землёй».

Causes found and fixed:
1. The chest's halo (5 stacked discs) and a light disc under it painted over the
   floor's top edge, so the dark ground line showed about 12 px under the chest
   (the chest itself stood on the collision floor, like the hero). Every chest glow is
   now cut at the floor line (Chest.dome_points / _dome), and a dark contact shadow
   sits under the chest. `before-after-swamp.jpg`: left before, right after.
2. Floor props stood over chests: the location's glow lamps (VfxLamps: the bridge's
   glowing stump), a hint prop and curios / an overgrown room's berry bushes. Lamps now
   keep VfxLamps.KEEP_OFF px off every chest (VfxLamps.clear_x), the room features keep
   two cells off (RoomMutators.near_chest).

Tests: chest_stand_test (glow cut at the floor; no hint or curio by a chest over 40
levels, watched failing on the old RoomMutators), vfx_lamps_clear_test; the
location-bugs check fails on the old Vfx (a lamp over the bridge chest) and passes now.
`cave-chest-<loc>.jpg`: a real cave chest of each location after the fix.
