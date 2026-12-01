## Balance pass 6 (design/balance/balance-pass-6-2026-11-30.md): boss uptimes
## from the dodging probe (uptime_probe_driver.gd --probe-dodge, 5 seeds), rune
## levels x1.5 / x2.0 for the GD-02 build growth, Кощей back in his 100-120 s
## band with lighter Навьи stages so виток 19 stays under 150 s.
extends GdUnitTestSuite

## GD-02: DPS on location 5 at least twice location 1.
const GROWTH_MIN: float = 2.0
const KOSCHEI_BAND := [100.0, 120.0]

func _boss_ttk(id: String, tier: int) -> float:
	var cfg: Dictionary = Tune.table("mini_bosses").ttk
	var row: Dictionary = Tune.table("bosses")[id]
	# boss x3 (2026-12-01, the player asked for all bosses x3): the GD-02 bands
	# hold for hp / boss_x3_hp; the live fights are boss_x3_hp longer on purpose
	return MiniBoss.ttk_estimate(float(row.hp) / Tune.f("boss_x3_hp"), tier, Tune.f("tier_hp"), float(cfg.build_dps1) * float(row.get("uptime", cfg.uptime)) * float(row.get("live_k", 1.0)), float(cfg.dps_growth))

func test_rune_levels_stay_in_the_path_to_9_growth_band() -> void:
	# pass 6 raised them to [1, 1.5, 2]; path to 9 G.3 brought them back to [1, 1.35, 1.7]
	# because the live damage growth to Кощей ran x3.3-3.8 (threshold x3.0)
	var lv: Array = Tune.data.rune_level_dmg
	assert_float(float(lv[0])).is_equal(1.0)
	assert_float(float(lv[1])).is_between(1.3, 1.45)
	assert_float(float(lv[2])).is_between(1.6, 1.8)

func test_model_build_dps_doubles_by_location_five() -> void:
	var cfg: Dictionary = Tune.table("mini_bosses").ttk
	assert_float(1.0 + float(cfg.dps_growth) * 4.0).is_greater_equal(GROWTH_MIN)

func test_koschei_back_in_his_gd02_band() -> void:
	var s := _boss_ttk("koschei", 5)
	assert_float(s).override_failure_message("koschei ttk %.1f" % s).is_between(float(KOSCHEI_BAND[0]), float(KOSCHEI_BAND[1]))

func test_every_boss_uptime_is_a_measured_share() -> void:
	for id: String in ["kikimora", "likho", "yaga", "morena", "gorynych", "koschei"]:
		var u := float((Tune.table("bosses")[id] as Dictionary).uptime)
		assert_float(u).override_failure_message(id).is_between(0.15, 0.6)

func test_narrow_window_bosses_open_less_than_the_open_ones() -> void:
	# the dodging probe: Горыныч 0.45 and Кощей 0.55 of a swing's worth, Лихо and Морена 0.89
	var b := Tune.table("bosses")
	for narrow: String in ["gorynych", "koschei"]:
		for open: String in ["likho", "morena"]:
			assert_float(float((b[narrow] as Dictionary).uptime)).is_less(float((b[open] as Dictionary).uptime))

func test_koschei_stages_add_under_a_quarter_hp_on_vitok_19() -> void:
	var rows := Navi.boss_stages_at("koschei", 19, Navi.table())
	assert_float(NaviStage.hp_mult(rows)).is_less_equal(1.25)
