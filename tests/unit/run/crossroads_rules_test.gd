## Перекрёсток (redesign-plan С-9, СВ-6 «Чёрная нить»): door placement, HP
## price, the curse countdown and gift, mod combining, Купальская ночь data.
## Reads the shipped crossroads.json for the data checks.
extends GdUnitTestSuite

const CFG := { "min_loc": 2, "chance": 1.0, "hp_cost": 0.15, "rooms": 3 }

func _tbl() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/crossroads.json"))

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func test_door_only_from_location_two_once_and_not_first_run() -> void:
	assert_bool(CrossroadsRules.door_ok(true, 1, [], {}, CFG)).is_false()
	assert_bool(CrossroadsRules.door_ok(true, 2, [], {}, CFG)).is_true()
	assert_bool(CrossroadsRules.door_ok(true, 2, [2], {}, CFG)).is_false()
	assert_bool(CrossroadsRules.door_ok(false, 3, [], {}, CFG)).is_false()
	assert_bool(CrossroadsRules.door_ok(true, 3, [], { "id": "x", "left": 2 }, CFG)).is_false()

func test_place_replaces_a_non_god_door_and_keeps_gods() -> void:
	var doors: Array[Dictionary] = [{ "type": "god", "god": "perun" }, { "type": "loot", "god": "" }]
	assert_bool(CrossroadsRules.place(doors, _rng(1), CFG)).is_true()
	assert_str(String(doors[0].type)).is_equal("god")
	assert_str(String(doors[1].type)).is_equal(CrossroadsRules.TYPE)

func test_place_never_when_only_gods_or_chance_zero() -> void:
	var gods: Array[Dictionary] = [{ "type": "god", "god": "perun" }, { "type": "svarog", "god": "svarog" }]
	assert_bool(CrossroadsRules.place(gods, _rng(1), CFG)).is_false()
	var doors: Array[Dictionary] = [{ "type": "loot", "god": "" }]
	assert_bool(CrossroadsRules.place(doors, _rng(1), { "chance": 0.0 })).is_false()
	assert_str(String(doors[0].type)).is_equal("loot")

func test_door_rules_fork_shows_crossroads_only_when_ctx_allows() -> void:
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	var ctx := { "god_time": false, "gods": ["perun"], "types": ["loot", "heal", "arms"], "can_surica": false }
	var f := DoorRules.make_fork(_rng(3), ctx, t)
	assert_bool(f.any(func(d: Dictionary) -> bool: return d.type == CrossroadsRules.TYPE)).is_false()
	ctx["crossroads"] = CFG
	f = DoorRules.make_fork(_rng(3), ctx, t)
	assert_bool(f.any(func(d: Dictionary) -> bool: return d.type == CrossroadsRules.TYPE)).is_true()

func test_hp_cost_never_kills() -> void:
	assert_float(CrossroadsRules.hp_cost(100.0, 100.0, CFG)).is_equal(15.0)
	assert_float(CrossroadsRules.hp_cost(10.0, 100.0, CFG)).is_equal(9.0)
	assert_float(CrossroadsRules.hp_cost(1.0, 100.0, CFG)).is_equal(0.0)

func test_curse_lasts_three_fights_then_gives_its_gift() -> void:
	var c := CrossroadsRules.start_curse("kupala_night", CFG)
	assert_str(CrossroadsRules.tick(c)).is_equal("")
	assert_str(CrossroadsRules.tick(c)).is_equal("")
	assert_str(CrossroadsRules.tick(c)).is_equal("kupala_night")
	assert_bool(c.is_empty()).is_true()
	assert_str(CrossroadsRules.tick(c)).is_equal("")

func test_combine_multiplies_mults_adds_rest_and_replaces_spill() -> void:
	var m := CrossroadsRules.combine([{ "glow_mult": 2.0, "c_cap_add": 50, "over_spill": 0 }, { "glow_mult": 1.5, "c_cap_add": 25, "over_spill": 10 }])
	assert_float(float(m.glow_mult)).is_equal_approx(3.0, 0.0001)
	assert_float(float(m.c_cap_add)).is_equal(75.0)
	assert_float(float(m.over_spill)).is_equal(10.0)
	assert_float(CrossroadsRules.mod({}, "embers_mult")).is_equal(1.0)
	assert_float(CrossroadsRules.mod({}, "c_cap_add")).is_equal(0.0)

func test_kupala_night_has_the_planned_numbers() -> void:
	var m: Dictionary = (_tbl().curses.kupala_night as Dictionary).mods
	assert_float(float(m.light_base_mult)).is_equal_approx(0.3, 0.0001)
	assert_float(float(m.over_spill)).is_equal(0.0)
	assert_float(float(m.c_cap_add)).is_equal(50.0)
	assert_float(float(m.glow_mult)).is_equal(2.0)
	assert_float(float(m.fern_chance)).is_equal_approx(0.08, 0.0001)
	assert_int(CrossroadsRules.nav_twins(m)).is_equal(1)
	assert_float(CrossroadsRules.nav_kill_charge(m, 10.0)).is_equal(10.0)

func test_every_curse_has_a_gift_and_at_least_four_curses() -> void:
	var tbl := _tbl()
	var ids := CrossroadsRules.curse_ids(tbl)
	assert_int(ids.size()).is_greater_equal(4)
	for id in ids:
		var row: Dictionary = tbl.curses[id]
		assert_bool((row.get("mods", {}) as Dictionary).is_empty()).override_failure_message(id).is_false()
		assert_bool(((row.get("gift", {}) as Dictionary).get("mods", {}) as Dictionary).is_empty()).override_failure_message(id).is_false()

func test_active_mods_join_curse_and_gifts() -> void:
	var tbl := _tbl()
	var m := CrossroadsRules.active_mods({ "id": "kupala_night", "left": 2 }, ["kupala_night"], tbl)
	assert_float(float(m.c_cap_add)).is_equal(75.0)
	assert_bool(CrossroadsRules.active_mods({}, [], tbl).is_empty()).is_true()

func test_fern_drops_by_roll_once() -> void:
	var m := { "fern_chance": 0.08 }
	assert_bool(CrossroadsRules.fern_drops(m, 0.05, false)).is_true()
	assert_bool(CrossroadsRules.fern_drops(m, 0.5, false)).is_false()
	assert_bool(CrossroadsRules.fern_drops(m, 0.01, true)).is_false()
	assert_bool(CrossroadsRules.fern_drops({}, 0.0, false)).is_false()

func test_amulet_reads_the_mods() -> void:
	var tune := { "charge_ready": 100.0, "c_cap": 150.0, "over_spill": 30.0, "over_gain": 0.5, "charge_per_hit": 10.0,
		"light_base": 360.0, "light_gain": 200.0, "threat_reach": 256.0, "over_glow": 60.0 }
	var a := Amulet.make("ring", tune, { "name": "Коло" })
	a.set_mods({ "c_cap_add": 50.0, "over_spill": 0.0, "light_base_mult": 0.3, "charge_mult": 0.5 })
	assert_float(a.cap).is_equal(200.0)
	a.charge = 180.0
	a.on_health_damage()
	assert_float(a.charge).is_equal(100.0)
	a.charge = 0.0
	a.add_hit(1.0)
	assert_float(a.charge).is_equal(5.0)
	assert_float(a.light_radius()).is_less(AmuletRules.light_radius(5.0, tune))
	a.set_mods({})
	assert_float(a.cap).is_equal(150.0)

## Balance fix 2026-11-29: a gift lasts to the end of its location by default.
func test_gifts_end_with_the_location_unless_scope_run() -> void:
	var gifts: Array = ["hungry_share", "thin_thread"]
	assert_array(CrossroadsRules.gifts_after_location(gifts, { "gift_scope": "location" })).is_empty()
	assert_array(CrossroadsRules.gifts_after_location(gifts, {})).is_empty()
	assert_array(CrossroadsRules.gifts_after_location(gifts, { "gift_scope": "run" })).is_equal(gifts)
	assert_str(String(CrossroadsRules.door_cfg(_tbl()).get("gift_scope", ""))).is_equal("location")
