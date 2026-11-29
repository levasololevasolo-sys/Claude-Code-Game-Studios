## Late laws of the витки Нави (design/gdd/navi-turns.md laws 13, 16, 18, 20,
## §3.4а, §3.7, F7, F9, AC 13-15): the pure rules of NaviLateLaws — identity
## below each law's виток, the rules themselves, the mini-boss multipliers.
## Numbers come from navi.json (Navi.table()), the source the game reads.
extends GdUnitTestSuite

func _t() -> Dictionary:
	return Navi.table()

func _rng(s: int = 7) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func after_test() -> void:
	Navi.level = 0

# ---------------- identity below each law ----------------

func test_laws_off_below_their_vitok() -> void:
	var t := _t()
	assert_bool(Navi.behaviour_on_at("rise_again", 12, t)).is_false()
	assert_bool(Navi.behaviour_on_at("rise_again", 13, t)).is_true()
	assert_bool(NaviLateLaws.hazards_on(0, t)).is_false()
	assert_bool(NaviLateLaws.hazards_on(15, t)).is_false()
	assert_bool(NaviLateLaws.hazards_on(16, t)).is_true()
	assert_bool(NaviLateLaws.wander_on(17, t)).is_false()
	assert_bool(NaviLateLaws.wander_on(18, t)).is_true()
	assert_bool(NaviLateLaws.ambush_on(19, t)).is_false()
	assert_bool(NaviLateLaws.ambush_on(20, t)).is_true()

func test_mini_boss_identity_at_vitok_0_and_no_move_below_move_from() -> void:
	var t := _t()
	for id in ["vodyanoy", "leshy", "metelitsa", "solovey", "viy"]:
		assert_float(NaviLateLaws.mini_fix(id, "hp", 0, t)).is_equal(1.0)
		assert_float(NaviLateLaws.mini_fix(id, "dmg", 0, t)).is_equal(1.0)
		var from := int(NaviLateLaws.mini_row(id, t).move_from)
		assert_bool(NaviLateLaws.mini_move(id, from - 1, t).is_empty()).is_true()
		assert_bool(NaviLateLaws.mini_move(id, from, t).is_empty()).is_false()

func test_mini_move_from_spread_is_4_6_9_13_16() -> void:
	var t := _t()
	var got: Array = []
	for id in ["vodyanoy", "leshy", "metelitsa", "solovey", "viy"]:
		got.append(int(NaviLateLaws.mini_row(id, t).move_from))
	assert_array(got).is_equal([4, 6, 9, 13, 16])

# ---------------- law 13: rise_again (F9) ----------------

func test_rise_due_only_when_on_unused_and_not_a_finisher() -> void:
	var p := Navi.behaviour("rise_again")
	assert_bool(NaviLateLaws.rise_due(true, false, false, p)).is_true()
	assert_bool(NaviLateLaws.rise_due(false, false, false, p)).is_false()
	assert_bool(NaviLateLaws.rise_due(true, true, false, p)).is_false()
	assert_bool(NaviLateLaws.rise_due(true, false, true, p)).is_false()

func test_rise_hp_is_30_percent_of_max() -> void:
	assert_float(NaviLateLaws.rise_hp(50.0, Navi.behaviour("rise_again"))).is_equal_approx(50.0 * float(Navi.behaviour("rise_again").rise_hp), 0.0001)
	assert_float(float(Navi.behaviour("rise_again").rise_hp)).is_equal_approx(0.3, 0.0001)  # balance pass 4

func test_any_blow_breaks_the_body_but_a_status_tick_does_not() -> void:
	var p := Navi.behaviour("rise_again")
	assert_bool(NaviLateLaws.body_breaks(Hit.Kind.STRIKE, p)).is_true()
	assert_bool(NaviLateLaws.body_breaks(Hit.Kind.PROJECTILE, p)).is_true()
	assert_bool(NaviLateLaws.body_breaks(Hit.Kind.TICK, p)).is_false()

# ---------------- law 16: room_hazards ----------------

func test_entry_point_of_each_side() -> void:
	var r := Rect2(0, 0, 1280, 720)  # 2x2 modules of 16x9 cells of 40 px
	assert_vector(NaviLateLaws.entry_point(r, "L1", 16, 9, 40.0)).is_equal(Vector2(0, 540))
	assert_vector(NaviLateLaws.entry_point(r, "R0", 16, 9, 40.0)).is_equal(Vector2(1280, 180))
	assert_vector(NaviLateLaws.entry_point(r, "T1", 16, 9, 40.0)).is_equal(Vector2(960, 0))
	assert_vector(NaviLateLaws.entry_point(r, "B0", 16, 9, 40.0)).is_equal(Vector2(320, 720))

func test_patches_at_most_n_never_near_entry_or_spawn_never_overlapping() -> void:
	var cfg := NaviLateLaws.hazards_cfg(_t())
	var cands: Array = []
	for x in range(0, 2400, 40):
		cands.append(Vector2(x, 600))
	var entry := Vector2(0, 580)
	var spawns := [Vector2(1200, 600)]
	for s in 20:
		var out := NaviLateLaws.place_patches(cands, entry, spawns, [], cfg, _rng(s))
		assert_int(out.size()).is_equal(int(cfg.n))
		for c in out:
			assert_float(c.distance_to(entry) - float(cfg.w) * 0.5).is_greater_equal(float(cfg.min_dist_entry))
			assert_float(c.distance_to(spawns[0]) - float(cfg.w) * 0.5).is_greater_equal(float(cfg.min_dist_spawn))
		assert_float(out[0].distance_to(out[1])).is_greater_equal(float(cfg.w))

func test_no_room_means_fewer_patches() -> void:
	var cfg := NaviLateLaws.hazards_cfg(_t())
	var cands: Array = [Vector2(100, 600), Vector2(200, 600)]
	assert_int(NaviLateLaws.place_patches(cands, Vector2(0, 600), [], [], cfg, _rng()).size()).is_equal(0)

func test_patch_avoids_water_pit_and_fire_spots() -> void:
	var cfg := NaviLateLaws.hazards_cfg(_t())
	var c := Vector2(1000, 600)
	assert_bool(NaviLateLaws.patch_ok(c, Vector2(0, 600), [], [], cfg)).is_true()
	assert_bool(NaviLateLaws.patch_ok(c, Vector2(0, 600), [], [Vector2(1050, 600)], cfg)).is_false()

func test_patch_slows_the_hero_inside_only() -> void:
	var cfg := NaviLateLaws.hazards_cfg(_t())
	var patches := [{ "at": Vector2(1000, 600), "burn": 0.0 }]
	var inside := NaviLateLaws.hero_mults(Vector2(1030, 600), patches, cfg, 40.0)
	assert_float(float(inside.slow)).is_equal_approx(float(cfg.slow), 0.0001)
	assert_float(float(inside.jump)).is_equal_approx(float(cfg.jump_mult), 0.0001)
	var out := NaviLateLaws.hero_mults(Vector2(1200, 600), patches, cfg, 40.0)
	assert_float(float(out.slow)).is_equal(1.0)
	assert_float(float(out.jump)).is_equal(1.0)

func test_flare_burns_a_patch_for_burn_time_then_it_slows_again() -> void:
	var cfg := NaviLateLaws.hazards_cfg(_t())
	var patches := [{ "at": Vector2(1000, 600), "burn": 0.0 }, { "at": Vector2(3000, 600), "burn": 0.0 }]
	assert_int(NaviLateLaws.burn(patches, Vector2(1000, 600), float(cfg.flare_r), cfg)).is_equal(1)
	assert_float(float(patches[0].burn)).is_equal(float(cfg.burn_time))
	assert_float(float(NaviLateLaws.hero_mults(Vector2(1000, 600), patches, cfg, 40.0).slow)).is_equal(1.0)
	patches[0].burn = 0.0
	assert_float(float(NaviLateLaws.hero_mults(Vector2(1000, 600), patches, cfg, 40.0).slow)).is_equal_approx(float(cfg.slow), 0.0001)

func test_jump_speed_for_85_percent_height() -> void:
	assert_float(NaviLateLaws.jump_speed_mult(0.85)).is_equal_approx(sqrt(0.85), 0.0001)
	assert_float(NaviLateLaws.jump_speed_mult(1.0)).is_equal(1.0)

func test_blocked_rooms() -> void:
	var cfg := NaviLateLaws.hazards_cfg(_t())
	for tag in ["boss", "mini_boss", "shrine", "first_run"]:
		assert_bool(NaviLateLaws.blocked([tag], cfg)).is_true()
	assert_bool(NaviLateLaws.blocked([], cfg)).is_false()

# ---------------- law 18: wander ----------------

func test_next_land_and_the_last_takes_the_first() -> void:
	var locs := Tune.table("locations")
	assert_int(NaviLateLaws.next_tier(1, locs)).is_equal(2)
	assert_int(NaviLateLaws.next_tier(4, locs)).is_equal(5)
	assert_int(NaviLateLaws.next_tier(5, locs)).is_equal(1)

func test_wander_pool_is_the_next_land_without_spot_kinds_or_own_kinds() -> void:
	var locs := Tune.table("locations")
	var table := Tune.table("enemies")
	for tier in NaviLateLaws.tiers(locs):
		var pool := NaviLateLaws.wander_pool(tier, locs, table)
		assert_bool(pool.is_empty()).is_false()
		var nxt: Array = (locs[str(NaviLateLaws.next_tier(tier, locs))] as Dictionary).roster
		var own: Array = (locs[str(tier)] as Dictionary).roster
		for id in pool:
			assert_bool(id in nxt).is_true()
			assert_bool(id in own).is_false()
			assert_str(String((table[id] as Dictionary).get("spot", ""))).is_equal("")
	assert_bool("sosulnik" in NaviLateLaws.wander_pool(2, locs, table)).is_false()
	assert_bool("bognitsa" in NaviLateLaws.wander_pool(5, locs, table)).is_false()

func test_intro_room_always_gets_a_wanderer() -> void:
	var cfg := NaviLateLaws.wander_cfg(_t())
	assert_bool(NaviLateLaws.room_gets(int(cfg.intro_room), { "intro_room": 1, "weight_mult": 0.0 }, 0.99)).is_true()
	assert_bool(NaviLateLaws.room_gets(2, { "intro_room": 1, "weight_mult": 0.0 }, 0.0)).is_false()
	assert_bool(NaviLateLaws.room_gets(2, cfg, 0.5)).is_true()

func test_wanderer_never_takes_an_elite_place() -> void:
	assert_int(NaviLateLaws.wander_slot(["a", "b", "c"], [2])).is_equal(1)
	assert_int(NaviLateLaws.wander_slot(["a", "b"], [])).is_equal(1)
	assert_int(NaviLateLaws.wander_slot(["a"], [0])).is_equal(-1)

func test_wander_pick_skips_support_in_a_small_pack() -> void:
	var table := { "vodyanitsa": { "pack_role": "support" }, "wolf": { "pack_role": "fodder" } }
	var pool: Array[String] = ["vodyanitsa", "wolf"]
	for s in 10:
		assert_str(NaviLateLaws.wander_pick(pool, 2, table, { "pack_support_min": 3 }, _rng(s))).is_equal("wolf")

func test_wander_rng_leaves_the_room_stream_alone() -> void:
	var room := _rng(99)
	var before := room.state
	NaviLateLaws.wander_rng(room.seed).randf()
	assert_int(room.state).is_equal(before)

# ---------------- law 20: ambush ----------------

func test_ambush_needs_min_room_and_distance_from_entry() -> void:
	var p := Navi.behaviour("ambush")
	var far := float(p.min_dist_entry) + 50.0
	var cands := [{ "i": 0, "at": Vector2(far, 0), "ok": true }, { "i": 1, "at": Vector2(far + 100, 0), "ok": true },
		{ "i": 2, "at": Vector2(far + 200, 0), "ok": true }, { "i": 3, "at": Vector2(10, 0), "ok": true }]
	assert_int(NaviLateLaws.ambush_pick(cands, int(p.min_room) - 1, Vector2.ZERO, p, _rng()).size()).is_equal(0)
	for s in 10:
		var got := NaviLateLaws.ambush_pick(cands, 4, Vector2.ZERO, p, _rng(s))
		assert_int(got.size()).is_equal(int(p.per_room))
		assert_bool(3 in got).is_false()

func test_ambush_skips_kinds_without_the_habit() -> void:
	var p := Navi.behaviour("ambush")
	var cands := [{ "i": 0, "at": Vector2(900, 0), "ok": false }, { "i": 1, "at": Vector2(950, 0), "ok": true },
		{ "i": 2, "at": Vector2(990, 0), "ok": false }]
	assert_array(NaviLateLaws.ambush_pick(cands, 3, Vector2.ZERO, p, _rng())).is_equal([1])

func test_ambush_rises_by_distance_time_or_hit() -> void:
	var p := Navi.behaviour("ambush")
	assert_bool(NaviLateLaws.ambush_rises(float(p.trigger_r) + 1.0, 0.0, false, p)).is_false()
	assert_bool(NaviLateLaws.ambush_rises(float(p.trigger_r), 0.0, false, p)).is_true()
	assert_bool(NaviLateLaws.ambush_rises(9999.0, float(p.max_hide), false, p)).is_true()
	assert_bool(NaviLateLaws.ambush_rises(9999.0, 0.0, true, p)).is_true()

# ---------------- mini-bosses (F7) ----------------

func test_mini_multipliers_replace_the_plain_step() -> void:
	var t := _t()
	var n := 10
	var m := Navi.mini_mult_at("vodyanoy", n, t)
	assert_float(float(m.hp)).is_equal_approx(1.15, 0.0001)  # balance pass 3: hp_per_level 0.04 -> 0.015
	assert_float(float(m.dmg)).is_equal_approx(1.35, 0.0001)
	assert_float(NaviLateLaws.mini_fix("vodyanoy", "hp", n, t) * Navi.mult_at("boss_hp", n, t)).is_equal_approx(1.15, 0.0001)
	assert_float(NaviLateLaws.mini_fix("vodyanoy", "dmg", n, t) * Navi.mult_at("enemy_dmg", n, t)).is_equal_approx(1.35, 0.0001)

func test_phases_with_adds_the_move_at_mean_weight_without_touching_the_source() -> void:
	var ph := [{ "moves": [["a", 30], ["b", 10]] }, { "moves": [["a", 40]] }]
	var out := NaviLateLaws.phases_with(ph, "n")
	assert_array((out[0] as Dictionary).moves[2]).is_equal(["n", 20.0])
	assert_array((out[1] as Dictionary).moves[1]).is_equal(["n", 40.0])
	assert_int(((ph[0] as Dictionary).moves as Array).size()).is_equal(2)

func test_krug_ring_has_one_gap() -> void:
	var xs := NaviLateLaws.ring_xs(1000.0, 8, 100.0, 3)
	assert_int(xs.size()).is_equal(7)
	assert_bool(xs.has(1000.0 - 50.0)).is_false()  # index 3 of 8 sits at hx - 0.5 w
	assert_bool(xs.has(1000.0 + 50.0)).is_true()

func test_mgla_path_marches_toward_the_hero() -> void:
	assert_array(NaviLateLaws.path_xs(1000.0, 400.0, 3, 140.0)).is_equal([860.0, 720.0, 580.0])

func test_omut_pulls_on_the_ground_inside_r_only() -> void:
	var p := { "r": 220.0, "pull": 110.0 }
	assert_float(NaviLateLaws.omut_pull(900.0, 1000.0, false, p, 0.5)).is_equal_approx(55.0, 0.0001)
	assert_float(NaviLateLaws.omut_pull(900.0, 1000.0, true, p, 0.5)).is_equal(0.0)
	assert_float(NaviLateLaws.omut_pull(700.0, 1000.0, false, p, 0.5)).is_equal(0.0)

func test_veki_burns_only_the_open_grounded_hero() -> void:
	assert_bool(NaviLateLaws.veki_hits(false, false)).is_true()
	assert_bool(NaviLateLaws.veki_hits(true, false)).is_false()
	assert_bool(NaviLateLaws.veki_hits(false, true)).is_false()
