## Хозяева мест (redesign-plan БС-1, src/enemies/mini_boss.gd): phases from
## data, the moves of each phase, the wind-up floor, TTK 45-70 s at baseline
## damage, the geometry of the cone, the gaze and the grave slabs, and a
## deterministic fight driven without a world.
extends GdUnitTestSuite

const G: float = 640.0
const KINDS: Array[String] = ["zone", "line", "pull", "summon", "swap", "veil", "volley", "cone", "dive", "charge", "beam"]

func _tbl() -> Dictionary:
	return Tune.table(MiniBossRules.TABLE)

func _ids() -> Array[String]:
	var out: Array[String] = []
	for t in range(1, 6):
		out.append(MiniBossRules.id_for_tier(_tbl(), t))
	return out

func _boss(id: String, p_seed: int = 42) -> MiniBoss:
	var e := MiniBoss.make_mb(id)
	e.tier = int(MiniBossRules.row(_tbl(), id).tier)
	e.beaten_before = 0
	e.room_w = 2200.0
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = p_seed
	e.position = Vector2(1100, G)
	e.setup()
	return auto_free(e)

## Frees the shots and minions a boss without a world keeps (no orphans).
func _clean(e: MiniBoss) -> void:
	for s in e.orphan_shots:
		if is_instance_valid(s):
			s.free()
	e.orphan_shots.clear()
	for m in e.minions:
		if is_instance_valid(m):
			m.free()
	e.minions.clear()

func test_one_mini_boss_per_location() -> void:
	assert_array(_ids()).contains_exactly(["vodyanoy", "leshy", "metelitsa", "solovey", "viy"])

func test_phase_marks_and_selection() -> void:
	var ph := [{ "from": 1.0 }, { "from": 0.5 }]
	assert_array(MiniBoss.phase_marks_of(ph)).contains_exactly([0.5])
	assert_int(MiniBoss.phase_at(1.0, ph)).is_equal(1)
	assert_int(MiniBoss.phase_at(0.51, ph)).is_equal(1)
	assert_int(MiniBoss.phase_at(0.49, ph)).is_equal(2)
	assert_int(MiniBoss.phase_at(0.0, ph)).is_equal(2)
	assert_int(MiniBoss.phase_at(0.2, [{ "from": 1.0 }])).is_equal(1)

func test_every_boss_has_two_phases_of_three_or_four_known_moves() -> void:
	for id in _ids():
		var r := MiniBossRules.row(_tbl(), id)
		var ph: Array = r.phases
		assert_int(ph.size()).is_equal(2)
		var all := {}
		for p in [1, 2]:
			var ids := MiniBoss.move_ids(ph, p)
			assert_int(ids.size()).is_between(3, 4)
			for m in ids:
				assert_bool((r.moves as Dictionary).has(m)).override_failure_message("%s: move %s missing" % [id, m]).is_true()
				assert_bool(String(r.moves[m].kind) in KINDS).is_true()
				all[String(r.moves[m].kind)] = true
		assert_int(all.size()).override_failure_message("%s: distinct move kinds" % id).is_greater_equal(3)

func test_every_move_winds_up_at_least_min_windup() -> void:
	for id in _ids():
		var e := _boss(id)
		for p in [1, 2]:
			e.phase = p
			for m in MiniBoss.move_ids(e.stats.phases, p):
				e.start_move(m, Vector2(800, G))
				assert_float(e.t).override_failure_message("%s %s" % [id, m]).is_greater_equal(e.stat("min_windup") - 0.0001)
				assert_bool(e.is_winding()).is_true()

func test_ttk_estimate_formula() -> void:
	assert_float(MiniBoss.baseline_dps(10.0, 1.0, 2.0, 0.5)).is_equal_approx(10.0, 0.0001)
	# tier 1: hp / dps
	assert_float(MiniBoss.ttk_estimate(500.0, 1, 0.35, 10.0, 0.35)).is_equal_approx(50.0, 0.0001)
	# growth equal to the tier hp step cancels it
	assert_float(MiniBoss.ttk_estimate(500.0, 4, 0.35, 10.0, 0.35)).is_equal_approx(50.0, 0.0001)
	# no growth: the tier multiplier shows
	assert_float(MiniBoss.ttk_estimate(500.0, 3, 0.5, 10.0, 0.0)).is_equal_approx(100.0, 0.0001)

func test_ttk_of_every_mini_boss_is_45_to_70_s() -> void:
	var cfg: Dictionary = _tbl().ttk
	# Balance pass 2 (design/balance/balance-pass-2-2026-11-29.md): measured
	# against the median build of the sim (ttk.build_dps1, ttk.dps_growth), not
	# the bare sword; both numbers are read from mini_bosses.json.
	var dps1 := float(cfg.build_dps1) * float(cfg.uptime)
	for id in _ids():
		var r := MiniBossRules.row(_tbl(), id)
		var s := MiniBoss.ttk_estimate(float(r.hp), int(r.tier), Tune.f("tier_hp"), dps1, float(cfg.dps_growth))
		assert_float(s).override_failure_message("%s ttk %.1f" % [id, s]).is_between(float(cfg.lo), float(cfg.hi))

func test_mini_boss_shorter_than_its_location_boss() -> void:
	var locs := Tune.table("locations")
	for id in _ids():
		var r := MiniBossRules.row(_tbl(), id)
		var lb := String((locs[str(int(r.tier))] as Dictionary).boss)
		# Balance pass 5: the fight time, not the hp. A boss with a narrow
		# window (Горыныч, uptime 0.19) has fewer hp than his mini-boss but
		# takes longer; each side is read at its own uptime.
		var cfg: Dictionary = _tbl().ttk
		var row: Dictionary = Tune.table("bosses")[lb]
		var t := int(r.tier)
		var mini := MiniBoss.ttk_estimate(float(r.hp), t, Tune.f("tier_hp"), float(cfg.build_dps1) * float(cfg.uptime), float(cfg.dps_growth))
		var boss := MiniBoss.ttk_estimate(float(row.hp), t, Tune.f("tier_hp"), float(cfg.build_dps1) * float(row.get("uptime", cfg.uptime)) * float(row.get("live_k", 1.0)), float(cfg.dps_growth))
		assert_float(mini).override_failure_message("%s %.1f s vs %s %.1f s" % [id, mini, lb, boss]).is_less(boss)

func test_cone_hits() -> void:
	var m := Vector2(0, 0)
	assert_bool(MiniBoss.cone_hits(m, 1, 600.0, 0.35, Vector2(300, 0))).is_true()
	assert_bool(MiniBoss.cone_hits(m, 1, 600.0, 0.35, Vector2(-300, 0))).is_false()
	assert_bool(MiniBoss.cone_hits(m, -1, 600.0, 0.35, Vector2(-300, 0))).is_true()
	assert_bool(MiniBoss.cone_hits(m, 1, 600.0, 0.35, Vector2(700, 0))).is_false()
	assert_bool(MiniBoss.cone_hits(m, 1, 600.0, 0.35, Vector2(200, -200))).is_false()

func test_beam_hits_only_ahead_and_near_the_ray() -> void:
	var o := Vector2(0, -100)
	assert_bool(MiniBoss.beam_hits(o, 0.0, 30.0, Vector2(500, -80))).is_true()
	assert_bool(MiniBoss.beam_hits(o, 0.0, 30.0, Vector2(500, -20))).is_false()
	assert_bool(MiniBoss.beam_hits(o, 0.0, 30.0, Vector2(-500, -100))).is_false()

func test_grave_slab_hides_a_hero_behind_it() -> void:
	var slabs: Array[Vector3] = [Vector3(400.0, 70.0, 92.0)]
	# hero behind the slab, standing: head 64 px up, slab 92 px: hidden
	assert_bool(MiniBoss.behind_cover(0.0, Vector2(470, G), 64.0, slabs, G)).is_true()
	# in front of the slab: seen
	assert_bool(MiniBoss.behind_cover(0.0, Vector2(300, G), 64.0, slabs, G)).is_false()
	# jumping over it: seen
	assert_bool(MiniBoss.behind_cover(0.0, Vector2(470, G - 60.0), 64.0, slabs, G)).is_false()
	# standing inside the slab's own width does not count
	assert_bool(MiniBoss.behind_cover(0.0, Vector2(400, G), 64.0, slabs, G)).is_false()

func test_zone_columns() -> void:
	assert_array(MiniBoss.zone_xs("hero", [-100, 0, 100], 0.0, 500.0)).contains_exactly([400.0, 500.0, 600.0])
	assert_array(MiniBoss.zone_xs("self", [-150, 150], 300.0, 900.0)).contains_exactly([150.0, 450.0])
	assert_array(MiniBoss.zone_xs("self_to_hero", [100, 200], 300.0, 0.0)).contains_exactly([200.0, 100.0])

func test_sweep_is_rate_limited() -> void:
	assert_float(MiniBoss.sweep_to(0.0, 1.0, 0.5, 1.0)).is_equal_approx(0.5, 0.0001)
	assert_float(MiniBoss.sweep_to(0.0, 0.2, 0.5, 1.0)).is_equal_approx(0.2, 0.0001)
	assert_float(MiniBoss.sweep_to(0.0, -1.0, 0.5, 1.0)).is_equal_approx(-0.5, 0.0001)

func test_phase_two_below_the_mark_with_its_roar() -> void:
	var e := _boss("vodyanoy")
	e.hurt(Hit.make(Hit.Kind.STRIKE, e.max_hp * 0.4, e.position.x - 10.0, 0.0))
	assert_int(e.phase).is_equal(1)
	e.hurt(Hit.make(Hit.Kind.STRIKE, e.max_hp * 0.15, e.position.x - 10.0, 0.0))
	assert_int(e.phase).is_equal(2)
	assert_str(e.st).is_equal("roar")
	assert_str(e.line).is_equal(String(e.stats.lines.rage_2))

func _fight(id: String, p_seed: int, secs: float, p: int = 1) -> MiniBoss:
	var e := _boss(id, p_seed)
	e.introduced = true
	e.phase = p
	var dt := 1.0 / 60.0
	for i in int(secs * 60.0):
		e.think(dt, Vector2(700, G))
		e.anim += dt
	_clean(e)
	return e

func test_fight_uses_only_the_phase_moves_and_is_deterministic() -> void:
	for id in _ids():
		for p in [1, 2]:
			var a := _fight(id, 7, 25.0, p)
			var b := _fight(id, 7, 25.0, p)
			assert_array(a.attack_log).is_equal(b.attack_log)
			assert_int(a.attack_log.size()).override_failure_message("%s p%d attacks" % [id, p]).is_greater_equal(4)
			var allowed := MiniBoss.move_ids(a.stats.phases, p)
			for m in a.attack_log:
				assert_bool(m in allowed).is_true()

func test_veil_caps_the_light_and_ends() -> void:
	var e := _boss("metelitsa")
	e.start_move("veil", Vector2(700, G))
	for i in 120:
		e.think(1.0 / 60.0, Vector2(700, G))
	assert_float(e.light_cap()).is_greater(0.0)
	# hold the boss in a long roar so no new veil starts
	e.st = "roar"
	e.t = 999.0
	for i in 60 * 8:
		e.think(1.0 / 60.0, Vector2(700, G))
	assert_float(e.light_cap()).is_equal(0.0)
	_clean(e)

func test_zone_move_lays_a_telegraphed_column_at_the_hero() -> void:
	var e := _boss("vodyanoy")
	e.start_move("spout", Vector2(700, G))
	for i in 60:
		e.think(1.0 / 60.0, Vector2(700, G))
	var zs := e.hazards.filter(func(hz: Dictionary) -> bool: return hz.kind == "mzone")
	assert_int(zs.size()).is_equal(1)
	assert_float(float(zs[0].x)).is_equal_approx(700.0, 0.01)
	assert_bool(zs[0].hit).is_false()

## Every mini-boss of the pool ships in a release build: its row names a drawn
## sheet set whose sheets.json holds the form of its id, idle at least
## (Соловей was out of the pool until his sheet came).
func test_every_mini_boss_ships_with_a_sheet() -> void:
	for id in _ids():
		assert_bool(MiniBossRules.shippable(_tbl(), id, true)).override_failure_message(id + " has no sheet").is_true()
		var s := BossSheets.open(String(MiniBossRules.row(_tbl(), id).sheet))
		assert_bool(s.has(id, "idle")).override_failure_message(id + " lacks idle").is_true()

## The sets drawn in full keep every anim the fight asks for. Леший and
## Метелица are partial (the PC redraw order, art-requests/boss-redraw/PC_ORDER.md):
## add them here when their sheets land.
func test_full_sheet_sets_have_every_fight_anim() -> void:
	for id in ["vodyanoy", "solovey", "viy"]:
		var s := BossSheets.open(String(MiniBossRules.row(_tbl(), id).sheet))
		for a in ["idle", "move", "attack1", "attack2", "attack3", "death"]:
			assert_bool(s.has(id, a)).override_failure_message("%s lacks %s" % [id, a]).is_true()

# ---------------- platform chase gate (enemy-platform-chase.md §3.7) ----------------

func test_mini_boss_hops_only_between_moves_with_nothing_on_the_floor() -> void:
	var e := _boss("vodyanoy")
	e.introduced = true
	e.poster_t = 0.0
	e.st = "idle"
	assert_bool(e._hop_ok()).is_true()
	assert_str(e._hop_mode_of(e.hop_cfg())).is_equal("full")
	# A wave still running on its floor keeps it there.
	e.hazards.append({"kind": "mline", "x": 1100.0, "t": 1.0})
	assert_bool(e._hop_ok()).is_false()
	e.hazards.clear()
	# Mid-move (a wind-up) and before the intro it stays too.
	e.st = "spout_w"
	assert_bool(e._hop_ok()).is_false()
	e.st = "idle"
	e.introduced = false
	assert_bool(e._hop_ok()).is_false()
	_clean(e)
