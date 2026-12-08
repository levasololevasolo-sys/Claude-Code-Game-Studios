## Маршрут (TZ GD-01 + LD-4, src/run/run_route.gd): content of a tier follows
## RunState.route, difficulty follows the tier; the route survives the haven
## save; doors, unlock, mini-boss by land, encounters by land, boss hp scaling.
extends GdUnitTestSuite

const SWAPPED: Array = ["1", "3", "2", "4", "5"]

func after_test() -> void:
	RunRoute.active = []

func _run(route: Array, tier: int) -> RunState:
	var r := RunState.new()
	r.route = route.duplicate()
	r.tier = tier
	r.stage = "haven"
	return r

func test_key_in_linear_and_swapped_maps_tier_to_location() -> void:
	assert_str(RunRoute.key_in([], 2)).is_equal("2")
	assert_str(RunRoute.key_in(SWAPPED, 2)).is_equal("3")
	assert_str(RunRoute.key_in(SWAPPED, 3)).is_equal("2")
	assert_str(RunRoute.key_in(SWAPPED, 4)).is_equal("4")
	assert_str(RunRoute.key_in([1.0, 3.0, 2.0], 2)).is_equal("3")  # numbers read back from JSON

func test_swapped_route_tier2_takes_frost_content() -> void:
	var r := _run(SWAPPED, 2)
	RunRoute.bind(r)
	var row := RunRoute.loc_row(r)
	var frost: Dictionary = Tune.table("locations")["3"]
	assert_str(String(row.land)).is_equal("frost")
	assert_str(String(row.time)).is_equal(String(frost.time))  # frost's own time of day, not the tier's
	assert_array(EnemyRoster.for_tier(2, Tune.table("locations"), Tune.data, 0).roster).is_equal(frost.roster)
	assert_str(EnemyRoster.land_of(2, Tune.table("locations"))).is_equal("frost")
	assert_str(RunRoute.row(3).get("land", "")).is_equal("forest")

func test_swapped_route_keeps_tier2_enemy_hp() -> void:
	RunRoute.bind(_run(SWAPPED, 2))
	var e: Enemy = auto_free(EnemyRoster.make("wolf"))
	e.tier = 2
	e.setup()
	var base := float((Tune.table("enemies")["wolf"] as Dictionary).hp)
	assert_float(e.hp_base).is_equal_approx(base * Enemy.tier_mult(2, Tune.f("tier_hp")), 0.01)

func test_route_survives_save_round_trip_through_json() -> void:
	var r := _run(SWAPPED, 2)
	var back: Dictionary = JSON.parse_string(JSON.stringify(r.to_dict()))
	var r2 := RunState.from_dict(back)
	assert_array(r2.route).is_equal(SWAPPED)
	assert_str(RunRoute.key_in(r2.route, 2)).is_equal("3")

func test_old_save_without_route_loads_linear() -> void:
	var r := RunState.from_dict({ "run_seed": 7, "tier": 3 })
	assert_array(r.route).is_empty()
	assert_str(RunRoute.key_in(r.route, 3)).is_equal("3")

func test_pick_frost_at_tier2_moves_forest_to_tier3() -> void:
	assert_array(RunRoute.pick([], 2, "3", Tune.data)).is_equal(SWAPPED)
	assert_array(RunRoute.pick([], 2, "2", Tune.data)).is_equal(["1", "2", "3", "4", "5"])
	assert_array(RunRoute.pick(SWAPPED, 3, "2", Tune.data)).is_equal(SWAPPED)

func test_next_options_two_after_l1_one_after_l2() -> void:
	assert_array(RunRoute.next_options([], 1, true, Tune.data)).is_equal(["2", "3"])
	assert_array(RunRoute.next_options([], 1, false, Tune.data)).is_equal(["2"])
	assert_array(RunRoute.next_options(SWAPPED, 2, true, Tune.data)).is_equal(["2"])
	assert_array(RunRoute.next_options(SWAPPED, 3, true, Tune.data)).is_equal(["4"])

func test_unlocked_needs_runs_and_a_boss() -> void:
	var t := { "route_from_runs": 2, "route_min_bosses": 1 }
	assert_bool(RunRoute.unlocked(0, 0, t)).is_false()
	assert_bool(RunRoute.unlocked(1, 1, t)).is_false()
	assert_bool(RunRoute.unlocked(2, 0, t)).is_false()
	assert_bool(RunRoute.unlocked(2, 1, t)).is_true()

func test_boss_hp_scales_off_home_tier() -> void:
	# GD-01 §5: Морена on Л2 takes x0.75, Лихо on Л3 x1.25 (hp read from bosses.json)
	assert_float(RunRoute.boss_k(3, 2, 0.25)).is_equal_approx(0.75, 0.0001)
	assert_float(RunRoute.boss_k(2, 3, 0.25)).is_equal_approx(1.25, 0.0001)
	assert_float(RunRoute.boss_k(0, 3, 0.25)).is_equal(1.0)
	RunRoute.bind(_run(SWAPPED, 2))
	var b: LairBoss = auto_free(LairBoss.new())
	b.stats = (Tune.table("bosses")["morena"] as Dictionary).duplicate(true)
	b.tier = 2
	b.max_hp = float(b.stats.hp)
	var morena_hp := float(b.stats.hp)
	b._route_scale()
	# route pass 2026-11-30: the factor is tuning boss_route_k (0.15 after the sim)
	var k := Tune.f("boss_route_k")
	assert_float(b.max_hp).is_equal_approx(morena_hp * (1.0 - k), 0.01)
	var morena_dmg := float((Tune.table("bosses")["morena"] as Dictionary).dmg)
	assert_float(float(b.stats.dmg)).is_equal_approx(morena_dmg * 0.9, 0.001)
	var l: LairBoss = auto_free(LairBoss.new())
	l.stats = (Tune.table("bosses")["likho"] as Dictionary).duplicate(true)
	l.tier = 3
	l.max_hp = float(l.stats.hp)
	var likho_hp := float(l.stats.hp)
	l._route_scale()
	assert_float(l.max_hp).is_equal_approx(likho_hp * (1.0 + k), 0.01)

func test_boss_off_home_on_linear_route_is_unchanged() -> void:
	# a check or test that spawns Морена at tier 1 on a linear route: no scaling
	var m: LairBoss = auto_free(LairBoss.new())
	m.stats = (Tune.table("bosses")["morena"] as Dictionary).duplicate(true)
	m.tier = 1
	m.max_hp = float(m.stats.hp)
	m._route_scale()
	assert_float(m.max_hp).is_equal(float(m.stats.hp))

func test_boss_at_home_tier_is_unchanged() -> void:
	RunRoute.bind(_run(SWAPPED, 2))
	var b: LairBoss = auto_free(LairBoss.new())
	b.stats = (Tune.table("bosses")["likho"] as Dictionary).duplicate(true)
	b.tier = 2
	b.max_hp = float(b.stats.hp)
	b._route_scale()
	assert_float(b.max_hp).is_equal(float(b.stats.hp))

func test_every_location_boss_has_home_tier() -> void:
	var bosses := Tune.table("bosses")
	for id: String in ["kikimora", "likho", "yaga", "morena", "gorynych", "koschei"]:
		assert_int(int((bosses[id] as Dictionary).get("home_tier", 0))).is_greater(0)

func test_mini_boss_follows_land_not_tier() -> void:
	var tbl := Tune.table(MiniBossRules.TABLE)
	assert_str(MiniBossRules.id_for_land(tbl, "forest")).is_equal("leshy")
	assert_str(MiniBossRules.id_for_land(tbl, "frost")).is_equal("metelitsa")
	assert_str(MiniBossRules.id_here(tbl, 2, "frost")).is_equal("metelitsa")
	assert_str(MiniBossRules.id_here(tbl, 2, "")).is_equal("leshy")
	assert_bool(MiniBossRules.door_ok(tbl, 2, [], "frost")).is_true()
	assert_bool(MiniBossRules.door_ok(tbl, 2, [2], "frost")).is_false()

func test_encounter_loc_matches_land() -> void:
	var enc := { "list": [{ "id": "a", "loc": ["frost"], "stages": ["zaslon"] }, { "id": "b", "loc": [], "stages": ["zaslon"] }] }
	var at_frost := EncounterRunner.candidates(enc, 2, "zaslon", "frost").map(func(r: Dictionary) -> String: return String(r.id))
	var at_forest := EncounterRunner.candidates(enc, 2, "zaslon", "forest").map(func(r: Dictionary) -> String: return String(r.id))
	assert_array(at_frost).is_equal(["a", "b"])
	assert_array(at_forest).is_equal(["b"])

func test_route_door_names_boss_resource_and_three_kinds() -> void:
	var d := RunDirector.route_door("3", Tune.table("locations"), {}, Tune.table("enemies"))
	assert_str(String(d.loc)).is_equal("3")
	assert_str(String(d.arg)).is_equal("Царство Морены")
	assert_array(d.lines).is_equal(["Хозяин: Морена", "Добыча: иней-камень"])
	assert_int((d.icons as Array).size()).is_equal(int(Tune.f("route_door_icons")))

func test_last_built_follows_route() -> void:
	RunRoute.bind(_run(SWAPPED, 2))
	assert_bool(RunDirector.last_built(2)).is_false()
	assert_bool(RunDirector.last_built(5)).is_true()
