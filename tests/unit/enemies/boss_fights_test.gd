## Pure rules of the unique boss fights (design/gdd/boss-fights.md §3-§4, §8).
extends GdUnitTestSuite

const VIEW := Rect2(0, 0, 1280, 720)

# ---- Горыныч ----

func test_gorynych_sides_for_phase_adds_one_head_per_phase() -> void:
	assert_array(GorynychBoss.sides_for(1)).is_equal([1])
	assert_array(GorynychBoss.sides_for(2)).is_equal([1, -1])
	assert_array(GorynychBoss.sides_for(3)).is_equal([1, -1, 0])

func test_gorynych_rest_pos_peeks_in_from_the_edge() -> void:
	var p := GorynychBoss.rest_pos(VIEW, 1, 640.0, 210.0, 250.0, 640.0)
	assert_float(p.x).is_equal(1280.0 - 210.0)
	assert_float(p.y).is_equal(390.0)
	var top := GorynychBoss.rest_pos(VIEW, 0, 640.0, 210.0, 250.0, 500.0)
	assert_float(top.x).is_equal(500.0)

func test_gorynych_breath_span_grows_from_the_edge() -> void:
	var s := GorynychBoss.breath_span(1280.0, -1, 600.0, 0.5)
	assert_vector(s).is_equal(Vector2(980.0, 1280.0))
	assert_vector(GorynychBoss.breath_span(0.0, 1, 600.0, 2.0)).is_equal(Vector2(0.0, 600.0))

func test_gorynych_offscreen_warn_is_at_least_the_rule() -> void:
	# §3.0: every attack from beyond the frame is telegraphed >= 0.8 s
	var row: Dictionary = Tune.row("bosses", "gorynych")
	assert_float(float(row.get("offscreen_warn", 0.0))).is_greater_equal(0.8)

func test_gorynych_warning_left_never_negative() -> void:
	assert_float(GorynychBoss.warning_left(1.5, 0.8)).is_equal(0.0)
	assert_float(GorynychBoss.warning_left(0.3, 0.8)).is_equal_approx(0.5, 0.0001)

# ---- Баба Яга ----

func test_yaga_leg_for_front_leg_is_toward_face() -> void:
	assert_int(YagaBoss.leg_for(900.0, 800.0, 1)).is_equal(1)
	assert_int(YagaBoss.leg_for(700.0, 800.0, 1)).is_equal(0)

func test_yaga_hut_down_only_when_both_legs_broken() -> void:
	assert_bool(YagaBoss.hut_down([0.0, 5.0] as Array[float])).is_false()
	assert_bool(YagaBoss.hut_down([0.0, 0.0] as Array[float])).is_true()

func test_yaga_stupa_dmg_reduced_in_the_air() -> void:
	assert_float(YagaBoss.stupa_dmg(20.0, true, 0.2)).is_equal(20.0)
	assert_float(YagaBoss.stupa_dmg(20.0, false, 0.2)).is_equal_approx(4.0, 0.0001)

func test_yaga_series_len_stays_in_range() -> void:
	assert_int(YagaBoss.series_len(0.0, 2, 3)).is_equal(2)
	assert_int(YagaBoss.series_len(0.999, 2, 3)).is_equal(3)
	assert_int(YagaBoss.series_len(1.0, 2, 3)).is_equal(3)

# ---- Кикимора ----

func test_kikimora_ripple_step_caps_speed() -> void:
	assert_float(KikimoraBoss.ripple_step(0.0, 500.0, 200.0, 0.5)).is_equal(100.0)
	assert_float(KikimoraBoss.ripple_step(490.0, 500.0, 200.0, 0.5)).is_equal(500.0)

func test_kikimora_grab_misses_a_hero_in_the_air() -> void:
	assert_bool(KikimoraBoss.grab_hits(500.0, Vector2(520.0, 640.0), 640.0, 90.0, 120.0)).is_true()
	assert_bool(KikimoraBoss.grab_hits(500.0, Vector2(520.0, 480.0), 640.0, 90.0, 120.0)).is_false()

func test_kikimora_strand_xs_alternate_around_the_hero() -> void:
	var xs := KikimoraBoss.strand_xs(600.0, 3, 150.0, 0.0, 0.0)
	assert_array(xs).is_equal([600.0, 750.0, 450.0])

# ---- Лихо ----

func test_likho_noise_of_roll_is_quieter_than_jump() -> void:
	var row: Dictionary = Tune.row("bosses", "likho")
	assert_float(LikhoBoss.noise_of("roll", row)).is_less(LikhoBoss.noise_of("jump", row))
	assert_float(LikhoBoss.noise_of("nothing", row)).is_equal(0.0)

# ---- Морена ----

func test_morena_decoy_xs_stay_in_room() -> void:
	var xs := MorenaBoss.decoy_xs(100.0, 300.0, 1600.0, 80.0)
	for x in xs:
		assert_float(x).is_between(80.0, 1520.0)

func test_morena_cold_step_warms_near_fire() -> void:
	assert_float(MorenaBoss.cold_step(0.5, true, 0.1, 0.3, 1.0)).is_equal_approx(0.2, 0.0001)
	assert_float(MorenaBoss.cold_step(0.95, false, 0.1, 0.3, 1.0)).is_equal(1.0)

# ---- Кощей ----

func test_koschei_chain_runs_chest_to_needle() -> void:
	assert_str(KoscheiBoss.next_stage("chest")).is_equal("hare")
	assert_str(KoscheiBoss.next_stage("duck")).is_equal("egg")
	assert_str(KoscheiBoss.next_stage("egg")).is_equal("needle")
	assert_str(KoscheiBoss.next_stage("needle")).is_equal("")

func test_koschei_immortal_until_needle() -> void:
	assert_float(KoscheiBoss.koschei_dmg(30.0, 2, false, 2.0)).is_equal(0.0)
	assert_float(KoscheiBoss.koschei_dmg(30.0, 2, true, 2.0)).is_equal(60.0)
	assert_float(KoscheiBoss.koschei_dmg(30.0, 3, false, 2.0)).is_equal(30.0)

func test_koschei_walls_stop_at_min_gap() -> void:
	var e := KoscheiBoss.wall_step(0.0, 1600.0, true, 120.0, 620.0, 1600.0, 100.0)
	assert_float(e.y - e.x).is_equal_approx(620.0, 0.001)
	var o := KoscheiBoss.wall_step(490.0, 1110.0, false, 180.0, 0.0, 1600.0, 100.0)
	assert_vector(o).is_equal(Vector2(0.0, 1600.0))

func test_koschei_hare_turns_at_the_wall() -> void:
	assert_int(KoscheiBoss.hare_dir(1000.0, 800.0, 1600.0, 80.0)).is_equal(1)
	assert_int(KoscheiBoss.hare_dir(1550.0, 800.0, 1600.0, 80.0)).is_equal(-1)

# ---- sheets ----

func test_boss_sheets_frame_at_loops_or_holds() -> void:
	assert_int(BossSheets.frame_at(1.0, 4, 6.0, true)).is_equal(2)
	assert_int(BossSheets.frame_at(5.0, 4, 6.0, false)).is_equal(3)
	assert_int(BossSheets.frame_at(-1.0, 4, 6.0, true)).is_equal(0)

func test_gorynych_fire_tint_greens_the_first_head_and_keeps_the_middle_orange() -> void:
	var t1 := GorynychBoss.fire_tint(1)
	assert_bool(t1.g > t1.r and t1.b < t1.r).is_true()
	assert_object(GorynychBoss.fire_tint(2)).is_equal(Color.WHITE)
	var t3 := GorynychBoss.fire_tint(3)
	assert_bool(t3.r > t3.g and is_equal_approx(t3.g, t3.b)).is_true()

func test_gorynych_neck_bones_pin_both_ends_and_wave_between() -> void:
	var root := Vector2(1400, 500)
	var tip := Vector2(900, 300)
	var bend := Vector2(1150, 250)
	var b := GorynychBoss.neck_bones(root, bend, tip, 8, 0.3, 30.0, 1.0, 0.5)
	assert_int(b.size()).is_equal(9)
	assert_bool(b[0].is_equal_approx(root)).is_true()
	assert_bool(b[8].is_equal_approx(tip)).is_true()
	var still := GorynychBoss.neck_bones(root, bend, tip, 8, 0.3, 0.0, 1.0, 0.5)
	assert_bool(b[4].distance_to(still[4]) > 1.0).is_true()

func test_gorynych_neck_recoil_pushes_the_head_end_more_than_the_body_end() -> void:
	var still := GorynychBoss.neck_bones(Vector2(0, 0), Vector2(300, 0), Vector2(600, 0), 10, 0.0, 0.0, 1.0, 0.0)
	var hit := GorynychBoss.neck_bones(Vector2(0, 0), Vector2(300, 0), Vector2(600, 0), 10, 0.0, 0.0, 1.0, 0.0, 60.0, Vector2(1, 0))
	assert_float(hit[7].x - still[7].x).is_greater(hit[2].x - still[2].x)
	assert_float(hit[0].x).is_equal_approx(0.0, 0.001)

func test_gorynych_neck_edges_keep_the_back_on_top_both_ways() -> void:
	var right := PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(200, 0)])
	var left := PackedVector2Array([Vector2(200, 0), Vector2(100, 0), Vector2(0, 0)])
	for bones: PackedVector2Array in [right, left]:
		var e := GorynychBoss.neck_edges(bones, 40.0, 1.0, 0.0, 0.0, 1.0)
		for i in 3:
			assert_float(e[0][i].y).is_less(e[1][i].y)

func test_gorynych_neck_is_thicker_at_the_body() -> void:
	assert_float(GorynychBoss.neck_thick(0.0, 1.25, 0.0, 0.0, 1.0)).is_equal_approx(1.25, 0.001)
	assert_float(GorynychBoss.neck_thick(1.0, 1.25, 0.0, 0.0, 1.0)).is_equal_approx(1.0, 0.001)

func test_gorynych_neck_u_counts_tiles_from_the_head() -> void:
	var u := GorynychBoss.neck_u(PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(50, 0)]), 10.0)
	assert_float(u[2]).is_equal_approx(0.0, 0.001)
	assert_float(u[1]).is_equal_approx(2.0, 0.001)
	assert_float(u[0]).is_equal_approx(5.0, 0.001)

func test_gorynych_jet_quad_widens_from_the_mouth_to_the_ground() -> void:
	var q := GorynychBoss.jet_quad(Vector2(0, 0), Vector2(0, 300), 20.0, 80.0)
	assert_float(q[0].distance_to(q[3])).is_equal_approx(20.0, 0.01)
	assert_float(q[1].distance_to(q[2])).is_equal_approx(80.0, 0.01)

func test_gorynych_breath_rears_back_then_thrusts_forward() -> void:
	var rear := GorynychBoss.pose_offset("breath_w", 0.0, 0.9, 0.9, 1, 0.0)
	assert_float(rear.x).is_greater(30.0)
	assert_float(rear.y).is_less(-20.0)
	var thrust := GorynychBoss.pose_offset("breath", 1.2, 1.3, 1.0 / 12.0, 1, 0.0)
	assert_float(thrust.x).is_less(-55.0)
	var held := GorynychBoss.pose_offset("breath", 0.3, 1.3, 1.0, 1, 0.0)
	assert_float(held.x).is_between(-30.0, -10.0)
	assert_bool(GorynychBoss.pose_offset("rest", 0.0, 0.0, 1.0, 1, 0.0) == Vector2.ZERO).is_true()

func test_neck_thick_flares_into_the_head_cut_only_at_the_end() -> void:
	# Arrange: thin throat (flare 1.6 x at the head) over the last 20%
	var mid := GorynychBoss.neck_thick(0.5, 2.0, 0.0, 0.0, 1.0, 1.6, 0.2)
	var throat := GorynychBoss.neck_thick(0.8, 2.0, 0.0, 0.0, 1.0, 1.6, 0.2)
	var head := GorynychBoss.neck_thick(1.0, 2.0, 0.0, 0.0, 1.0, 1.6, 0.2)
	# Assert: thick at the body, thinnest just before the head, widening into the cut
	assert_float(GorynychBoss.neck_thick(0.0, 2.0, 0.0, 0.0, 1.0, 1.6, 0.2)).is_equal_approx(2.0, 0.001)
	assert_float(mid).is_equal_approx(1.5, 0.001)
	assert_float(throat).is_equal_approx(1.2, 0.001)
	assert_float(head).is_equal_approx(1.6, 0.001)
