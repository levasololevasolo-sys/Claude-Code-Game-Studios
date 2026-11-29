## Balance pass 2026-11-29 (design/balance/balance-pass-2026-11-29.md): the
## pure model (tools/balance/balance_model.gd), the embers cap
## (Difficulty.cap_embers) and the run mod caps (CrossroadsRules.clamp_mods),
## plus the shipped-data limits the pass set (embers stack <= embers_cap,
## combined run burden bounded, full armor price).
extends GdUnitTestSuite

const FILES := ["tuning", "runes", "rune_rarity", "weapons", "enemies", "bosses", "mini_bosses", "ash",
	"fates", "crossroads", "gifts", "peddler", "armor", "difficulty", "locations", "base", "mutators"]

func _T() -> Dictionary:
	var T := {}
	for f: String in FILES:
		T[f] = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % f))
	T["model"] = JSON.parse_string(FileAccess.get_file_as_string("res://tools/balance/model_cfg.json"))
	return T

# ---------------- pure caps ----------------

func test_cap_embers_holds_the_total_and_no_cap_is_identity() -> void:
	assert_float(Difficulty.cap_embers(4.08, { "embers_cap": 3.0 })).is_equal(3.0)
	assert_float(Difficulty.cap_embers(1.2, { "embers_cap": 3.0 })).is_equal(1.2)
	assert_float(Difficulty.cap_embers(7.5, {})).is_equal(7.5)

func test_clamp_mods_bounds_present_keys_only() -> void:
	var caps := { "nav_mult": [1.0, 3.0], "hurt_mult": [0.6, 1.8], "embers_mult": [0.0, 1.5], "_note": "x" }
	var m := CrossroadsRules.clamp_mods({ "nav_mult": 8.0, "hurt_mult": 0.4, "embers_mult": 0.0, "glow_mult": 9.0 }, caps)
	assert_float(float(m.nav_mult)).is_equal(3.0)
	assert_float(float(m.hurt_mult)).is_equal(0.6)
	assert_float(float(m.embers_mult)).is_equal(0.0)  # Голодная доля stays 0
	assert_float(float(m.glow_mult)).is_equal(9.0)  # not capped
	assert_bool(m.has("dash_cd_mult")).is_false()

func test_clamp_mods_does_not_change_its_input() -> void:
	var src := { "nav_mult": 8.0 }
	CrossroadsRules.clamp_mods(src, { "nav_mult": [1.0, 3.0] })
	assert_float(float(src.nav_mult)).is_equal(8.0)

# ---------------- model pieces ----------------

func test_rarity_modes() -> void:
	var rr := { "less_floor": 0.2, "modes": { "amount": "scale", "heat": "bonus", "cd": "less", "jumps": "count" } }
	assert_float(BalanceModel.rarity_apply("amount", 2.0, 1.7, 1, rr)).is_equal_approx(3.4, 0.0001)
	assert_float(BalanceModel.rarity_apply("heat", 1.3, 1.4, 0, rr)).is_equal_approx(1.42, 0.0001)
	assert_float(BalanceModel.rarity_apply("cd", 0.55, 1.7, 0, rr)).is_equal_approx(0.235, 0.0001)
	assert_float(BalanceModel.rarity_apply("cd", 0.35, 2.0, 0, rr)).is_equal_approx(0.2, 0.0001)
	assert_float(BalanceModel.rarity_apply("jumps", 1.0, 1.7, 1, rr)).is_equal(2.0)
	assert_float(BalanceModel.rarity_apply("radius", 300.0, 1.7, 1, rr)).is_equal(300.0)

func test_at_level_clamps_and_reads_scalars() -> void:
	assert_float(BalanceModel.at_level([1, 2, 3], 5)).is_equal(3.0)
	assert_float(BalanceModel.at_level([1, 2, 3], 0)).is_equal(1.0)
	assert_float(BalanceModel.at_level(4, 2)).is_equal(4.0)

func test_ttk_and_tier_mult() -> void:
	assert_float(BalanceModel.tier_mult(5, 0.35)).is_equal_approx(2.4, 0.0001)
	assert_float(BalanceModel.ttk(500.0, 25.0, 0.4)).is_equal_approx(50.0, 0.0001)
	assert_float(BalanceModel.ttk(500.0, 25.0, 0.4, 1.25)).is_equal_approx(40.0, 0.0001)

func test_banked_keeps_death_share() -> void:
	assert_float(BalanceModel.banked(1000.0, false, 0.7)).is_equal_approx(700.0, 0.0001)
	assert_float(BalanceModel.banked(1000.0, true, 0.7)).is_equal(1000.0)

func test_bare_blade_dps_is_strike_plus_flare() -> void:
	var T := _T()
	var b := { "weapon": "blade", "q": 1.0, "runes": {}, "legend": "", "mods": {} }
	var tu: Dictionary = T.tuning
	var aps := float(T.model.blows_per_s)
	var want := float(tu.strike_dmg) * aps + aps * float(tu.charge_per_hit) / float(tu.charge_ready) * float(tu.flare_dmg)
	assert_float(float(BalanceModel.dps(T, b, "boss").dps)).is_equal_approx(want, 0.001)

func test_a_strike_rune_raises_dps() -> void:
	var T := _T()
	var bare := { "weapon": "blade", "q": 1.0, "runes": {}, "legend": "", "mods": {} }
	var perun := bare.duplicate(true)
	perun.runes = { "perun_s": { "lv": 1, "rarity": "simple" } }
	assert_float(float(BalanceModel.dps(T, perun).dps)).is_greater(float(BalanceModel.dps(T, bare).dps))

func test_weak_mult_trophy_bonus_is_held_to_its_range() -> void:
	var T := _T()
	var rw: Dictionary = T.mini_bosses.reward
	var m := BalanceModel.weak_mult(T, "kikimora", ["dazhbog", "perun", "dazhbog", "perun", "perun", "dazhbog"], true)
	assert_float(m).is_less_equal(float(rw.weak_hi))
	# CD-5 / SD-02: a Flare opens the light window with no rune, so a bare build gets ≈ ×1.08;
	# the window mean never reaches the old passive ×1.3.
	var bare := BalanceModel.weak_mult(T, "kikimora", [], false)
	assert_float(bare).is_between(1.0, 1.1)
	assert_float(m).is_greater(bare)
	assert_float(m).is_less(1.15)
	assert_float(BalanceModel.weak_mult(T, "nobody", ["perun"], false)).is_equal(1.0)

# ---------------- shipped-data limits of the pass ----------------

func test_worst_embers_stack_is_held_at_the_cap() -> void:
	var T := _T()
	var all_vows := { "hp": 3, "dmg": 3, "swift": 2, "elite": 2, "heal": 2, "boss_rage": 1, "thief": 1, "needle": 1 }
	var s := BalanceModel.embers_stack(T, "nav", all_vows, "sirota", ["hungry_share"], ["ofenya_purse", 3])
	assert_float(float(s.total)).is_less_equal(float(T.difficulty.embers_cap))
	assert_float(float(T.difficulty.embers_cap)).is_less_equal(3.0)

func test_run_mods_without_pepel_stay_under_one_and_a_half() -> void:
	var T := _T()
	var s := BalanceModel.embers_stack(T, "bylina", {}, "sirota", ["hungry_share"], ["ofenya_purse", 3])
	assert_float(float(s.mods)).is_less_equal(1.5)

func test_combined_burden_of_flaw_curse_and_vow_is_capped() -> void:
	var T := _T()
	var caps: Dictionary = T.crossroads.mod_caps
	var m := CrossroadsRules.clamp_mods(CrossroadsRules.combine([T.fates.cards.begly.flaw.mods, T.ash.vows.swarm.mods,
		T.crossroads.curses.kupala_night.mods, T.fates.cards.sirota.flaw.mods, T.crossroads.curses.thin_thread.mods]), caps)
	assert_float(float(m.nav_mult)).is_less_equal(float((caps.nav_mult as Array)[1]))
	assert_float(float(m.hurt_mult)).is_less_equal(float((caps.hurt_mult as Array)[1]))

func test_hungry_curse_still_zeroes_embers_under_the_caps() -> void:
	var T := _T()
	var m := CrossroadsRules.clamp_mods(T.crossroads.curses.hungry_share.mods, T.crossroads.mod_caps)
	assert_float(float(m.embers_mult)).is_equal(0.0)

func test_full_armor_costs_match_the_pass() -> void:
	var a := BalanceModel.armor_total(_T())
	assert_int(int(a.embers)).is_equal(22500)
	assert_int(int((a.res as Dictionary).cores)).is_equal(15)
