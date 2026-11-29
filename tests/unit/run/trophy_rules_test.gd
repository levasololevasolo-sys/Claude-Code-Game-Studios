## «Трофей хозяина» and the mini-boss rewards (design/gdd/mini-boss-rewards.md,
## src/run/trophy_rules.gd): the Слово, the boss mods, the door rules, the
## share, the trophy lookup and Хозяйский выбор. Pure, on fixture tables.
extends GdUnitTestSuite

const CFG: Dictionary = { "mini_embers": 35, "mini_res": 6, "mini_first_bonus": 25, "break_start": 0.35, "weak_bonus": 0.15 }

func _table() -> Dictionary:
	return { "reward": CFG,
		"a": { "tier": 1, "trophy": { "name": "A", "target": "kikimora", "passive": { "id": "water", "slow": 0.85 } } },
		"b": { "tier": 2, "trophy": { "name": "B", "target": "likho", "passive": { "id": "ambush", "mult": 1.5 } } } }

func test_break_start_only_with_the_word() -> void:
	assert_float(TrophyRules.break_start(true, CFG)).is_equal(0.35)
	assert_float(TrophyRules.break_start(false, CFG)).is_equal(0.0)

func test_weakness_label_from_phase_one_with_the_word() -> void:
	assert_int(TrophyRules.weak_phase(true, 3)).is_equal(1)
	assert_int(TrophyRules.weak_phase(false, 3)).is_equal(3)

func test_weak_mult_adds_the_bonus_and_clamps() -> void:
	assert_float(TrophyRules.weak_mult(1.0, 0.15, 0.7, 1.3)).is_equal_approx(1.15, 0.0001)
	assert_float(TrophyRules.weak_mult(1.25, 0.15, 0.7, 1.3)).is_equal(1.3)
	assert_float(TrophyRules.weak_mult(0.5, 0.15, 0.7, 1.3)).is_equal(0.7)

func test_apply_boss_mods_returns_a_copy() -> void:
	var row := { "p2_mark_t": 0.8, "noise": { "jump": 0.5, "land": 0.2 }, "name": "x" }
	var out := TrophyRules.apply_boss_mods(row, { "p2_mark_t": 1.375, "noise": 0.6, "missing": 2.0, "_note": "n" }, 1.0)
	assert_float(float(out.p2_mark_t)).is_equal_approx(1.1, 0.0001)
	assert_float(float(out.noise.jump)).is_equal_approx(0.3, 0.0001)
	assert_float(float(out.noise.land)).is_equal_approx(0.12, 0.0001)
	assert_bool(out.has("missing")).is_false()
	# the input is unchanged
	assert_float(float(row.p2_mark_t)).is_equal(0.8)
	assert_float(float(row.noise.jump)).is_equal(0.5)

func test_zavet_doubles_the_mod_strength() -> void:
	var out := TrophyRules.apply_boss_mods({ "dark_time": 4.0, "bite_open": 1.0 }, { "dark_time": 0.75, "bite_open": 1.2 }, 2.0)
	assert_float(float(out.dark_time)).is_equal_approx(2.0, 0.0001)
	assert_float(float(out.bite_open)).is_equal_approx(1.4, 0.0001)

func test_door_rules() -> void:
	assert_bool(TrophyRules.door_allowed(1, false, [], 2)).is_true()
	# never on the save's first run
	assert_bool(TrophyRules.door_allowed(0, false, [], 2)).is_false()
	# never in the Перекрёсток's fork
	assert_bool(TrophyRules.door_allowed(3, true, [], 2)).is_false()
	# once per location
	assert_bool(TrophyRules.door_allowed(3, false, [2], 2)).is_false()
	assert_bool(TrophyRules.door_allowed(3, false, [1], 2)).is_true()

func test_reward_share_and_first_kill_bonus() -> void:
	assert_dict(TrophyRules.reward(false, CFG, 1.0)).is_equal({ "embers": 35, "res": 6 })
	assert_dict(TrophyRules.reward(true, CFG, 1.0)).is_equal({ "embers": 60, "res": 6 })
	# embers scale with embers_mult, the resource never does
	assert_dict(TrophyRules.reward(false, CFG, 2.0)).is_equal({ "embers": 70, "res": 6 })

func test_trophy_for_a_location_boss() -> void:
	assert_str(TrophyRules.trophy_for("kikimora", _table())).is_equal("a")
	assert_str(TrophyRules.trophy_for("likho", _table())).is_equal("b")
	assert_str(TrophyRules.trophy_for("yaga", _table())).is_equal("")

func test_choice_opens_with_all_five_hosts() -> void:
	assert_bool(TrophyRules.choice_open(["a", "b", "c", "d"])).is_false()
	assert_bool(TrophyRules.choice_open(["a", "b", "c", "d", "d"])).is_false()
	assert_bool(TrophyRules.choice_open(["a", "b", "c", "d", "e"])).is_true()

func test_passive_only_from_a_normal_trophy() -> void:
	assert_float(float(TrophyRules.passive_of([{ "id": "a", "zavet": false }], _table(), "water").slow)).is_equal(0.85)
	assert_dict(TrophyRules.passive_of([{ "id": "a", "zavet": true }], _table(), "water")).is_empty()
	assert_dict(TrophyRules.passive_of([{ "id": "b", "zavet": false }], _table(), "water")).is_empty()

func test_every_live_trophy_targets_its_location_boss() -> void:
	var tbl := Tune.table(MiniBossRules.TABLE)
	var locs := Tune.table("locations")
	for t in range(1, 6):
		var boss := String((locs[str(t)] as Dictionary).boss)
		var id := TrophyRules.trophy_for(boss, tbl)
		assert_int(int(MiniBossRules.row(tbl, id).tier)).override_failure_message("tier %d boss %s -> %s" % [t, boss, id]).is_equal(t)
		# every boss mod key exists in the boss row it targets
		var mods: Dictionary = MiniBossRules.row(tbl, id).trophy.boss_mods
		for k: String in mods:
			if not k.begins_with("_"):
				assert_bool((Tune.table("bosses")[boss] as Dictionary).has(k)).override_failure_message("%s lacks %s" % [boss, k]).is_true()
