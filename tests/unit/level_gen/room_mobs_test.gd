## LR-10..LR-16 (level review 2026-11-30, game-designer sign-off §3): mobs a
## room come from level.room_mobs by row and depth band with the tier shift;
## lone marks (e N A m) are packs of their own; marks keep clear of the entry
## door; flyers stay in a share of the fight rooms; the first elite goes to a
## pack of 3+.
extends GdUnitTestSuite

func _t() -> Dictionary:
	return {
		"room_mobs": {
			"corr": {"surface": [2, 3], "roots": [3, 4], "deep": [3, 5]},
			"arena": {"surface": [4, 5], "roots": [5, 6], "deep": [6, 7]},
			"zaslon": {"surface": [4, 5], "roots": [5, 7], "deep": [6, 8]},
			"elite": {"deep": [7, 9]},
			"khutor": {"surface": [1, 3]},
			"mini": {"surface": [1, 2], "roots": [1, 2], "deep": [2, 2]},
			"shaft": {"surface": [0, 1], "roots": [0, 2], "deep": [1, 2]},
		},
		"room_mobs_tier": {"1": [-1, -1], "3": [0, 0], "5": [1, 1]},
		"room_mobs_fixed": ["khutor", "mini", "shaft"],
		"room_mobs_floor": 2, "room_mobs_cap": 10,
	}

func test_mob_row_takes_the_stage_then_the_room() -> void:
	var t := _t()
	assert_str(LevelGen.mob_row({ "kind": "hall", "stage": "zaslon" }, ["E"], t)).is_equal("zaslon")
	assert_str(LevelGen.mob_row({ "kind": "corr" }, ["m"], t)).is_equal("mini")
	assert_str(LevelGen.mob_row({ "kind": "yard" }, ["E", "A"], t)).is_equal("khutor")
	assert_str(LevelGen.mob_row({ "kind": "climb" }, ["e"], t)).is_equal("shaft")
	assert_str(LevelGen.mob_row({ "kind": "gauntlet" }, ["e"], t)).is_equal("corr")

func test_mob_range_shifts_by_tier_but_not_the_fixed_rows() -> void:
	var t := _t()
	# Arrange / Act / Assert: arena deep 6..7, tier 5 +1/+1, tier 1 -1/-1
	assert_that(LevelGen.mob_range("arena", 2, 3, t)).is_equal(Vector2i(6, 7))
	assert_that(LevelGen.mob_range("arena", 2, 5, t)).is_equal(Vector2i(7, 8))
	assert_that(LevelGen.mob_range("corr", 0, 1, t)).is_equal(Vector2i(2, 2))  # floor 2
	assert_that(LevelGen.mob_range("mini", 0, 5, t)).is_equal(Vector2i(1, 2))  # fixed
	# a band the row lacks takes the nearest one
	assert_that(LevelGen.mob_range("elite", 0, 3, t)).is_equal(Vector2i(7, 9))

func _out(grid: Array) -> Dictionary:
	return { "grid": PackedStringArray(grid), "module_w": 16, "module_h": 9 }

func _flat_room() -> Array:
	var g: Array = []
	for y in 9:
		g.append("#" + ".".repeat(30) + "#" if y < 8 else "#".repeat(32))
	return g

func test_entry_shift_moves_a_mark_off_the_door() -> void:
	# Arrange: a 2x1 room entered from the left, a mark 3 cells from the door
	var out := _out(_flat_room())
	var room := { "x": 0, "y": 0, "w": 2, "h": 1, "entry": "L0" }
	# Act
	var c := LevelGen.entry_shift(out, room, Vector2i(3, 7), 8)
	# Assert
	assert_int(c.x).is_greater_equal(8)
	assert_bool(LevelGen.near_entry(out, room, c, 8)).is_false()
	assert_bool(LevelGen.near_entry(out, room, Vector2i(3, 7), 8)).is_true()

func test_lone_marks_become_their_own_packs() -> void:
	# Arrange: one E far from the door and one e on the same floor
	var out := _out(_flat_room())
	var room := { "i": 0, "x": 0, "y": 0, "w": 2, "h": 1, "entry": "L0", "kind": "corr", "band": 1, "floor_band": 1 }
	var marks := [{ "ch": "E", "c": Vector2i(24, 7), "room": 0 }, { "ch": "e", "c": Vector2i(12, 7), "room": 0 }]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	# Act
	var made := LevelGen._room_mobs(room, marks, out, 3, 2, _t(), rng, 5, {})
	# Assert: e is a pack of 1 with its spot, E takes the rest of 3..4
	var spot: Array = made.filter(func(p: Dictionary) -> bool: return String(p.spot) == "e")
	assert_int(spot.size()).is_equal(1)
	assert_int(int(spot[0].size)).is_equal(1)
	var total := 0
	for p: Dictionary in made:
		total += int(p.size)
	assert_int(total).is_between(3, 4)

func test_ambush_turns_mini_scene_in_first_fights_of_tier_one() -> void:
	var out := _out(_flat_room())
	var room := { "i": 0, "x": 0, "y": 0, "w": 2, "h": 1, "entry": "L0", "kind": "corr", "band": 0, "floor_band": 0 }
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var made := LevelGen._room_mobs(room, [{ "ch": "A", "c": Vector2i(20, 7), "room": 0 }], out, 1, 1, _t(), rng, 0, {})
	assert_str(String(made[0].spot)).is_equal("m")

func test_flyers_stay_in_a_share_of_fight_rooms() -> void:
	# Arrange: 10 fight rooms, each with an F
	var marks: Array = []
	var packs: Array = []
	for i in 10:
		packs.append({ "room": i })
		marks.append({ "ch": "F", "room": i, "c": Vector2i(i, 0) })
	marks.append({ "ch": "F", "room": 50, "c": Vector2i(0, 0) })  # no fight there
	var out := { "marks": marks }
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Act
	LevelGen._cap_flyers(out, packs, 0.35, rng)
	# Assert: round(10 * 0.35) = 4 rooms keep their flyer
	assert_int((out.marks as Array).size()).is_equal(4)

func test_first_elite_goes_to_a_pack_of_three_or_more() -> void:
	var packs := [
		{ "room": 1, "k": 1, "size": 1, "spot": "m" },
		{ "room": 2, "k": 1, "size": 2, "spot": "" },
		{ "room": 3, "k": 1, "size": 4, "spot": "" },
	]
	assert_int(LevelGen.first_combat_pack(packs)).is_equal(2)

func test_first_elite_skips_a_crowded_room() -> void:
	# Arrange: room 1 holds 4 + 3 mobs (an arena), room 2 a skirmish of 3
	var packs := [
		{ "room": 1, "k": 1, "size": 4, "spot": "" },
		{ "room": 1, "k": 1, "size": 3, "spot": "" },
		{ "room": 2, "k": 2, "size": 3, "spot": "" },
	]
	# Act / Assert: the elite goes to the skirmish, though it comes later
	assert_int(LevelGen.first_combat_pack(packs)).is_equal(2)

func test_archer_nest_takes_a_ranged_walker_open_at_k() -> void:
	var table := {
		"thrower": { "pack_role": "ranged" },
		"bat": { "pack_role": "ranged", "flies": true },
		"rootling": { "pack_role": "ambusher" },
		"wolf": { "pack_role": "fodder" },
	}
	var intro := { "thrower": 2, "bat": 1, "rootling": 1, "wolf": 1 }
	assert_str(World.spot_mob_kind("N", intro, table, 1)).is_equal("")
	assert_str(World.spot_mob_kind("N", intro, table, 2)).is_equal("thrower")
	assert_str(World.spot_mob_kind("A", intro, table, 1)).is_equal("rootling")
	assert_str(World.spot_mob_kind("e", intro, table, 3)).is_equal("")

func test_archer_nests_spread_over_every_ranged_kind() -> void:
	# Arrange: two ranged walkers open
	var table := { "archer": { "pack_role": "ranged" }, "thrower": { "pack_role": "ranged" } }
	var intro := { "archer": 1, "thrower": 1 }
	# Act
	var a := World.spot_mob_kind("N", intro, table, 1, 0)
	var b := World.spot_mob_kind("N", intro, table, 1, 1)
	# Assert: two nests of a level get both kinds, not the first by name twice
	assert_str(a).is_not_equal(b)

## LR-20: a fight of 5+ is not followed straight by another (links skipped).
func test_rhythm_trims_the_second_big_fight_in_a_row() -> void:
	# Arrange: 0 -> link 1 -> 2, both fights of 6
	var out := {
		"rooms": [{ "kind": "arena" }, { "kind": "link" }, { "kind": "hall" }],
		"edges": [[0, 1, "main", "R0", "L0"], [1, 2, "main", "R0", "L0"]],
	}
	var packs := [
		{ "room": 0, "size": 4, "spot": "", "elites": [] }, { "room": 0, "size": 2, "spot": "", "elites": [] },
		{ "room": 2, "size": 4, "spot": "", "elites": [3] }, { "room": 2, "size": 2, "spot": "", "elites": [] },
	]
	# Act
	LevelGen.rhythm_trim(out, packs, 5)
	# Assert: room 2 becomes a breather of 2, room 0 keeps its 6
	assert_int(int(packs[0].size) + int(packs[1].size)).is_equal(6)
	assert_int(int(packs[2].size) + int(packs[3].size)).is_equal(2)
	assert_bool(3 in (packs[2].elites as Array)).is_false()

func test_rhythm_allows_two_fights_in_a_row_not_three() -> void:
	# Arrange: 0 -> 1 -> 2, three fights of 4
	var out := {
		"rooms": [{ "kind": "hall" }, { "kind": "corr" }, { "kind": "hall" }],
		"edges": [[0, 1, "main", "R0", "L0"], [1, 2, "main", "R0", "L0"]],
	}
	var packs := [
		{ "room": 0, "size": 4, "spot": "", "elites": [] },
		{ "room": 1, "size": 4, "spot": "", "elites": [] },
		{ "room": 2, "size": 4, "spot": "", "elites": [] },
	]
	# Act
	LevelGen.rhythm_trim(out, packs, 5)
	# Assert: the first two stay fights, the third calms to 2
	assert_int(int(packs[1].size)).is_equal(4)
	assert_int(int(packs[2].size)).is_equal(2)
