## Chest placement by room risk (design/gdd/loot-and-chests.md §3.7).
extends GdUnitTestSuite

const CFG := {
	"keep": { "secret": 1.0, "nook": 1.0, "yard": 1.0, "hall": 0.25 },
	"hall_needs_fight": true,
	"add": { "arena": { "max": 1, "min_pack": 3 }, "gauntlet": { "max": 1, "min_pack": 0, "door_gap": 1 } },
	"grade_min": { "nook": "plain", "arena": "sturdy", "gauntlet": "ornate" },
	"clear_first": ["arena"],
	"door_gap": 3,
}

## One 16x9-cell module room per kind, side by side, flat floor on row 7.
func _level(kinds: Array) -> Dictionary:
	var grid := PackedStringArray()
	var w := 16 * kinds.size()
	for y in 9:
		var row := ""
		for x in w:
			row += "#" if y == 0 or y == 8 else "."
		grid.append(row)
	var rooms: Array = []
	for i in kinds.size():
		rooms.append({ "i": i, "kind": kinds[i], "x": i, "y": 0, "w": 1, "h": 1, "entry": "L0", "used": ["L0", "R0"] })
	return { "module_w": 16, "module_h": 9, "grid": grid, "rooms": rooms }

func test_corridor_mark_dropped() -> void:
	var lv := _level(["corr"])
	assert_array(ChestPlacement.place(lv, [{ "c": Vector2i(8, 7), "room": 0, "roll": 0.0 }], [], CFG)).is_empty()

func test_hall_without_fight_dropped_with_fight_kept() -> void:
	var lv := _level(["hall"])
	var m := [{ "c": Vector2i(8, 7), "room": 0, "roll": 0.1 }]
	assert_array(ChestPlacement.place(lv, m, [], CFG)).is_empty()
	assert_int(ChestPlacement.place(lv, m, [{ "room": 0, "size": 3 }], CFG).size()).is_equal(1)

func test_hall_roll_over_keep_dropped() -> void:
	var lv := _level(["hall"])
	assert_array(ChestPlacement.place(lv, [{ "c": Vector2i(8, 7), "room": 0, "roll": 0.5 }], [{ "room": 0, "size": 3 }], CFG)).is_empty()

func test_nook_kept_plain() -> void:
	var got := ChestPlacement.place(_level(["nook"]), [{ "c": Vector2i(8, 7), "room": 0, "roll": 0.0 }], [], CFG)
	assert_int(got.size()).is_equal(1)
	assert_str(String(got[0].grade_min)).is_equal("plain")
	assert_bool(bool(got[0].clear)).is_false()

func test_arena_reward_far_from_entry_locked_sturdy() -> void:
	var got := ChestPlacement.place(_level(["arena"]), [], [{ "room": 0, "size": 5 }], CFG)
	assert_int(got.size()).is_equal(1)
	var c: Vector2i = got[0].c
	assert_bool(c.x > 8).is_true()  # the far half from the L0 entry
	assert_bool(bool(got[0].clear) and bool(got[0].challenge_ok)).is_true()
	assert_str(String(got[0].grade_min)).is_equal("sturdy")

func test_arena_small_fight_no_chest() -> void:
	assert_array(ChestPlacement.place(_level(["arena"]), [], [{ "room": 0, "size": 2 }], CFG)).is_empty()

func test_arena_biggest_fight_wins() -> void:
	var got := ChestPlacement.place(_level(["arena", "arena"]), [], [{ "room": 0, "size": 4 }, { "room": 1, "size": 7 }], CFG)
	assert_int(got.size()).is_equal(1)
	assert_int(int(got[0].room)).is_equal(1)

func test_gauntlet_ornate() -> void:
	var got := ChestPlacement.place(_level(["gauntlet"]), [], [], CFG)
	assert_int(got.size()).is_equal(1)
	assert_str(String(got[0].grade_min)).is_equal("ornate")

func test_at_least_raises_only_lower_grade() -> void:
	var order := ["plain", "sturdy", "ornate"]
	assert_str(Chest.at_least("plain", "sturdy", order)).is_equal("sturdy")
	assert_str(Chest.at_least("ornate", "sturdy", order)).is_equal("ornate")
	assert_str(Chest.at_least("sturdy", "", order)).is_equal("sturdy")
