## Owner 2026-11-30: from a ledge of the earth between surface rooms the hero
## ran off the map. Every open cell outside the rooms holds an invisible wall
## (LevelRoom.outside_walls), so no spot outside a room can be stood on.
extends GdUnitTestSuite

func _covered(walls: Array) -> Dictionary:
	var out := {}
	for r: Rect2 in walls:
		for x in range(int(r.position.x), int(r.end.x)):
			out[Vector2i(x, int(r.position.y))] = true
	return out

func _level(tier: int, s: int) -> Dictionary:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	return LevelGen.build(LevelGen.level_seed(s, tier), tier, LevelGen.library(String(loc.get("lib", "swamp"))), t, {})

## Open cells with ground under them (a spot a hero could stand on) outside
## every room, with `walls` counted as solid.
func _stand_outside(l: Dictionary, walls: Dictionary) -> Array:
	var mask := LevelRoom.room_mask(l)
	var g: PackedStringArray = l.grid
	var out: Array = []
	for y in g.size() - 1:
		for x in g[y].length():
			var c := Vector2i(x, y)
			if mask[y][x] == 1 or g[y][x] == "#" or walls.has(c):
				continue
			var below := g[y + 1][x]
			if below == "#" or below == "=" or walls.has(Vector2i(x, y + 1)):
				out.append(c)
	return out

func test_outside_walls_cover_open_cells_outside_the_room() -> void:
	# Arrange: a 2x1-module level (module 4x2), one room in module (1, 0)
	var l := { "cols": 8, "rows": 2, "module_w": 4, "module_h": 2,
		"grid": PackedStringArray(["........", "####...."]),
		"rooms": [{ "x": 1, "y": 0, "w": 1, "h": 1 }] }
	# Act
	var cov := _covered(LevelRoom.outside_walls(l))
	# Assert: the open cells of module 0 are walled, the room's are not
	assert_bool(cov.has(Vector2i(0, 0))).is_true()
	assert_bool(cov.has(Vector2i(3, 0))).is_true()
	assert_bool(cov.has(Vector2i(4, 0))).is_false()
	assert_bool(cov.has(Vector2i(0, 1))).is_false()

func test_no_level_leaves_a_spot_to_stand_on_outside_its_rooms() -> void:
	# Arrange / Act: 6 seeds of every location
	var raw := 0
	for tier in range(1, 6):
		for s in [1, 7, 42, 99, 314, 2026]:
			var l := _level(tier, s)
			raw += _stand_outside(l, {}).size()
			var left := _stand_outside(l, _covered(LevelRoom.outside_walls(l)))
			# Assert
			assert_array(left).override_failure_message("tier %d seed %d: %d spots outside rooms, first %s" % [tier, s, left.size(), str(left.slice(0, 3))]).is_empty()
	# the spots the walls close are real: without them a hero could stand outside
	assert_int(raw).is_greater(0)
