## Review P1-3, balance pass 2 (design/balance/balance-pass-2-2026-11-29.md):
## a location boss takes 60-120 s on Былина with the median build of the
## balance sim. The built dps of location 1 and its growth a location are read
## from mini_bosses.json ttk (build_dps1, dps_growth, uptime: the share of the
## fight spent hitting); the boss of location t is locations.json t .boss.
extends GdUnitTestSuite

## The lair-boss band of the review (seconds, median build).
const LO: float = 60.0
const HI: float = 120.0

func _ttk(id: String, tier: int) -> float:
	var cfg: Dictionary = Tune.table("mini_bosses").ttk
	var row: Dictionary = Tune.table("bosses")[id]
	# Balance pass 4: a boss row's own uptime (Горыныч hit only lying, Кощей
	# only in his window, Яга x0.25 in the air) over the table's default.
	var up := float(row.get("uptime", cfg.uptime)) * float(row.get("live_k", 1.0))
	# boss x3 (2026-12-01, the player asked for all bosses x3): the GD-02 bands
	# hold for hp / boss_x3_hp; the live fights are boss_x3_hp longer on purpose
	return MiniBoss.ttk_estimate(float(row.hp) / Tune.f("boss_x3_hp"), tier, Tune.f("tier_hp"), float(cfg.build_dps1) * up, float(cfg.dps_growth))

func test_every_location_boss_takes_60_to_120_s() -> void:
	var locs: Dictionary = Tune.table("locations")
	for t in range(1, 6):
		var id := String((locs[str(t)] as Dictionary).boss)
		var s := _ttk(id, t)
		assert_float(s).override_failure_message("%s ttk %.1f" % [id, s]).is_between(LO, HI)

func test_bosses_ramp_up_by_location() -> void:
	var locs: Dictionary = Tune.table("locations")
	var prev := 0.0
	for t in range(1, 6):
		var s := _ttk(String((locs[str(t)] as Dictionary).boss), t)
		assert_float(s).is_greater(prev)
		prev = s
