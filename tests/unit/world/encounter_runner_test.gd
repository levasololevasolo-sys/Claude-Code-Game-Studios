## Встречи-задачи (redesign plan У-2; src/world/encounter_runner.gd,
## encounters.json): every encounter ends inside its time with an outcome, a
## player who fights wins, one who idles fails, the чур drains under attackers,
## the nest broods until broken, transitions follow the table, and no wave is
## empty, unknown or over its share of the threat budget.
extends GdUnitTestSuite

const DT: float = 0.1

static func _json(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % n))

## Plays `r` to the end: every spawned wave dies `kill_s` s after it came
## (kill_s < 0 = never), `attackers` stand at the чур, the nest breaks at
## `nest_at` s. Returns {state, t, waves, broods}.
static func _play(r: EncounterRunner, kill_s: float, attackers: int, nest_at: float) -> Dictionary:
	r.start()
	var deaths: Array[float] = []
	var broods := 0
	var waves := 0
	var guard := 0
	while not r.done() and guard < 5000:
		guard += 1
		var alive := 0
		for d in deaths:
			if kill_s < 0.0 or r.t < d:
				alive += 1
		for ev: Dictionary in r.tick(DT, { "alive": alive, "attackers": attackers if alive > 0 else 0, "nest_broken": nest_at >= 0.0 and r.t >= nest_at }):
			if ev.ev == "spawn" or ev.ev == "brood":
				deaths.append(r.t + kill_s)
				if ev.ev == "spawn":
					waves += 1
				else:
					broods += 1
	return { "state": r.state, "t": r.t, "waves": waves, "broods": broods }

func _enc() -> Dictionary:
	return _json("encounters")

func test_transition_table_allows_only_forward_moves() -> void:
	assert_bool(EncounterRunner.can_go("idle", "active")).is_true()
	assert_bool(EncounterRunner.can_go("active", "won")).is_true()
	assert_bool(EncounterRunner.can_go("won", "active")).is_false()
	assert_bool(EncounterRunner.can_go("idle", "won")).is_false()
	var r := EncounterRunner.make(EncounterRunner.row(_enc(), "ambush_kapishche"), _enc().kinds)
	assert_bool(r.start()).is_true()
	assert_bool(r.start()).is_false()

func test_every_encounter_a_fighting_player_wins_in_time() -> void:
	var enc := _enc()
	for row: Dictionary in enc.list:
		var r := EncounterRunner.make(row, enc.kinds)
		var res := _play(r, 6.0, 1, 20.0)
		assert_str(String(res.state)).override_failure_message("%s %s" % [row.id, res]).is_equal("won")
		assert_float(float(res.t)).is_less_equal(float(r.kind_row.time_max))

func test_every_encounter_an_idle_player_fails_by_time_max() -> void:
	var enc := _enc()
	for row: Dictionary in enc.list:
		var r := EncounterRunner.make(row, enc.kinds)
		if r.win_rule() == "survive":
			continue  # nobody at the чур and nothing dies: covered below
		var res := _play(r, -1.0, 0, -1.0)
		assert_str(String(res.state)).override_failure_message(String(row.id)).is_equal("failed")
		assert_float(float(res.t)).is_less_equal(float(r.kind_row.time_max) + DT * 2.0)

func test_ambush_sends_every_wave_one_after_another() -> void:
	var enc := _enc()
	var row := EncounterRunner.row(enc, "ambush_kapishche")
	var res := _play(EncounterRunner.make(row, enc.kinds), 5.0, 0, -1.0)
	assert_int(int(res.waves)).is_equal((row.waves as Array).size())

func test_chur_drains_under_attackers_and_holds_against_few() -> void:
	var enc := _enc()
	var row := EncounterRunner.row(enc, "chur_defend")
	var lost := EncounterRunner.make(row, enc.kinds)
	assert_str(String(_play(lost, -1.0, 5, -1.0).state)).is_equal("failed")
	assert_str(lost.why).is_equal("chur")
	var held := EncounterRunner.make(row, enc.kinds)
	var res := _play(held, 4.0, 1, -1.0)
	assert_str(String(res.state)).is_equal("won")
	assert_float(float(res.t)).is_equal_approx(float(held.kind_row.survive), DT * 1.5)
	assert_float(held.chur_hp).is_greater(0.0)

func test_nest_broods_until_broken() -> void:
	var enc := _enc()
	var row := EncounterRunner.row(enc, "nest_brood")
	var r := EncounterRunner.make(row, enc.kinds)
	var res := _play(r, 3.0, 0, 30.0)
	assert_str(String(res.state)).is_equal("won")
	assert_int(int(res.broods)).is_greater_equal(int(30.0 / float(r.kind_row.brood_t)) - 1)

func test_waves_are_never_empty_and_keep_the_threat_budget() -> void:
	var enc := _enc()
	var tune := _json("tuning")
	var table := Tune.resolve_bases(_json("enemies"))
	var locs := _json("locations")
	var recipes: Array = _json("packs").recipes
	var tc := ThreatBudget.config(_json("threat"))
	for tier in range(1, 6):
		var intro: Dictionary = (locs[str(tier)] as Dictionary).intro
		for k in [1, 2, 4]:
			for row: Dictionary in enc.list:
				var ws: Array = (row.waves as Array).duplicate()
				if row.has("brood"):
					ws.append(row.brood)
				for wi in ws.size():
					var rng := RandomNumberGenerator.new()
					rng.seed = tier * 1000 + k * 10 + wi
					var w := EncounterRunner.wave_kinds(rng, ws[wi], tier, k, 4, recipes, intro, table, tune, tc)
					var tag := "%s t%d k%d w%d %s" % [row.id, tier, k, wi, w]
					assert_int((w.kinds as Array).size()).override_failure_message(tag).is_greater(0)
					for kd: String in w.kinds:
						assert_bool(table.has(kd)).override_failure_message(tag).is_true()
						assert_bool(EnemyRoster.KINDS.has(EnemyRoster.base_of(kd, table))).override_failure_message(tag).is_true()
					if (w.kinds as Array).size() > 1:
						assert_float(float(w.spent)).override_failure_message(tag).is_less_equal(float(w.budget) + 0.001)
					assert_float(float(w.budget)).is_less_equal(ThreatBudget.budget(tier, k, 4, tc) + 0.001)

func test_candidates_follow_stage_and_tier() -> void:
	var enc := _enc()
	for row: Dictionary in EncounterRunner.candidates(enc, 1, "elite"):
		assert_bool((row.stages as Array).has("elite")).is_true()
	assert_int(EncounterRunner.candidates(enc, 1, "zaslon").size()).is_greater_equal(4)
	assert_array(EncounterRunner.candidates(enc, 1, "fork")).is_empty()
	var kinds := {}
	for row: Dictionary in enc.list:
		kinds[String(row.kind)] = true
		assert_bool((enc.kinds as Dictionary).has(String(row.kind))).is_true()
	assert_int(kinds.size()).is_greater_equal(4)

func test_socket_rect_matches_level_gen_cells() -> void:
	var room := { "x": 2, "y": 3, "w": 2, "h": 1 }
	var r := EncounterSite.socket_rect(room, "R0", 16, 9, 40.0)
	assert_vector(r.position).is_equal(Vector2((2 * 16 + 31) * 40.0, (3 * 9 + 4) * 40.0))
	assert_vector(r.size).is_equal(Vector2(40, 160))
	var tr := EncounterSite.socket_rect(room, "T1", 16, 9, 40.0)
	assert_vector(tr.position).is_equal(Vector2((2 * 16 + 16 + 6) * 40.0, 3 * 9 * 40.0))

# ------------------------------------------------ GD-08 / LD-6 encounters

## Local encounters of location id `loc` (rows whose loc lists it).
static func _local(enc: Dictionary, loc: int) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in enc.list:
		if (row.get("loc", []) as Array).has(EncounterRunner.land_of(loc)):
			out.append(String(row.id))
	return out

func test_candidates_of_each_location_hold_its_own_encounters_only() -> void:
	var enc := _enc()
	var want := { 1: [], 2: ["forest_bat_nest", "leshy_circle"], 3: ["frost_blizzard_ambush", "frost_bombard"],
		4: ["bridge_hold", "drake_nest"], 5: ["kladovaya", "statue_vigil"] }
	for loc: int in want:
		assert_array(_local(enc, loc)).override_failure_message("loc %d" % loc).contains_exactly_in_any_order(want[loc])
		var ids: Array[String] = []
		for stage: String in ["zaslon", "elite"]:
			for row: Dictionary in EncounterRunner.candidates(enc, loc, stage):
				ids.append(String(row.id))
				var locs: Array = row.get("loc", [])
				assert_bool(locs.is_empty() or locs.has(EncounterRunner.land_of(loc))) \
					.override_failure_message("%s in loc %d" % [row.id, loc]).is_true()
		for id: String in want[loc]:
			assert_bool(ids.has(id)).override_failure_message("%s missing in loc %d" % [id, loc]).is_true()
		# A route order that plays location `loc` at another tier still finds them.
		var at5: Array = EncounterRunner.candidates(enc, 5, "zaslon", EncounterRunner.land_of(loc)).map(func(r: Dictionary) -> String: return String(r.id))
		for id: String in want[loc]:
			if (EncounterRunner.row(enc, id).stages as Array).has("zaslon"):
				assert_bool(at5.has(id)).is_true()

func test_location_id_maps_the_linear_route() -> void:
	for tier in range(1, 6):
		assert_int(EncounterRunner.location_id(tier)).is_equal(tier)
		assert_int(EncounterRunner.land_id(EncounterRunner.land_of(tier))).is_equal(tier)

func test_generic_encounters_weigh_half_in_bridge_and_koschei() -> void:
	var enc := _enc()
	for loc in [4, 5]:
		for row: Dictionary in EncounterRunner.candidates(enc, loc, "zaslon"):
			if (row.get("loc", []) as Array).is_empty():
				assert_float(float(row.weight)).override_failure_message(String(row.id)).is_equal(0.5)
	for row: Dictionary in EncounterRunner.candidates(enc, 2, "zaslon"):
		assert_float(float(row.weight)).is_equal(float(EncounterRunner.row(enc, String(row.id)).weight))
	# The table rows themselves are not changed.
	assert_float(float(EncounterRunner.row(enc, "ambush_kapishche").weight)).is_equal(1.5)

func test_trail_chance_of_location_one_waits_for_three_runs() -> void:
	var enc := _enc()
	assert_array(enc.per_tier.trail_chance).is_equal([0.15, 0.35, 0.35, 0.5, 0.6])
	assert_float(float(EncounterRunner.for_runs(enc, 2).per_tier.trail_chance[0])).is_equal(0.0)
	assert_float(float(EncounterRunner.for_runs(enc, 2).per_tier.trail_chance[1])).is_equal(0.35)
	assert_float(float(EncounterRunner.for_runs(enc, 3).per_tier.trail_chance[0])).is_equal(0.15)
	assert_float(float(enc.per_tier.trail_chance[0])).is_equal(0.15)  # the table is not changed

func test_lamp_going_out_darkens_and_does_not_fail() -> void:
	var enc := _enc()
	var r := EncounterRunner.make(EncounterRunner.row(enc, "chur_lamp"), enc.kinds)
	assert_float(float(r.kind_row.light_r)).is_equal(260.0)
	assert_float(float(r.kind_row.out_dark)).is_equal(0.9)
	r.start()
	var outs := 0
	var guard := 0
	while not r.done() and guard < 1000:
		guard += 1
		for ev: Dictionary in r.tick(DT, { "alive": 3, "attackers": 6 }):
			if ev.ev == "lamp_out":
				outs += 1
	assert_int(outs).is_equal(1)
	assert_bool(r.lamp_out).is_true()
	assert_str(r.state).is_equal("won")
	assert_str(String(r.def.reward)).is_equal("rich")

func test_hunt_kill_wins_and_the_quarry_leaves_at_twenty_seconds() -> void:
	var enc := _enc()
	var row := EncounterRunner.row(enc, "hunt_runner")
	var r := EncounterRunner.make(row, enc.kinds)
	r.start()
	r.tick(DT, { "alive": 0, "quarry_dead": false })
	r.tick(DT, { "alive": 1, "quarry_dead": false })
	var ev := r.tick(DT, { "alive": 1, "quarry_dead": true })
	assert_str(r.state).is_equal("won")
	assert_int(ev.size()).is_equal(1)
	assert_str(String(row.reward)).is_equal("rich")
	var slow := EncounterRunner.make(row, enc.kinds)
	slow.start()
	var guard := 0
	while not slow.done() and guard < 1000:
		guard += 1
		slow.tick(DT, { "alive": 1, "quarry_dead": false })
	assert_str(slow.state).is_equal("failed")
	assert_str(slow.why).is_equal("fled")
	assert_float(slow.t).is_equal_approx(20.0, DT * 1.5)

func test_guard_fails_once_two_of_three_are_carried_off() -> void:
	var enc := _enc()
	var row := EncounterRunner.row(enc, "kladovaya")
	var r := EncounterRunner.make(row, enc.kinds)
	assert_int(int(r.kind_row.keep_min)).is_equal(2)
	assert_int(int(r.kind_row.items)).is_equal(3)
	assert_bool(bool(r.kind_row.lock)).is_true()
	assert_float(float(r.kind_row.time_max)).is_equal(45.0)
	r.start()
	r.tick(DT, { "alive": 3, "lost": 1 })
	assert_str(r.state).is_equal("active")
	r.tick(DT, { "alive": 3, "lost": 2 })
	assert_str(r.state).is_equal("failed")
	assert_str(r.why).is_equal("carried")
	# Carry progress grows only while an enemy stands at the клад.
	assert_float(EncounterRunner.carry_step(1.0, 2, 0.5)).is_equal(1.5)
	assert_float(EncounterRunner.carry_step(0.2, 0, 0.5)).is_equal(0.0)

func test_row_tune_overrides_its_kind_only() -> void:
	var enc := _enc()
	var drake := EncounterRunner.make(EncounterRunner.row(enc, "drake_nest"), enc.kinds)
	assert_int(int(drake.kind_row.nest_hits)).is_equal(10)
	assert_float(float(drake.kind_row.brood_t)).is_equal(6.0)
	var plain := EncounterRunner.make(EncounterRunner.row(enc, "nest_brood"), enc.kinds)
	assert_int(int(plain.kind_row.nest_hits)).is_equal(int(enc.kinds.nest.nest_hits))

func test_wave_kinds_draw_from_the_named_kinds_when_open() -> void:
	var tune := _json("tuning")
	var table := Tune.resolve_bases(_json("enemies"))
	var locs := _json("locations")
	var recipes: Array = _json("packs").recipes
	var tc := ThreatBudget.config(_json("threat"))
	var enc := _enc()
	var cases := { "kladovaya": [5, "vran"], "forest_bat_nest": [2, "bat"], "drake_nest": [4, "shulikun"], "bridge_hold": [4, "letavets"] }
	for id: String in cases:
		var row := EncounterRunner.row(enc, id)
		var ws: Array = (row.waves as Array).duplicate()
		if row.has("brood"):
			ws.append(row.brood)
		var wv: Dictionary = {}
		for w: Dictionary in ws:
			if w.has("kinds"):
				wv = w
		var tier: int = cases[id][0]
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var w := EncounterRunner.wave_kinds(rng, wv, tier, 4, 4, recipes, (locs[str(tier)] as Dictionary).intro, table, tune, tc)
		assert_array(w.kinds).override_failure_message("%s %s" % [id, w]).is_not_empty()
		for kd: String in w.kinds:
			assert_str(kd).is_equal(String(cases[id][1]))
	var hunt := EncounterRunner.row(enc, "hunt_runner")
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 3
	var hw := EncounterRunner.wave_kinds(rng2, hunt.waves[0], 3, 3, 4, recipes, (locs["3"] as Dictionary).intro, table, tune, tc)
	assert_int((hw.kinds as Array).size()).is_equal(1)
	assert_array(hw.elites).is_equal([0])

func test_guard_item_spots_spread_over_the_marks() -> void:
	var marks := [Vector2i(10, 5), Vector2i(2, 5), Vector2i(6, 5), Vector2i(8, 4), Vector2i(4, 5)]
	assert_array(EncounterSite.item_spots(marks, 3)).is_equal([Vector2(2, 5), Vector2(6, 5), Vector2(10, 5)])
	assert_array(EncounterSite.item_spots([], 3)).is_empty()
	assert_int(EncounterSite.item_spots([Vector2i(1, 1)], 3).size()).is_equal(1)
