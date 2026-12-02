## Balance pass 3 (design/balance/balance-pass-3-2026-11-29.md): the caps on
## the level x Пепел x виток stack, the wind-up and boss-rest floors, armor
## power, heals up to the real max hp, rune-level damage, the Сурица unlock,
## the stranded fern, and the boss fight length across витки 0-19 from the
## shipped tables.
extends GdUnitTestSuite

var _fx: Dictionary

func before_test() -> void:
	_fx = Legacy.fx.duplicate()
	Legacy.fx = {}

func after_test() -> void:
	Legacy.fx = _fx

# ---------------- caps ----------------

func test_cap_holds_the_product_at_the_table_cap() -> void:
	var t := { "boss_hp_cap": 1.6 }
	assert_float(Difficulty.cap_for(3.1, "boss_hp_cap", t)).is_equal_approx(1.6, 0.0001)
	assert_float(Difficulty.cap_for(1.2, "boss_hp_cap", t)).is_equal_approx(1.2, 0.0001)

func test_cap_absent_is_no_cap_and_a_cap_never_lowers_under_one() -> void:
	assert_float(Difficulty.cap_for(5.0, "enemy_hp_cap", {})).is_equal_approx(5.0, 0.0001)
	assert_float(Difficulty.cap_for(0.75, "enemy_hp_cap", { "enemy_hp_cap": 0.5 })).is_equal_approx(0.75, 0.0001)

func test_shipped_caps_hold_nav_ash12_vitok20() -> void:
	var d := Difficulty.table()
	# Навь 1.25 x Пепел «Крепкая нечисть» 12 x 0.2 + 1 x виток 20 (1 + 0.04 x 20).
	var raw := 1.25 * (1.0 + 0.2 * 12) * Navi.mult_at("enemy_hp", 20, Navi.table())
	assert_float(raw).is_greater(2.2)
	assert_float(Difficulty.cap_for(raw, "enemy_hp_cap", d)).is_equal_approx(float(d.enemy_hp_cap), 0.0001)
	assert_float(float(d.boss_hp_cap)).is_less_equal(float(d.enemy_hp_cap))
	assert_float(float(d.enemy_dmg_cap)).is_greater_equal(1.3)  # Навь alone stays uncapped

# ---------------- wind-up floors ----------------

func test_mob_wind_is_held_at_the_floor() -> void:
	var t := { "mob_wind_floor": 0.72 }
	var k := Difficulty.mob_wind_k(0.88, 0.62, t)
	assert_float(0.88 * k).is_equal_approx(0.72, 0.0001)

func test_mob_wind_above_the_floor_is_unchanged() -> void:
	assert_float(Difficulty.mob_wind_k(1.0, 0.9, { "mob_wind_floor": 0.72 })).is_equal_approx(0.9, 0.0001)
	assert_float(Difficulty.mob_wind_k(1.2, 1.0, { "mob_wind_floor": 0.72 })).is_equal_approx(1.0, 0.0001)

func test_mob_wind_level_faster_than_floor_keeps_its_own() -> void:
	# A level whose own wind-up is already under the floor is never slowed by it.
	var k := Difficulty.mob_wind_k(0.6, 0.8, { "mob_wind_floor": 0.72 })
	assert_float(0.6 * k).is_equal_approx(0.6, 0.0001)

func test_shortened_windup_never_ends_under_the_absolute_floor() -> void:
	var t := { "windup_keys": ["wind"], "windup_suffixes": ["_wind"], "wind_abs_floor": 0.35,
		"levels": { "x": { "windup": 0.5 } } }
	var out := Difficulty.scale_windups({ "wind": 0.6, "bite_wind": 0.3, "speed": 100.0 }, "x", t)
	assert_float(float(out.wind)).is_equal_approx(0.35, 0.0001)  # 0.3 raw, held
	assert_float(float(out.bite_wind)).is_equal_approx(0.3, 0.0001)  # already shorter: kept
	assert_float(float(out.speed)).is_equal_approx(100.0, 0.0001)

func test_slower_windup_is_not_touched_by_the_floor() -> void:
	var t := { "windup_keys": ["wind"], "wind_abs_floor": 0.35, "levels": { "x": { "windup": 1.2 } } }
	assert_float(float(Difficulty.scale_windups({ "wind": 0.2 }, "x", t).wind)).is_equal_approx(0.24, 0.0001)

func test_shipped_tables_set_the_floors() -> void:
	var d := Difficulty.table()
	assert_float(float(d.get("mob_wind_floor", 0.0))).is_greater_equal(0.7)
	assert_float(float(d.get("wind_abs_floor", 0.0))).is_greater_equal(0.35)

# ---------------- boss rest ----------------

func test_boss_rest_is_held_at_the_floor() -> void:
	var tune := { "boss_rest_floor": 0.8, "boss_stage_rest_floor": 0.7 }
	# rest 0.9 x Ярость, phase 3 fast 1.3 / NG wind 0.8.
	var raw := 0.9 * (1.0 + float(Tune.table("ash").vows.boss_rage.effects.boss_rest))
	assert_float(LairBoss.rest_time(raw, 0.0, 1.3 / 0.8, -1.0, tune)).is_equal_approx(0.8, 0.0001)
	assert_float(LairBoss.rest_time(2.0, 0.0, 1.0, -1.0, tune)).is_equal_approx(2.0, 0.0001)

func test_stage_rest_is_held_at_the_stage_floor() -> void:
	var tune := { "boss_rest_floor": 0.8, "boss_stage_rest_floor": 0.7 }
	assert_float(LairBoss.rest_time(0.9, 0.0, 1.0, 0.3, tune)).is_equal_approx(0.7, 0.0001)
	assert_float(LairBoss.rest_time(0.9, 0.5, 1.0, 0.4, tune)).is_equal_approx(0.9, 0.0001)

func test_shipped_rest_floors_and_phase_three_speed() -> void:
	assert_float(Tune.f("boss_rest_floor")).is_greater_equal(0.8)
	assert_float(Tune.f("boss_stage_rest_floor")).is_greater_equal(0.7)
	var b: Dictionary = Tune.table("bosses")
	for id: String in ["kikimora", "likho", "morena"]:
		assert_float(float(b[id].phase_fast_3)).is_less_equal(1.3)

# ---------------- armor ----------------

func _armor_cfg() -> Dictionary:
	return Tune.table("armor")

func test_no_armor_gives_nothing() -> void:
	var a := { "head": 0, "torso": 0, "arms": 0, "legs": 0, "cloak": 0 }
	assert_dict(Legacy.armor_effects(a, {}, _armor_cfg())).is_empty()

func test_armor_slot_bonuses_follow_the_gdd_table() -> void:
	var a := { "head": 1, "torso": 3, "arms": 1, "legs": 3, "cloak": 1 }
	var fx := Legacy.armor_effects(a, {}, _armor_cfg())
	assert_float(float(fx.hero_dr)).is_equal_approx(0.04, 0.0001)
	assert_float(float(fx.hero_hp)).is_equal_approx(40.0 + 20.0, 0.0001)  # tier 3 + «Стёганка» (t2 default A)
	assert_float(float(fx.hero_dmg)).is_equal_approx(0.05, 0.0001)
	assert_float(float(fx.dash_cd)).is_equal_approx(0.10 + 0.08, 0.0001)  # tier 3 + «Лёгкий шаг»
	assert_float(float(fx.embers_drop)).is_equal_approx(0.10, 0.0001)

func test_armor_choice_b_drops_the_numeric_a_bonus() -> void:
	var fx := Legacy.armor_effects({ "torso": 4 }, { "torso": { "t2": "b", "t4": "a" } }, _armor_cfg())
	assert_float(float(fx.hero_hp)).is_equal_approx(40.0, 0.0001)

func test_full_torso_reaches_the_gdd_160_hp() -> void:
	var m := MetaState.new()
	m.armor = { "head": 4, "torso": 4, "arms": 4, "legs": 4, "cloak": 4 }
	Legacy.fx = Legacy.effects(m, Legacy.table())
	assert_float(Legacy.max_hp()).is_equal_approx(Tune.f("player_hp") + 60.0, 0.0001)
	assert_float(Legacy.hurt_mult()).is_equal_approx(0.92, 0.0001)
	assert_float(Legacy.strike_k(false, false)).is_equal_approx(1.10, 0.0001)

func test_armor_and_tree_sum_into_one_key() -> void:
	var m := MetaState.new()
	m.armor = { "torso": 1 }
	m.extra[Legacy.SAVE_KEY] = { "fern": 0, "ranks": { "root_hp": 1 }, "off": {}, "clears": {}, "heir": [] }
	var fx := Legacy.effects(m, Legacy.table())
	assert_float(float(fx.hero_hp)).is_equal_approx(20.0 + 15.0, 0.0001)

# ---------------- heals ----------------

func test_prop_heal_goes_past_100_up_to_the_real_max() -> void:
	Legacy.fx = { "hero_hp": 40.0 }
	var lvl := Difficulty.current
	Difficulty.current = "bylina"
	assert_float(Legacy.heal_pct(100.0, 0.3)).is_equal_approx(140.0, 0.0001)
	assert_float(Legacy.heal_pct(130.0, 0.3)).is_equal_approx(140.0, 0.0001)
	Difficulty.current = lvl

func test_prop_heal_never_lowers_hp() -> void:
	Legacy.fx = {}
	assert_float(Legacy.heal_pct(Legacy.max_hp(), 0.3)).is_equal_approx(Legacy.max_hp(), 0.0001)

func test_heal_moved_before_the_lair() -> void:
	var lv: Dictionary = Tune.data.get("level", {})
	assert_float(float(lv.get("spring_heal", 0.0))).is_greater(Tune.f("haven_heal"))

# ---------------- build growth ----------------

func test_rune_level_multiplies_its_slot() -> void:
	var b := RunBuild.make()
	var tune := { "rune_level_dmg": [1.0, 1.35, 1.7] }
	assert_float(b.level_k("strike", tune)).is_equal_approx(1.0, 0.0001)
	b.slots.strike = "perun_s"
	b.levels["perun_s"] = 3
	assert_float(b.level_k("strike", tune)).is_equal_approx(1.7, 0.0001)
	b.levels["perun_s"] = 2
	assert_float(b.level_k("strike", tune)).is_equal_approx(1.35, 0.0001)
	assert_float(b.level_k("dash", tune)).is_equal_approx(1.0, 0.0001)
	assert_float(b.level_k("strike", {})).is_equal_approx(1.0, 0.0001)

func test_surica_opens_on_the_first_run() -> void:
	var u := DoorRules.unlocks(0, 0, ["perun", "kupala"] as Array[String], Tune.data)
	assert_bool("surica" in (u.types as Array)).is_true()
	var old := DoorRules.unlocks(0, 0, ["perun"] as Array[String], { "surica_min_bosses": 1 })
	assert_bool("surica" in (old.types as Array)).is_false()

# ---------------- Жар-цвет ----------------

func test_fern_left_in_the_bank_is_banked_when_the_tree_is_full() -> void:
	var t := Legacy.table()
	var m := MetaState.new()
	m.wins = 20
	m.extra[Navi.SAVE_KEY] = { "max": 20, "pick": 20 }
	var ranks := {}
	for n: Variant in Legacy.nodes(t):
		ranks[String(n.id)] = Legacy.max_rank(n)
	m.extra[Legacy.SAVE_KEY] = { "fern": 30, "ranks": ranks, "off": {}, "clears": {}, "heir": [] }
	var before := m.embers
	var g := Legacy.bank_run(m, 5, 0, false, 0, [], t)
	var rate := int(t.embers.overflow_embers)
	assert_int(int(g.overflow)).is_equal(30 * rate)
	assert_int(m.embers - before).is_equal(30 * rate)
	assert_int(int(Legacy.state(m, t).fern)).is_equal(0)

# ---------------- boss fight length by виток ----------------

## Median built TTK (s) of lair boss `id` at location `tier` on Былина, виток
## `n` with n clears, from the shipped tables: row hp x tier x the capped
## spawn product (виток boss_hp x NG+) x the Навьи стадии.
func _ttk(id: String, tier: int, n: int) -> float:
	var row: Dictionary = Tune.table("bosses")[id]
	var cfg: Dictionary = Tune.table("mini_bosses").ttk
	var k := NaviRunLaws.hp_step(true, n, Navi.table()) * LairBoss.ng_step(Tune.table("boss_ng"), n).x
	# boss x3 (2026-12-01, the player asked for all bosses x3): the GD-02 bands
	# hold for hp / boss_x3_hp; the live fights are boss_x3_hp longer on purpose
	var hp := float(row.hp) / Tune.f("boss_x3_hp") * Enemy.tier_mult(tier, Tune.f("tier_hp")) * Difficulty.cap_for(k, "boss_hp_cap", Difficulty.table()) \
		* NaviStage.hp_mult(Navi.boss_stages_at(id, n, Navi.table()))
	var dps := float(cfg.build_dps1) * float(row.get("uptime", cfg.uptime)) * float(row.get("live_k", 1.0)) * (1.0 + float(cfg.dps_growth) * (tier - 1))
	return hp / dps

func test_koschei_stays_under_150_s_on_every_vitok() -> void:
	for n in [0, 5, 10, 15, 19]:
		assert_float(_ttk("koschei", 5, n)).is_less_equal(150.0)

func test_first_boss_stays_under_110_s_on_every_vitok() -> void:
	for n in [0, 10, 19]:
		assert_float(_ttk("kikimora", 1, n)).is_less_equal(110.0)

func test_vitki_steps_are_softer_than_before() -> void:
	var st: Dictionary = Navi.table().step
	assert_float(float(st.enemy_hp)).is_less_equal(0.04)
	assert_float(float(st.enemy_dmg)).is_less_equal(0.03)
	assert_float(float(st.boss_hp)).is_less_equal(0.01)
	assert_int(int(Navi.table().reinforce.n)).is_equal(1)

## Rerate 2026-11-29: the forge stands once in each of svarog_locs and gives
## one free upgrade a visit, so svarog_per_run above that count is unreachable
## and shuts the paid third (DoorRules.svarog_third_ok waits for taken == per_run).
func test_free_forge_upgrades_are_reachable() -> void:
	var locs: Array = Tune.data.get("svarog_locs", [])
	assert_int(int(Tune.f("svarog_per_run"))).is_less_equal(locs.size())
	assert_bool(DoorRules.svarog_third_ok(locs.size(), false, Tune.data) or float(Tune.data.get("svarog_third_hp", 0.0)) <= 0.0).is_true()
