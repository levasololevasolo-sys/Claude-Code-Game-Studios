## «Дубовая тропа» (LD-3): the oak gate on the first fork of every level 5,
## its three rooms in order, the needle stage order, and the stage carried
## through the run save into Кощей's phase-2 quest for all five values.
extends GdUnitTestSuite

func _lib() -> Dictionary:
	return LevelGen.prepare(JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/room_templates_koschei.json")))

func _t() -> Dictionary:
	return LevelGen.tuning_for(JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json")))

func test_every_level_5_opens_its_first_fork_with_the_oak_trail() -> void:
	var lib := _lib()
	var t := _t()
	for s in range(20):
		var lv := LevelGen.build(LevelGen.level_seed(3000 + s, 5), 5, lib, t, {})
		assert_bool(bool(lv.fallback)).is_false()
		assert_int(LevelGen.oak_fork(lv)).override_failure_message("seed %d" % s).is_equal(0)
		var f: Dictionary = lv.forks[0]
		var tr: Dictionary = f.trails[int(f.oak)]
		assert_bool(bool(tr.oak)).is_true()
		var ids: Array = []
		for ri: int in tr.rooms:
			ids.append(String(lv.rooms[ri].id).trim_suffix("~m"))
		assert_array(ids).is_equal(["ko_trail_oak", "ko_trail_hare", "ko_trail_duck"])
		# the other gates are ordinary trails
		assert_int((f.trails as Array).size()).is_greater_equal(2)

func test_levels_without_the_oak_rooms_have_no_oak_gate() -> void:
	var lib := LevelGen.prepare(JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/room_templates_bridge.json")))
	var lv := LevelGen.build(LevelGen.level_seed(42, 4), 4, lib, _t(), {})
	assert_int(LevelGen.oak_fork(lv)).is_equal(-1)

func test_oak_gate_replaces_only_its_own_trail_sign() -> void:
	var level := { "forks": [{ "room": 3, "oak": 1, "trails": [{}, {}, {}] }] }
	var infos: Array = [{ "type": "god", "god": "perun" }, { "type": "god", "god": "veles" }, { "type": "loot", "god": "" }]
	OakTrail.mark_gate(level, 0, infos)
	assert_str(String(infos[1].type)).is_equal("oak")
	assert_str(String(infos[1].god)).is_equal("")
	assert_str(String(infos[0].god)).is_equal("perun")
	assert_int(OakTrail.trail_of(level, 1)).is_equal(-1)

func test_needle_stage_only_moves_forward() -> void:
	assert_str(OakTrail.advance("", "chest")).is_equal("chest")
	assert_str(OakTrail.advance("hare", "chest")).is_equal("hare")
	assert_str(OakTrail.advance("duck", "egg")).is_equal("egg")
	assert_bool(OakTrail.reached("hare", "chest")).is_true()
	assert_bool(OakTrail.reached("", "chest")).is_false()

func test_needle_stage_carries_into_the_fight_for_all_five_values() -> void:
	var want := { "": "chest", "chest": "hare", "hare": "duck", "duck": "egg", "egg": "egg" }
	for v: String in want:
		var rs := RunState.new()
		rs.needle_stage = v
		var back := RunState.from_dict(JSON.parse_string(JSON.stringify(rs.to_dict())))
		assert_str(back.needle_stage).override_failure_message("stage %s" % v).is_equal(v)
		var boss: KoscheiBoss = auto_free(KoscheiBoss.new())
		boss.needle_stage = back.needle_stage
		assert_str(KoscheiBoss.quest_start(boss.needle_stage)).override_failure_message("stage %s" % v).is_equal(String(want[v]))

func test_with_the_egg_one_hit_breaks_the_needle() -> void:
	# the quest starts at the egg, and one hit on the egg gives the needle
	assert_str(KoscheiBoss.quest_start("egg")).is_equal("egg")
	assert_str(KoscheiBoss.next_stage("egg")).is_equal("needle")

func test_old_saves_without_the_field_start_at_the_chest() -> void:
	var back := RunState.from_dict({ "tier": 5 })
	assert_str(back.needle_stage).is_equal("")
	assert_str(KoscheiBoss.quest_start(back.needle_stage)).is_equal("chest")
