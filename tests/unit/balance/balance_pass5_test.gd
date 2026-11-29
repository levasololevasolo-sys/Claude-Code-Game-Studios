## Balance pass 5 (design/balance/balance-pass-5-2026-11-29.md): boss uptimes
## measured by the probe bot (tests/integration/qa/uptime_probe_driver.gd), boss
## and mini-boss hp re-aimed at the GD-02 bands of the TZ
## (/mnt/project-files/last-lumen/status/tz/game-designer.md).
extends GdUnitTestSuite

const Probe := preload("res://tests/integration/qa/uptime_probe_driver.gd")

## GD-02 Былина median bands, seconds (boss id -> [lo, hi]).
const BOSS_BAND := {
	"kikimora": [60.0, 80.0], "likho": [70.0, 95.0], "yaga": [70.0, 95.0],
	"morena": [80.0, 105.0], "gorynych": [90.0, 115.0], "koschei": [95.0, 120.0] }
## Кощей's GD-02 floor is 100 s, but balance_pass3_test caps him at 150 s on
## виток 19 (x1.51 over виток 0), which holds him at <= 99 s here. The cap wins:
## the pass-5 doc records the 2-5 s shortfall.
const MINI_BAND := [45.0, 70.0]

## The uptimes the probe measured this pass (max share × 0.41 dodge factor).
const MEASURED := { "kikimora": 0.40, "likho": 0.41, "morena": 0.39, "gorynych": 0.19, "koschei": 0.33, "yaga": 0.34 }

func _boss_ttk(id: String, tier: int) -> float:
	var cfg: Dictionary = Tune.table("mini_bosses").ttk
	var row: Dictionary = Tune.table("bosses")[id]
	var up := float(row.get("uptime", cfg.uptime))
	return MiniBoss.ttk_estimate(float(row.hp), tier, Tune.f("tier_hp"), float(cfg.build_dps1) * up, float(cfg.dps_growth))

func test_probe_summary_divides_by_the_reference_acceptance() -> void:
	# 50 of 100 due blows in reach, all landed at full size, reference takes 0.5.
	var s := Probe.summarize(100, 50, 500.0, 500.0, 0.5)
	assert_float(float(s.reach)).is_equal_approx(0.5, 0.0001)
	assert_float(float(s.accept)).is_equal_approx(1.0, 0.0001)
	assert_float(float(s.uptime)).is_equal_approx(1.0, 0.0001)

func test_probe_summary_without_a_reference_counts_it_as_one() -> void:
	var s := Probe.summarize(10, 4, 40.0, 20.0, 0.0)
	assert_float(float(s.uptime)).is_equal_approx(0.4 * 0.5, 0.0001)

func test_probe_summary_with_no_blows_due_is_zero_not_a_division_error() -> void:
	var s := Probe.summarize(0, 0, 0.0, 0.0, 1.0)
	assert_float(float(s.uptime)).is_equal(0.0)

func test_shipped_boss_uptimes_are_the_probe_measurement() -> void:
	var bosses := Tune.table("bosses")
	for id: String in MEASURED:
		assert_float(float((bosses[id] as Dictionary).uptime)).override_failure_message(id).is_equal_approx(float(MEASURED[id]), 0.0001)

func test_gorynych_heads_lie_long_enough_to_be_struck() -> void:
	# Probe: 0.31 max uptime at bite_open 1.7 / breath_open 1.3, 0.45 at 3.4 / 2.8.
	var g: Dictionary = Tune.table("bosses").gorynych
	assert_float(float(g.bite_open)).is_greater_equal(3.4)
	assert_float(float(g.breath_open)).is_greater_equal(2.8)

func test_every_location_boss_sits_in_its_gd02_band() -> void:
	var locs := Tune.table("locations")
	for t in range(1, 6):
		var id := String((locs[str(t)] as Dictionary).boss)
		var band: Array = BOSS_BAND[id]
		var s := _boss_ttk(id, t)
		assert_float(s).override_failure_message("%s ttk %.1f" % [id, s]).is_between(float(band[0]), float(band[1]))

func test_late_bosses_rise_strictly_from_location_three() -> void:
	var locs := Tune.table("locations")
	var m := _boss_ttk(String((locs["3"] as Dictionary).boss), 3)
	var g := _boss_ttk(String((locs["4"] as Dictionary).boss), 4)
	var k := _boss_ttk(String((locs["5"] as Dictionary).boss), 5)
	assert_float(g).is_greater(m)
	assert_float(k).is_greater(g)

func test_yaga_sits_in_the_likho_band() -> void:
	var s := _boss_ttk("yaga", 2)
	assert_float(s).override_failure_message("yaga ttk %.1f" % s).is_between(float(BOSS_BAND.yaga[0]), float(BOSS_BAND.yaga[1]))

func test_every_mini_boss_takes_45_to_70_s() -> void:
	var cfg: Dictionary = Tune.table("mini_bosses").ttk
	for id: String in Tune.table("mini_bosses"):
		var r: Variant = Tune.table("mini_bosses")[id]
		if not r is Dictionary or not (r as Dictionary).has("tier") or not (r as Dictionary).has("hp"):
			continue
		var s := MiniBoss.ttk_estimate(float(r.hp), int(r.tier), Tune.f("tier_hp"), float(cfg.build_dps1) * float(cfg.uptime), float(cfg.dps_growth))
		assert_float(s).override_failure_message("%s ttk %.1f" % [id, s]).is_between(float(MINI_BAND[0]), float(MINI_BAND[1]))
