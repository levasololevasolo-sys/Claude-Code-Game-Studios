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
