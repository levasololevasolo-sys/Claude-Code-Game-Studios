## Balance pass 4 (design/balance/balance-pass-4-2026-11-29.md): the guaranteed
## Сурица, the rune level carried over a swap, the RunState field that marks it.
extends GdUnitTestSuite

const GODS: Array[String] = ["kupala", "perun", "stribog", "veles", "zhiva"]
const TYPES: Array[String] = ["god", "loot", "heal", "rod", "arms", "surica"]

var _carry: Variant

func before_test() -> void:
	_carry = Tune.data.get("rune_level_carry", null)

func after_test() -> void:
	if _carry == null:
		Tune.data.erase("rune_level_carry")
	else:
		Tune.data["rune_level_carry"] = _carry

func _t() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

# ---- surica_due ----

func test_surica_due_from_location_two_once_a_location() -> void:
	var t := { "surica_due_from": 2 }
	assert_bool(DoorRules.surica_due(1, [], t)).is_false()
	assert_bool(DoorRules.surica_due(2, [], t)).is_true()
	assert_bool(DoorRules.surica_due(2, [2], t)).is_false()
	assert_bool(DoorRules.surica_due(3, [2], t)).is_true()

func test_surica_due_zero_means_never() -> void:
	assert_bool(DoorRules.surica_due(4, [], { "surica_due_from": 0 })).is_false()
	assert_bool(DoorRules.surica_due(4, [], {})).is_false()

func test_shipped_tuning_guarantees_surica_from_location_two() -> void:
	var t := _t()
	assert_int(int(t.surica_due_from)).is_equal(2)
	assert_bool(bool(t.rune_level_carry)).is_true()

# ---- make_fork ----

func test_due_fork_always_carries_one_surica_door() -> void:
	var t := _t()
	var r := _rng(7)
	for i in 400:
		var ctx := { "god_time": i % 2 == 0, "gods": GODS, "types": TYPES, "can_surica": true, "surica_due": true }
		var f := DoorRules.make_fork(r, ctx, t)
		var n := f.filter(func(d: Dictionary) -> bool: return d.type == "surica").size()
		assert_int(n).is_equal(1)
		if i % 2 == 0:
			assert_str(String(f[0].type)).is_equal("god")

func test_due_fork_without_a_rune_to_raise_has_no_surica() -> void:
	var t := _t()
	var r := _rng(9)
	for i in 200:
		var ctx := { "god_time": false, "gods": GODS, "types": TYPES, "can_surica": false, "surica_due": true }
		for d in DoorRules.make_fork(r, ctx, t):
			assert_str(String(d.type)).is_not_equal("surica")

func test_due_fork_before_surica_unlocks_has_no_surica() -> void:
	var t := _t()
	var r := _rng(3)
	var types: Array[String] = ["god", "loot", "heal"]
	for i in 200:
		var ctx := { "god_time": false, "gods": GODS, "types": types, "can_surica": true, "surica_due": true }
		for d in DoorRules.make_fork(r, ctx, t):
			assert_str(String(d.type)).is_not_equal("surica")

# ---- level carry ----

func test_swap_keeps_the_old_runes_level() -> void:
	Tune.data["rune_level_carry"] = true
	var b := RunBuild.from_arg("kupala_s:3")
	b.take("perun_s")
	assert_int(b.level("perun_s")).is_equal(3)

func test_swap_without_carry_starts_at_level_one() -> void:
	Tune.data["rune_level_carry"] = false
	var b := RunBuild.from_arg("kupala_s:3")
	b.take("perun_s")
	assert_int(b.level("perun_s")).is_equal(1)

func test_first_rune_of_an_empty_slot_is_level_one() -> void:
	Tune.data["rune_level_carry"] = true
	var b := RunBuild.make()
	b.take("perun_s")
	assert_int(b.level("perun_s")).is_equal(1)

# ---- RunState ----

func test_surica_shown_survives_the_save() -> void:
	var r := RunState.new()
	r.surica_shown = [2, 3]
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	assert_array(back.surica_shown).is_equal([2, 3])

# ---- витки: r(N) = P/D (BalanceModel, navi-legacy §4.2) ----

func _T() -> Dictionary:
	var T := {}
	for f: String in ["navi", "navi_legacy", "tuning"]:
		T[f] = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % f))
	T["model"] = JSON.parse_string(FileAccess.get_file_as_string("res://tools/balance/model_cfg.json"))
	return T

func test_vitok_zero_threat_and_power_are_identity() -> void:
	var T := _T()
	assert_float(float(BalanceModel.navi_threat(T, 0).d)).is_equal_approx(1.0, 0.0001)
	assert_float(float(BalanceModel.tree_power(T, 0).p)).is_equal_approx(1.0, 0.0001)

func test_tree_power_on_vitok_one_matches_the_gdd_example() -> void:
	# navi-legacy §4.2: HP 175, hero_dmg 0.05, hero_dr 0.03, «Свой путь» -> P 1.227.
	assert_float(float(BalanceModel.tree_power(_T(), 1).p)).is_equal_approx(1.227, 0.002)

func test_reinforce_counts_from_law_12_and_rising_from_law_13() -> void:
	var T := _T()
	assert_float(float(BalanceModel.navi_threat(T, 11).reinforce)).is_equal(1.0)
	assert_float(float(BalanceModel.navi_threat(T, 12).reinforce)).is_greater(1.0)
	assert_float(float(BalanceModel.navi_threat(T, 12).rise)).is_equal(1.0)
	assert_float(float(BalanceModel.navi_threat(T, 13).rise)).is_greater(1.0)

func test_rise_cut_of_the_tree_lowers_the_threat() -> void:
	var T := _T()
	assert_float(float(BalanceModel.navi_threat(T, 13, 0.1).d)).is_less(float(BalanceModel.navi_threat(T, 13).d))

func test_exclusive_pair_models_only_the_first_listed_node() -> void:
	var rk := BalanceModel.tree_ranks(_T(), 20)
	assert_int(int(rk.root_second)).is_equal(1)
	assert_int(int(rk.crown_heir)).is_equal(0)

func test_tree_keeps_ahead_of_every_vitok_in_the_band() -> void:
	# Rerate 2026-11-29 problem 3: r >= 1.05 on витки 1-16; pass 4 holds the
	# band [1.05, 1.40] on every виток 1-20 (law rewards not credited).
	var T := _T()
	var band: Array = T.model.navi.band
	for n in range(1, int(T.navi.max) + 1):
		var r := BalanceModel.navi_ratio(T, n)
		assert_float(r).override_failure_message("виток %d r %.3f" % [n, r]).is_between(float(band[0]), float(band[1]))

# ---- law rewards ----

func test_feint_parry_stuns_longer() -> void:
	var p := { "parry_stun_mult": 1.5 }
	assert_float(NaviHabits.feint_parry_stun(0.6, true, p)).is_equal_approx(0.9, 0.0001)
	assert_float(NaviHabits.feint_parry_stun(0.6, false, p)).is_equal_approx(0.6, 0.0001)

func test_dodge_opening_takes_more_damage_only_while_open() -> void:
	var p := { "open_mult": 1.3 }
	assert_float(NaviHabits.open_mult(0.3, p)).is_equal_approx(1.3, 0.0001)
	assert_float(NaviHabits.open_mult(0.0, p)).is_equal(1.0)

func test_breaking_a_body_charges_the_flare() -> void:
	assert_float(NaviLateLaws.break_charge({ "break_charge": 10 })).is_equal(10.0)
	assert_float(NaviLateLaws.break_charge({})).is_equal(0.0)

func test_shipped_law_rewards() -> void:
	var nv: Dictionary = _T().navi.behaviours
	assert_float(float(nv.feint.parry_stun_mult)).is_equal(1.5)
	assert_float(float(nv.dodge.open_time)).is_equal(0.6)
	assert_float(float(nv.dodge.open_mult)).is_equal(1.3)
	assert_float(float(nv.rise_again.break_charge)).is_equal(10.0)

func test_rise_cut_holds_at_the_floor() -> void:
	var p := { "rise_hp": 0.3, "rise_hp_min": 0.1 }
	assert_float(NaviLateLaws.rise_hp(100.0, p, 0.1)).is_equal_approx(20.0, 0.0001)
	assert_float(NaviLateLaws.rise_hp(100.0, p, 0.5)).is_equal_approx(10.0, 0.0001)
	assert_float(NaviLateLaws.rise_hp(100.0, { "rise_hp": 0.05, "rise_hp_min": 0.1 })).is_equal_approx(5.0, 0.0001)

# ---- tree ----

func _meta(mx: int) -> MetaState:
	var m := MetaState.new()
	m.embers = 100000
	m.extra[Navi.SAVE_KEY] = { "max": mx, "pick": mx }
	m.extra[Legacy.SAVE_KEY] = { "fern": 999, "ranks": {}, "off": {}, "clears": {}, "heir": [] }
	return m

func test_second_thread_and_family_memory_exclude_each_other() -> void:
	var t: Dictionary = _T().navi_legacy
	var m := _meta(20)
	assert_bool(Legacy.buy(m, "root_second", t)).is_true()
	assert_str(Legacy.block(m, "crown_heir", t)).is_equal("excl")
	var m2 := _meta(20)
	assert_bool(Legacy.buy(m2, "crown_heir", t)).is_true()
	assert_str(Legacy.block(m2, "root_second", t)).is_equal("excl")

func test_weak_nodes_now_answer_laws() -> void:
	var t: Dictionary = _T().navi_legacy
	assert_float(float(Legacy.node("light_dark", t).effects.patch_burn)).is_equal(10.0)
	assert_float(float(Legacy.node("root_store", t).effects.rise_hp_cut)).is_equal(0.1)
	assert_float(float(Legacy.node("root_haven", t).effects.haven_heal)).is_equal(0.1)
	assert_int(Legacy.max_rank(Legacy.node("root_hp", t))).is_equal(4)

# ---- survival ----

func test_novice_boss_is_softer_in_the_first_runs_of_location_one() -> void:
	var c := { "novice_boss": 0.75, "novice_boss_tiers": 1, "novice_runs": 4 }
	assert_float(ThreatBudget.novice_boss(0, 1, c)).is_equal_approx(0.75, 0.0001)
	assert_float(ThreatBudget.novice_boss(2, 1, c)).is_equal_approx(0.875, 0.0001)
	assert_float(ThreatBudget.novice_boss(4, 1, c)).is_equal(1.0)
	assert_float(ThreatBudget.novice_boss(0, 2, c)).is_equal(1.0)
	assert_float(ThreatBudget.novice_boss(-1, 1, c)).is_equal(1.0)

func test_shipped_forest_is_lighter_and_hits_softer() -> void:
	var loc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/locations.json"))
	# CD-1 (status/tz creative-director): darkness is the rule and is never lowered for
	# balance again; the softer forest hits below carry the pass-4 easing.
	assert_float(float(loc["2"].darkness)).is_equal_approx(0.84, 0.0001)
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/enemies.json"))
	assert_float(float(en.ringer.swipe_dmg)).is_equal_approx(11.7, 0.0001)
	assert_float(float(en.rootling.burst_dmg)).is_equal_approx(12.6, 0.0001)
	assert_float(float(ThreatBudget.config().novice_boss)).is_equal(0.75)

func _lair(id: String, tier: int, runs: int) -> LairBoss:
	var keep := Game.meta.runs
	Game.meta.runs = runs
	var e := LairBoss.make(id)
	e.beaten_before = 0
	e.clears = 0
	e.stats = (JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/bosses.json"))[id] as Dictionary).duplicate(true)
	e.tier = tier
	e.room_w = 2200.0
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = 7
	e.position = Vector2(1300, 600)
	e.setup()
	Game.meta.runs = keep
	return auto_free(e)

func test_first_lair_boss_of_a_first_run_has_the_novice_hp() -> void:
	Navi.level = 0
	var fresh := _lair("kikimora", 1, 0)
	var vet := _lair("kikimora", 1, 10)
	assert_float(fresh.max_hp / vet.max_hp).is_equal_approx(0.75, 0.0001)

func test_novice_discount_skips_later_locations() -> void:
	Navi.level = 0
	assert_float(_lair("likho", 2, 0).max_hp).is_equal_approx(_lair("likho", 2, 10).max_hp, 0.0001)

func test_shipped_late_bosses_never_heal() -> void:
	var st: Dictionary = _T().navi.boss_stages
	var heals := 0.0
	for row: Dictionary in st.gorynych:
		heals += float((row.get("regrow", {}) as Dictionary).get("hp_heal", 0.0))
	for row: Dictionary in st.koschei:
		for mv: Dictionary in row.get("moves", []):
			heals += float(mv.get("heal_if_missed", 0.0))
	assert_float(heals).is_equal(0.0)

# ---- rerate pass 4 bug: the guaranteed Сурица was cut off with the third door ----

func _due_ctx() -> Dictionary:
	return { "god_time": true, "gods": GODS, "types": TYPES, "can_surica": true, "surica_due": true }

func test_surica_survives_the_cut_to_two_gates() -> void:
	var t := _t()
	var r := _rng(21)
	for i in 400:
		var f := DoorRules.make_fork(r, _due_ctx(), t)
		f.resize(2)
		assert_bool(DoorRules.ensure_surica(f, _due_ctx(), TYPES)).is_true()
		assert_int(f.filter(func(d: Dictionary) -> bool: return d.type == "surica").size()).is_equal(1)
		assert_str(String(f[0].type)).is_equal("god")

func test_forge_due_does_not_overwrite_the_surica() -> void:
	var t := _t()
	var r := _rng(5)
	var ctx := _due_ctx()
	ctx["svarog_ok"] = true
	ctx["svarog_due"] = true
	for i in 300:
		var f := DoorRules.make_fork(r, ctx, t)
		var types := f.map(func(d: Dictionary) -> String: return String(d.type))
		assert_bool("svarog" in types).is_true()
		if f.size() == 3:
			assert_bool("surica" in types).override_failure_message(str(types)).is_true()

func test_surica_never_replaces_a_danger_or_forge_door() -> void:
	var f: Array = [{ "type": "god", "god": "perun" }, { "type": "miniboss", "god": "" }]
	assert_bool(DoorRules.ensure_surica(f, _due_ctx(), TYPES)).is_false()
	assert_str(String(f[1].type)).is_equal("miniboss")
	var g: Array = [{ "type": "god", "god": "perun" }, { "type": "svarog", "god": "svarog" }, { "type": "loot", "god": "" }]
	assert_bool(DoorRules.ensure_surica(g, _due_ctx(), TYPES)).is_true()
	assert_str(String(g[2].type)).is_equal("surica")
	assert_str(String(g[1].type)).is_equal("svarog")
