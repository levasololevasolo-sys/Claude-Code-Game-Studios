## Приметы (redesign plan У-8) and событие биома (А-10): Omens and
## BiomeEventRules pure rules and their data (omens.json, biome_events.json).
extends GdUnitTestSuite

const EV: Dictionary = { "id": "fog_wave", "quiet": [10.0, 20.0], "warn": 2.0, "active": 5.0 }

static func _json(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % n))

func test_omen_table_has_ten_to_twelve_omens_without_kupala() -> void:
	var omens: Array = _json("omens").omens
	assert_int(omens.size()).is_between(10, 12)
	for o: Dictionary in omens:
		assert_str(String(o.name)).is_not_empty()
		assert_str(String(o.line)).is_not_empty()
		assert_bool(String(o.name).contains("Купал")).is_false()

func test_omen_pick_is_deterministic_and_respects_tiers() -> void:
	var tbl := _json("omens")
	for s in 60:
		var tier := 1 + s % 5
		var a := Omens.pick(tbl, 1000 + s, tier)
		assert_str(str(a)).is_equal(str(Omens.pick(tbl, 1000 + s, tier)))
		if not a.is_empty():
			assert_bool(Omens.in_tier(a, tier)).is_true()

func test_omen_pick_gives_variety_and_some_quiet_days() -> void:
	var tbl := _json("omens")
	var ids := {}
	var quiet := 0
	for s in 200:
		var o := Omens.pick(tbl, s, 1)
		if o.is_empty():
			quiet += 1
		else:
			ids[String(o.id)] = true
	assert_int(ids.size()).is_greater_equal(7)
	assert_int(quiet).is_between(10, 60)

func test_omen_without_rows_or_all_none_is_quiet() -> void:
	assert_dict(Omens.pick({ "omens": [] }, 5, 1)).is_empty()
	assert_dict(Omens.pick({ "none_chance": 1.0, "omens": [{ "id": "x", "name": "X", "line": "" }] }, 5, 1)).is_empty()

func test_omen_effect_getters_default_to_identity() -> void:
	var o := { "mut_w": { "flooded": 4.0 }, "dark_add": 0.1, "hint_all": true }
	assert_float(Omens.mut_w(o, "flooded")).is_equal(4.0)
	assert_float(Omens.mut_w(o, "dark")).is_equal(1.0)
	assert_float(Omens.num(o, "dark_add", 0.0)).is_equal(0.1)
	assert_float(Omens.num({}, "enemy_hp", 1.0)).is_equal(1.0)
	assert_bool(Omens.flag(o, "hint_all")).is_true()
	assert_bool(Omens.flag({}, "cursed_force")).is_false()
	assert_str(Omens.banner({})).is_empty()
	assert_str(Omens.banner({ "name": "Марево", "line": "Воздух дрожит." })).is_equal("Примета: Марево\nВоздух дрожит.")

func test_event_cycle_goes_quiet_warn_active_quiet() -> void:
	var st := BiomeEventRules.start(EV, 1.0, 0.0)
	assert_str(String(st.state)).is_equal("quiet")
	assert_float(float(st.quiet_t)).is_equal(10.0)
	BiomeEventRules.step(EV, st, 9.9, 0.5)
	assert_str(String(st.state)).is_equal("quiet")
	BiomeEventRules.step(EV, st, 0.2, 0.5)
	assert_str(String(st.state)).is_equal("warn")
	BiomeEventRules.step(EV, st, 2.0, 0.5)
	assert_str(String(st.state)).is_equal("active")
	BiomeEventRules.step(EV, st, 5.0, 0.5)
	assert_str(String(st.state)).is_equal("quiet")
	assert_float(float(st.quiet_t)).is_equal(15.0)
	assert_float(float(st.t)).is_equal(0.0)

func test_event_mult_scales_quiet_and_zero_turns_the_event_off() -> void:
	assert_float(BiomeEventRules.quiet_time(EV, 0.5, 1.0)).is_equal(10.0)
	assert_float(BiomeEventRules.quiet_time(EV, 0.0, 0.5)).is_equal(INF)
	assert_float(BiomeEventRules.quiet_time({}, 1.0, 0.5)).is_equal(INF)
	var st := BiomeEventRules.start(EV, 0.0, 0.5)
	for i in 100:
		BiomeEventRules.step(EV, st, 1.0, 0.5)
	assert_str(String(st.state)).is_equal("quiet")

func test_event_strength_is_zero_in_quiet_and_full_mid_active() -> void:
	assert_float(BiomeEventRules.strength(EV, { "state": "quiet", "t": 3.0 })).is_equal(0.0)
	assert_float(BiomeEventRules.strength(EV, { "state": "warn", "t": 1.0 })).is_equal(0.25)
	assert_float(BiomeEventRules.strength(EV, { "state": "active", "t": 2.0 })).is_equal(1.0)
	assert_float(BiomeEventRules.strength(EV, { "state": "active", "t": 5.0 })).is_equal(0.0)

func test_every_location_has_a_biome_event_with_a_valid_cycle() -> void:
	var tbl := _json("biome_events")
	var ids := {}
	for tier in range(1, 6):
		var ev := BiomeEventRules.row(tbl, tier)
		assert_dict(ev).is_not_empty()
		ids[String(ev.id)] = true
		assert_float(float(ev.warn)).is_greater(0.0)
		assert_float(float(ev.active)).is_greater(0.0)
		assert_float(float((ev.quiet as Array)[0])).is_less_equal(float((ev.quiet as Array)[1]))
	assert_int(ids.size()).is_equal(5)
