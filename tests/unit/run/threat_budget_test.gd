## Бюджет угрозы на комнату (redesign plan БЛ-1): ThreatBudget formula, cap and fit.
extends GdUnitTestSuite

func _cfg() -> Dictionary:
	return ThreatBudget.config({
		"B0": 7.0, "L": 1.35, "rho": 0.08, "sigma": 1.25, "rooms_per_loc": 6,
		"novice_start": 0.6, "novice_runs": 4, "min_pack": 1, "trap_floor": 0.5,
		"elite_mult": 1.75, "default_enemy": 1.0,
		"enemy": { "shishiga": 0.5, "sentry": 1.5, "crawler": 1.0 },
		"trap": { "thorns": 0.5, "spikes": 0.75 } })

func test_novice_is_point_six_in_the_first_run_and_one_by_the_fifth() -> void:
	var c := _cfg()
	assert_float(ThreatBudget.novice(0, c)).is_equal_approx(0.6, 0.0001)
	assert_float(ThreatBudget.novice(2, c)).is_equal_approx(0.8, 0.0001)
	assert_float(ThreatBudget.novice(4, c)).is_equal_approx(1.0, 0.0001)
	assert_float(ThreatBudget.novice(40, c)).is_equal_approx(1.0, 0.0001)

func test_formula_matches_the_plan() -> void:
	var c := _cfg()
	# B(2,3) = 7 · 1.35 · (1 + 0.08·2) = 10.962 (no cap binds here)
	assert_float(ThreatBudget.budget(2, 3, 4, c)).is_equal_approx(10.962, 0.001)
	assert_float(ThreatBudget.budget(1, 1, 0, c)).is_equal_approx(4.2, 0.001)

func test_jump_never_exceeds_sigma_along_the_run() -> void:
	var c := _cfg()
	c.L = 2.0  # a steep curve, so the cap must bind at the location boundary
	var prev := -1.0
	for l in range(1, 6):
		for k in range(1, 7):
			var b := ThreatBudget.budget(l, k, 4, c)
			if prev > 0.0:
				assert_float(b / prev).is_less_equal(1.25 + 0.0001)
			prev = b

func test_reskin_takes_its_base_threat_and_elites_cost_more() -> void:
	var c := _cfg()
	var table := { "anchutka": { "base": "shishiga" } }
	assert_float(ThreatBudget.enemy_threat("anchutka", false, table, c)).is_equal(0.5)
	assert_float(ThreatBudget.enemy_threat("unknown", false, table, c)).is_equal(1.0)
	assert_float(ThreatBudget.enemy_threat("sentry", true, table, c)).is_equal_approx(2.625, 0.0001)

func test_traps_spend_the_budget_down_to_the_floor() -> void:
	var c := _cfg()
	assert_float(ThreatBudget.traps_threat(["thorns", "spikes", "log"], c)).is_equal(1.25)
	assert_float(ThreatBudget.after_traps(6.0, 1.25, c)).is_equal(4.75)
	assert_float(ThreatBudget.after_traps(4.0, 9.0, c)).is_equal(2.0)

func test_first_pack_keeps_one_member_even_over_budget() -> void:
	var c := _cfg()
	var f := ThreatBudget.fit(["sentry", "sentry"], [], 0.5, true, {}, c)
	assert_int(int(f.n)).is_equal(1)
	var g := ThreatBudget.fit(["sentry", "sentry"], [], 0.5, false, {}, c)
	assert_int(int(g.n)).is_equal(0)

## 100 seeds of real swamp packs (sized by level.room_mobs): every room's packs stay inside its budget
## (but the first member of the first pack), in the first run and the fifth.
func test_hundred_seeds_rooms_stay_inside_the_budget() -> void:
	var c := ThreatBudget.config()
	var table := Tune.table("enemies")
	var ros := EnemyRoster.for_tier(1, Tune.table("locations"), Tune.data)
	for s in 100:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9000 + s
		var runs := 0 if s % 2 == 0 else 4
		var k := 1 + s % 6
		var left := ThreatBudget.budget(1, k, runs, c)
		var room_b := left
		var spent := 0.0
		var lone := 0.0
		for pi in 3:
			# LR-12: graph levels size a room's packs by level.room_mobs (sign-off §3)
			var rg := LevelGen.mob_range("arena", (k - 1) % 3, 1, LevelGen.tuning_for(Tune.data))
			var size := mini(rng.randi_range(rg.x, rg.y), int(Tune.data.level.get("pack_point_max", 4)))
			var kinds: Array[String] = EnemyRoster.pack_kinds_intro(rng, size, pi, k, 1, ros.intro, table, Tune.data) \
				if not (ros.intro as Dictionary).is_empty() else EnemyRoster.pack_kinds(rng, size, pi, k, 1, ros.roster, ros.late, table, Tune.data)
			var f := ThreatBudget.fit(kinds, [], left, pi == 0, table, c)
			if pi == 0 and int(f.n) >= 1:
				lone = ThreatBudget.enemy_threat(kinds[0], false, table, c)
			left -= float(f.spent)
			spent += float(f.spent)
		assert_float(spent).is_less_equal(maxf(room_b, lone) + 0.0001)
		assert_float(spent).is_greater(0.0)
