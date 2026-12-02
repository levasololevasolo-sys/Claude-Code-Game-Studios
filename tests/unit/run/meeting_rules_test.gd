## Дверь «Встреча» (redesign-plan У-11) and БС-5 freed Хозяева: door gate and
## placement, event pool and weighted draw, option cost, gamble resolve, deltas.
## Reads the shipped meetings.json for the data checks.
extends GdUnitTestSuite

const CFG := { "min_loc": 1, "min_runs": 1, "chance": 1.0, "freed_weight_mult": 3.0 }

func _tbl() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/meetings.json"))

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func test_door_needs_a_run_done_and_once_per_location() -> void:
	assert_bool(MeetingRules.door_ok(0, 1, [], CFG)).is_false()
	assert_bool(MeetingRules.door_ok(1, 1, [], CFG)).is_true()
	assert_bool(MeetingRules.door_ok(1, 1, [1], CFG)).is_false()
	assert_bool(MeetingRules.door_ok(1, 0, [], CFG)).is_false()

func test_place_keeps_god_forge_and_crossroads_doors() -> void:
	var doors: Array[Dictionary] = [{ "type": "god", "god": "perun" }, { "type": "loot", "god": "" }, { "type": "crossroads", "god": "nedolya" }]
	assert_bool(MeetingRules.place(doors, _rng(1), CFG)).is_true()
	assert_str(String(doors[0].type)).is_equal("god")
	assert_str(String(doors[1].type)).is_equal(MeetingRules.TYPE)
	assert_str(String(doors[2].type)).is_equal("crossroads")
	var only: Array[Dictionary] = [{ "type": "god", "god": "perun" }, { "type": "svarog", "god": "svarog" }]
	assert_bool(MeetingRules.place(only, _rng(1), CFG)).is_false()
	var none: Array[Dictionary] = [{ "type": "loot", "god": "" }]
	assert_bool(MeetingRules.place(none, _rng(1), { "chance": 0.0 })).is_false()

func test_freed_flags_round_trip() -> void:
	var flags := { MeetingRules.freed_flag("likho"): true, MeetingRules.freed_flag("kikimora"): true, "hero_named": true }
	assert_array(MeetingRules.freed_ids(flags)).is_equal(["kikimora", "likho"])

func test_pool_filters_tier_freed_and_met() -> void:
	var t := _tbl()
	var p1 := MeetingRules.pool(t, 1, [], [])
	assert_bool("kikimora_healer" in p1).is_false()
	assert_bool("kurgan" in p1).is_false()
	assert_bool("ofenya" in p1).is_true()
	assert_bool("kikimora_healer" in MeetingRules.pool(t, 1, ["kikimora"], [])).is_true()
	assert_bool("kikimora_healer" in MeetingRules.pool(t, 2, ["kikimora"], [])).is_false()
	assert_bool("likho_deal" in MeetingRules.pool(t, 2, ["likho"], [])).is_true()
	assert_bool("ofenya" in MeetingRules.pool(t, 1, [], ["ofenya"])).is_false()

func test_at_least_eight_events_each_with_a_choice_and_consequence() -> void:
	var ev: Dictionary = _tbl().events
	var plain := 0
	for id: String in ev:
		var e: Dictionary = ev[id]
		if String(e.get("needs_freed", "")) == "":
			plain += 1
		var opts: Array = e.options
		assert_int(opts.size()).is_greater_equal(2)
		var acted := false
		for o: Dictionary in opts:
			assert_str(String(o.label)).is_not_empty()
			acted = acted or not (o.effects as Array).is_empty()
		assert_bool(acted).override_failure_message(id).is_true()
	assert_int(plain).is_greater_equal(8)

func test_pick_is_deterministic_and_inside_the_pool() -> void:
	var t := _tbl()
	var a := MeetingRules.pick(_rng(7), t, 2, [], [])
	assert_str(a).is_equal(MeetingRules.pick(_rng(7), t, 2, [], []))
	assert_bool(a in MeetingRules.pool(t, 2, [], [])).is_true()
	assert_str(MeetingRules.pick(_rng(7), { "events": {} }, 1, [], [])).is_equal("")

func test_freed_event_weight_is_multiplied() -> void:
	assert_float(MeetingRules.weight({ "weight": 10, "needs_freed": "likho" }, CFG)).is_equal(30.0)
	assert_float(MeetingRules.weight({ "weight": 10 }, CFG)).is_equal(10.0)

func test_cost_gate_and_cost_paid_in_resolve() -> void:
	var opt := { "cost": { "embers": 40 }, "effects": [{ "t": "arms" }], "out": "x" }
	assert_bool(MeetingRules.affordable(opt, 39)).is_false()
	assert_bool(MeetingRules.affordable(opt, 40)).is_true()
	var r := MeetingRules.resolve(opt, 0.5)
	assert_int(int(r.effects[0].n)).is_equal(-40)
	assert_str(String(r.text)).is_equal("x")

func test_gamble_takes_win_under_chance_and_lose_over_it() -> void:
	var opt := { "effects": [{ "t": "gamble", "chance": 0.6, "win": [{ "t": "embers", "n": 50 }], "win_text": "w", "lose": [{ "t": "hp", "frac": -0.2 }], "lose_text": "l" }] }
	var w := MeetingRules.resolve(opt, 0.59)
	assert_str(String(w.text)).is_equal("w")
	assert_str(String(w.effects[0].t)).is_equal("embers")
	var l := MeetingRules.resolve(opt, 0.6)
	assert_str(String(l.text)).is_equal("l")
	assert_str(String(l.effects[0].t)).is_equal("hp")

func test_deltas_sum_and_keep_hp_between_one_and_max() -> void:
	var d := MeetingRules.deltas([{ "t": "hp", "frac": 0.5 }, { "t": "embers", "n": 30 }, { "t": "res", "n": 2 }, { "t": "charge", "n": 40 }, { "t": "curse" }], 80.0, 100.0)
	assert_float(float(d.hp)).is_equal(20.0)
	assert_int(int(d.embers)).is_equal(30)
	assert_int(int(d.res)).is_equal(2)
	assert_float(float(d.charge)).is_equal(40.0)
	assert_array(d.actions).is_equal(["curse"])
	var hurt := MeetingRules.deltas([{ "t": "hp", "frac": -0.2 }], 10.0, 100.0)
	assert_float(float(hurt.hp)).is_equal(-9.0)
	assert_int(MeetingRules.embers_after(10, -40)).is_equal(0)

func test_morena_comes_to_the_yard_only_when_freed() -> void:
	var m := MetaState.new()
	var row := { "id": "morena", "needs": "freed:morena" }
	assert_bool(Base.station_open(row, m)).is_false()
	m.story.flags[MeetingRules.freed_flag("morena")] = true
	assert_bool(Base.station_open(row, m)).is_true()
