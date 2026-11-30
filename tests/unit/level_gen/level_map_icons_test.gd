## LD-7 readable minimap: заслон / elite «!» once the room is seen, seals,
## lore letters, meeting and forge doors on their trails' shrines, landmark
## rooms (named), the second depth-2 branch with a reward, at most
## corr_run_max corridors in a row, rooms_per_loc from one source.
extends GdUnitTestSuite

func _json(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % n))

func _lib() -> Dictionary:
	return LevelGen.prepare(_json("room_templates_swamp"))

func _t() -> Dictionary:
	return LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(_json("tuning")), _json("artifacts"), 2), _json("encounters"))

func _level(seed_value: int = 4242, t: Dictionary = {}) -> Dictionary:
	return LevelGen.build(seed_value, 2, _lib(), t if not t.is_empty() else _t(), { "elites_ok": true })

func _kinds(m: LevelMap) -> Array:
	return m.icons().map(func(ic: Dictionary) -> String: return String(ic.kind))

func test_encounter_shows_once_its_room_is_seen_not_before() -> void:
	# Arrange
	var l := _level()
	assert_array(l.encounters).is_not_empty()
	var ri := int((l.encounters[0] as Dictionary).room)
	var m := LevelMap.new(l)
	assert_bool(_kinds(m).has("encounter") or _kinds(m).has("elite")).is_false()
	# Act: a neighbour is entered, so the encounter room is only seen.
	var nb := -1
	for e: Array in l.edges:
		if int(e[1]) == ri:
			nb = int(e[0])
	m.visit(nb)
	# Assert
	assert_str(m.state(ri)).is_equal("seen")
	var at_room: Array = m.icons().filter(func(ic: Dictionary) -> bool: return int(ic.room) == ri and String(ic.kind) in ["encounter", "elite"])
	assert_int(at_room.size()).is_equal(1)

func test_landmark_rooms_are_flagged_and_named_on_the_map() -> void:
	var l := _level()
	var lm: Array = (l.rooms as Array).filter(func(r: Dictionary) -> bool: return bool(r.get("landmark", false)))
	assert_array(lm).is_not_empty()
	for r: Dictionary in lm:
		assert_bool(String(r.id).get_slice("~", 0) in ["sw_bridge_01", "sw_hall_02", "sw_village_01", "sw_pier_01", "sw_arena_open_02"]).is_true()
	var m := LevelMap.new(l)
	m.visit(int((lm[0] as Dictionary).i))
	var ics: Array = m.icons().filter(func(ic: Dictionary) -> bool: return String(ic.kind) == "landmark")
	assert_int(ics.size()).is_greater_equal(1)
	assert_str(String((ics[0] as Dictionary).info.name)).is_not_empty()

## LR-24: one landmark room a level, on every seed.
func test_every_level_has_exactly_one_landmark() -> void:
	for s in 12:
		# Arrange / Act
		var l := _level(500 + s)
		var n := 0
		for r: Dictionary in l.rooms:
			if bool(r.get("landmark", false)):
				n += 1
		# Assert
		assert_int(n).override_failure_message("seed %d: %d landmarks" % [500 + s, n]).is_equal(1)

## LR-24: each library has at least two landmark rooms to pick the level's one from.
func test_two_landmark_templates_in_every_library() -> void:
	for loc: String in ["swamp", "forest", "frost"]:
		var n := 0
		for tp: Dictionary in (_json("room_templates_" + loc).templates as Array):
			if bool(tp.get("landmark", false)):
				n += 1
		assert_int(n).is_greater_equal(2)

func test_meet_and_forge_doors_show_on_their_shrines() -> void:
	var l := _level()
	var f: Dictionary = l.forks[0]
	var m := LevelMap.new(l)
	m.set_doors(int(f.room), [{ "type": "meet", "god": "" }, { "type": "svarog", "god": "svarog" }])
	var ks := _kinds(m)
	assert_bool(ks.has("meet")).is_true()
	assert_bool(ks.has("forge")).is_true()
	var forge: Array = m.icons().filter(func(ic: Dictionary) -> bool: return String(ic.kind) == "forge")
	assert_int(int((forge[0] as Dictionary).room)).is_equal(int((f.trails[1] as Dictionary).shrine))

func test_lore_shows_only_in_a_visited_room() -> void:
	var l := _level()
	var ri := int((l.rooms[3] as Dictionary).i)
	l["lore"] = [{ "room": ri, "c": Vector2i(int(l.rooms[3].x) * 16 + 4, int(l.rooms[3].y) * 9 + 4) }]
	var m := LevelMap.new(l)
	assert_bool(_kinds(m).has("lore")).is_false()
	m.visit(ri)
	assert_bool(_kinds(m).has("lore")).is_true()

func test_seal_room_shows_its_seal_icon() -> void:
	var l := _level()
	assert_array(l.seals).is_not_empty()
	var m := LevelMap.new(l)
	m.visit(int((l.seals[0] as Dictionary).room))
	assert_bool(_kinds(m).has("seal")).is_true()

func _corr_chain(run_max: int) -> Array:
	var st := LevelGen.St.new()
	st.rng.seed = 5
	st.t = { "corr_run_max": run_max }
	st.lib = LevelGen._lib_for(_lib(), 1)
	var entry: Dictionary = LevelGen._by_kind(st, ["entry"])[0]
	var r := LevelGen._put(st, LevelGen.R.new(entry, 0, 0, "entry", 0, "main"))
	return LevelGen._grow(st, r, [["corr"], ["corr"], ["corr"]], 0, "trail", ["R"])

func test_third_corridor_in_a_row_is_refused() -> void:
	# Arrange / Act: an entry, then three corridors east in a row.
	var capped := _corr_chain(2)
	var free := _corr_chain(3)
	# Assert: the cap of 2 refuses the third, a cap of 3 lets it dock.
	assert_array(capped).is_empty()
	assert_int(free.size()).is_equal(4)

func test_levels_keep_corr_runs_within_the_cap() -> void:
	var t := _t()
	for s in 12:
		assert_int(LevelGen.corr_run_max(_level(100 + s, t))).is_less_equal(int(t.corr_run_max))

func test_second_branch_is_a_depth_two_dead_end_with_a_nook() -> void:
	# Arrange: every section wants a second branch.
	var t := _t()
	t["branch_second"] = 1.0
	var deep := 0
	for s in 8:
		var l := _level(300 + s, t)
		var rooms: Array = l.rooms
		for e: Array in l.edges:
			var a: Dictionary = rooms[int(e[0])]
			var b: Dictionary = rooms[int(e[1])]
			if String(e[2]) == "branch" and String(a.path) == "branch" and String(a.kind) in ["gauntlet", "climb"]:
				deep += 1
				# Assert: the branch ends in a nook (its chest is the reward).
				assert_str(String(b.kind)).is_equal("nook")
	assert_int(deep).is_greater(0)

func test_rooms_per_loc_comes_from_tuning() -> void:
	var c := ThreatBudget.config({ "B0": 7.0 })
	assert_int(int(c.rooms_per_loc)).is_equal(int(_json("tuning").rooms_per_loc))
	assert_bool(_json("threat").has("rooms_per_loc")).is_false()
