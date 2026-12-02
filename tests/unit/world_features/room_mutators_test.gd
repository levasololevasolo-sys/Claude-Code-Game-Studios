## Мутаторы заготовок и диковины (redesign plan У-13), секреты в три уровня
## (У-10): RoomMutators pure rules on built levels of all five locations.
extends GdUnitTestSuite

const SEEDS: int = 30

static var _cache: Dictionary = {}

static func _json(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % n))

static func _levels() -> Array:
	if _cache.has("l"):
		return _cache.l
	var tune := _json("tuning")
	var arts := _json("artifacts")
	var enc := _json("encounters")
	var locs := _json("locations")
	var out: Array = []
	for s in SEEDS:
		var tier := 1 + s % 5
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(tune), arts, tier), enc)
		out.append({ "tier": tier, "lv": LevelGen.build(LevelGen.level_seed(5000 + s, tier), tier, lib, t, { "elites_ok": true }) })
	_cache.l = out
	return out

## A 1-room fixture level: a 1x1 module room with a floor row and a pit.
static func _tiny(rows: Array) -> Dictionary:
	return { "module_w": 16, "module_h": 9, "grid": PackedStringArray(rows),
		"rooms": [{ "i": 0, "id": "t", "kind": "hall", "x": 0, "y": 0, "w": 1, "h": 1, "path": "main" }] }

func test_flood_fills_only_the_lowest_floor_run_of_enough_cells() -> void:
	var lv := _tiny([
		"################",
		"#..............#",
		"#..............#",
		"#.....####.....#",
		"#..............#",
		"#..............#",
		"#.......########",
		"################",
		"################"])
	var cells := RoomMutators.flood_cells(lv, 0, 4)
	# The ledge (row 2) and the shelf (row 5) are higher: only row 6, x 1..7, floods.
	assert_array(cells).contains_exactly([Vector2i(1, 6), Vector2i(2, 6), Vector2i(3, 6), Vector2i(4, 6), Vector2i(5, 6), Vector2i(6, 6), Vector2i(7, 6)])
	assert_array(RoomMutators.flood_cells(lv, 0, 8)).is_empty()

func test_flood_leaves_a_floor_open_at_one_end_dry() -> void:
	# Owner 2026-12-01: water hung over flat floor beside a dip. The lowest run
	# here ends in a door gap on the right: not a hollow, no water.
	var lv := _tiny([
		"################",
		"#..............#",
		"#..............#",
		"#..............#",
		"#..............#",
		"#..............#",
		"#...............",
		"################",
		"################"])
	assert_array(RoomMutators.flood_cells(lv, 0, 4)).is_empty()

func test_flood_cells_of_an_already_flooded_hollow_stay_the_same() -> void:
	# The features check forces mutators after the level starts: a room the
	# level already flooded must still report its water cells.
	var lv := _tiny([
		"################",
		"#..............#",
		"#..............#",
		"#..............#",
		"#..............#",
		"#..............#",
		"#..............#",
		"###.....########",
		"################"])
	var dry := RoomMutators.flood_cells(lv, 0, 4)
	var grid: PackedStringArray = lv.grid
	for c: Vector2i in dry:
		grid[c.y] = grid[c.y].substr(0, c.x) + "~" + grid[c.y].substr(c.x + 1)
	lv.grid = grid
	assert_array(dry).is_not_empty()
	assert_str(str(RoomMutators.flood_cells(lv, 0, 4))).is_equal(str(dry))

func test_assign_never_touches_skip_kinds_and_keeps_the_cap() -> void:
	var tbl := _json("mutators")
	var skip: Array = tbl.skip_kinds
	var seen := {}
	for e: Dictionary in _levels():
		var lv: Dictionary = e.lv
		var m := RoomMutators.assign(lv, tbl, int(lv.seed), int(e.tier))
		assert_int(m.size()).is_less_equal(int(tbl.max_per_level))
		for ri: int in m:
			var room: Dictionary = lv.rooms[ri]
			assert_bool(skip.has(String(room.kind))).is_false()
			assert_bool(((tbl.mutators[m[ri]] as Dictionary).kinds as Array).has(String(room.kind))).is_true()
			seen[m[ri]] = true
			if m[ri] == "flooded":
				assert_array(RoomMutators.flood_cells(lv, ri, 4)).is_not_empty()
		assert_str(str(m)).is_equal(str(RoomMutators.assign(lv, tbl, int(lv.seed), int(e.tier))))
	for id in RoomMutators.IDS:
		assert_bool(seen.has(id)).override_failure_message("mutator %s never rolled" % id).is_true()

func test_omen_weights_tilt_the_mutator_pick() -> void:
	var tbl := _json("mutators")
	var plain := 0
	var tilted := 0
	var omen := { "mut_w": { "flooded": 50.0 }, "mut_add": 0.3 }
	for e: Dictionary in _levels():
		var lv: Dictionary = e.lv
		plain += RoomMutators.assign(lv, tbl, int(lv.seed), int(e.tier)).values().count("flooded")
		tilted += RoomMutators.assign(lv, tbl, int(lv.seed), int(e.tier), omen).values().count("flooded")
	assert_int(tilted).is_greater(plain * 2)

func test_template_allow_list_blocks_other_mutators() -> void:
	var tbl := _json("mutators")
	var e: Dictionary = _levels()[0]
	var lv: Dictionary = e.lv
	var allow := {}
	for room: Dictionary in lv.rooms:
		allow[String(room.id).trim_suffix("~m")] = []
	assert_dict(RoomMutators.assign(lv, tbl, int(lv.seed), 1, { "mut_add": 1.0 }, allow)).is_empty()

func test_encounter_rooms_never_collapse() -> void:
	var tbl := _json("mutators")
	for e: Dictionary in _levels():
		var lv: Dictionary = e.lv
		var m := RoomMutators.assign(lv, tbl, int(lv.seed), int(e.tier), { "mut_w": { "collapse": 99.0 }, "mut_add": 1.0 })
		for en: Dictionary in lv.encounters:
			assert_str(String(m.get(int(en.room), ""))).is_not_equal("collapse")

func test_every_level_gets_one_or_two_curios_on_a_floor() -> void:
	var tbl := _json("mutators")
	for e: Dictionary in _levels():
		var lv: Dictionary = e.lv
		var cs := RoomMutators.curios(lv, tbl, int(lv.seed))
		assert_int(cs.size()).is_between(1, 2)
		var rooms := {}
		for c: Dictionary in cs:
			assert_bool(rooms.has(int(c.room))).is_false()
			rooms[int(c.room)] = true
			var cell: Vector2i = c.c
			assert_str(String(lv.grid[cell.y + 1][cell.x])).is_equal("#")
			assert_dict(RoomMutators.curio_row(tbl, String(c.id))).is_not_empty()
		assert_int(RoomMutators.curios(lv, tbl, int(lv.seed), { "curio_add": 1 }).size()).is_greater_equal(cs.size())

func test_hints_stand_by_pocket_walls_and_hint_all_covers_every_wall() -> void:
	var tbl := _json("mutators")
	var walls := 0
	for e: Dictionary in _levels():
		var lv: Dictionary = e.lv
		var all := RoomMutators.hints(lv, tbl, int(lv.seed), { "hint_all": true })
		assert_int(all.size()).is_equal((lv.walls as Array).size())
		walls += all.size()
		for h: Dictionary in all:
			assert_bool(["zarubki", "soroka", "gnilushka"].has(String(h.kind))).is_true()
			var c1: Vector2i = (lv.walls[int(h.wall)] as Dictionary).c1
			assert_int(absi((h.c as Vector2i).x - c1.x)).is_less_equal(int(tbl.secrets.hint_off_cells))
			# Never on the pocket side (where the rich chest lies).
			for ch: Dictionary in lv.chests:
				if bool(ch.rich) and int(ch.room) == int((lv.walls[int(h.wall)] as Dictionary).room):
					assert_int(signi((ch.c as Vector2i).x - c1.x)).is_not_equal(signi((h.c as Vector2i).x - c1.x))
		assert_int(RoomMutators.hints(lv, tbl, int(lv.seed)).size()).is_less_equal(all.size())
	assert_int(walls).is_greater(0)

func test_cursed_chest_is_a_plain_chest_and_forced_by_the_omen() -> void:
	var tbl := _json("mutators")
	var any := 0
	for e: Dictionary in _levels():
		var lv: Dictionary = e.lv
		var i := RoomMutators.cursed_chest(lv, tbl, int(lv.seed), { "cursed_force": true })
		if i >= 0:
			any += 1
			var ch: Dictionary = lv.chests[i]
			assert_bool(bool(ch.rich) or bool(ch.get("vault", false))).is_false()
			assert_int(RoomMutators.secret_total(lv, i)).is_equal((lv.walls as Array).size() + 1 + (lv.seals as Array).size())
	assert_int(any).is_greater(SEEDS / 2)

func test_vows_break_on_their_own_trigger_only() -> void:
	assert_bool(RoomMutators.vow_broken("no_hit", true, false)).is_true()
	assert_bool(RoomMutators.vow_broken("no_hit", false, true)).is_false()
	assert_bool(RoomMutators.vow_broken("no_flare", false, true)).is_true()
	assert_bool(RoomMutators.vow_broken("no_flare", true, false)).is_false()
	assert_bool(RoomMutators.vow_broken("other", true, true)).is_false()
	assert_str(RoomMutators.counter_text(2, 5)).is_equal("Секреты 2/5")
