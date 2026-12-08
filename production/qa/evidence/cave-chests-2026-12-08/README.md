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

## Second pass, same day

Owner: «все так же летает, он касается земли только одним краешком … пусть самая
правая граница будет касаться поверхности, если сундук будет уходить чуть-чуть вниз
текстуры, ничего страшного».

Cause: the chest frames are drawn in 3/4 view. The front corner is the art's lowest
point and the bottom edges climb away from it: at the right edge 4–13 px over the
floor line. The chest touched the ground with one corner.

Fix: tools/asset-pipeline/navart/chests.py measures `base` per chest (base_gap: the
gap under the right edge, 90 % of the width) into assets/art/props/chest/index.json;
Chest.frame_rect draws the frames that much lower, so the right edge meets the
floor and the front corner goes into the ground (10–17 px). Challenge-chest chains
follow (Chest.sink). Applies to every location chest, house chests too.

Tests: chest_ground_test (right edge on the floor for all 17 chest sets, watched
failing on the old drawing: every set hung 4–13 px; no chest sinks past a third of
its height). The location-bugs check now shoots a real chest of an underground room
per location (`cave-chest-<loc>.jpg`, replaced) and checks it is drawn into the floor.
`before-after-sink-swamp.jpg`: left before, right after.
