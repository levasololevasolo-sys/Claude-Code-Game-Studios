## The look of the secondary weapons (SubFx; user 2026-12-01 «убрать
## затычки»): every kind has painted art, and the pure helpers turn and raise
## the pieces the way the shots fly and the traps stand.
extends GdUnitTestSuite

func test_every_flying_and_held_piece_has_painted_art() -> void:
	for id: String in SubFx.SHOT_PIECE:
		assert_bool(SubFx.has(String(SubFx.SHOT_PIECE[id]))).override_failure_message("no shot art for " + id).is_true()
	for id: String in SubFx.HELD_PIECE:
		assert_bool(SubFx.has(String(SubFx.HELD_PIECE[id]))).override_failure_message("no held art for " + id).is_true()

func test_every_subweapon_has_a_held_piece_and_an_icon() -> void:
	var subs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/subweapons.json"))
	for id: String in subs:
		if id.begins_with("_"):
			continue
		assert_bool(SubFx.HELD_PIECE.has(id)).override_failure_message("no held piece for " + id).is_true()
		assert_object(WeaponHud.icon(id)).override_failure_message("no icon for " + id).is_not_null()

func test_effect_art_is_present() -> void:
	for n: String in ["trap_open", "trap_shut", "spikes_high", "idol", "lightning_0", "lightning_3", "streak",
			"ring_glow", "blast", "smoke_0", "shard_0", "spark_0", "wind", "leaf", "bell"]:
		assert_bool(SubFx.has(n)).override_failure_message("missing " + n).is_true()

func test_turn_for_points_right_flyers_along_the_flight() -> void:
	assert_vector(SubFx.turn_for(Vector2(10, 0))).is_equal(Vector2(0, 0))
	var up_right := SubFx.turn_for(Vector2(1, -1))
	assert_float(up_right.x).is_equal_approx(-PI / 4.0, 0.0001)
	assert_float(up_right.y).is_equal(0.0)

func test_turn_for_mirrors_a_left_flyer_instead_of_flipping_it() -> void:
	var left := SubFx.turn_for(Vector2(-5, 0))
	assert_float(absf(left.x)).is_equal_approx(PI, 0.0001)
	assert_float(left.y).is_equal(1.0)

func test_rise_sink_rises_holds_and_sinks() -> void:
	assert_float(SubFx.rise_sink(0.0, 5.0, 0.2, 0.25).x).is_equal(0.0)
	var mid := SubFx.rise_sink(1.0, 5.0, 0.2, 0.25)
	assert_vector(mid).is_equal(Vector2(1.0, 1.0))
	var end := SubFx.rise_sink(5.0, 0.0, 0.2, 0.25)
	assert_float(end.y).is_equal(0.0)
	assert_float(end.x).is_less(1.0)

func test_cfg_reads_the_vfx_block_over_the_defaults() -> void:
	var c := SubFx.cfg()
	assert_float(float((c.len as Dictionary).arrow)).is_equal(float(((Tune.table("vfx").hero_sub as Dictionary).len as Dictionary).arrow))
	assert_bool((c.len as Dictionary).has("pot")).is_true()

func test_shot_glow_is_gold_not_a_threat_red() -> void:
	var g := SubFx.gold()
	assert_bool(g.g > 0.6 and g.r > g.b).is_true()

# Жезл-перескок (user 2026-12-02 «он просто появляется на секунду перед
# персонажем... что он делает непонятно»): a cast with a visible swing.

func test_wand_starts_raised_over_the_shoulder() -> void:
	var p := SubFx.wand_pose(0.0, Vector2(1, 0), 1, 84.0)
	assert_float((p.dir as Vector2).y).is_less(-0.8)  # the orb points up
	assert_float((p.tip as Vector2).y).is_less((p.at as Vector2).y)

func test_wand_points_the_orb_along_the_shot_at_the_thrust() -> void:
	var th := SubFx.f("wand_thrust")
	for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(1, -1).normalized(), Vector2(0.6, 0.8)]:
		var face := 1 if d.x >= 0.0 else -1
		var p := SubFx.wand_pose(th, d, face, 84.0)
		assert_float((p.dir as Vector2).dot(d)).override_failure_message("orb off the aim %s" % d).is_greater(0.99)
		assert_float(((p.tip as Vector2) - (p.at as Vector2)).normalized().dot(d)).is_greater(0.99)

func test_wand_pose_mirrors_for_a_hero_facing_left() -> void:
	for k: float in [0.0, 0.08, 0.3, 0.9]:
		var r := SubFx.wand_pose(k, Vector2(1, 0), 1, 84.0)
		var l := SubFx.wand_pose(k, Vector2(-1, 0), -1, 84.0)
		assert_float((l.tip as Vector2).x).is_equal_approx(-(r.tip as Vector2).x, 0.01)
		assert_float((l.tip as Vector2).y).is_equal_approx((r.tip as Vector2).y, 0.01)

func test_wand_draw_angle_turns_the_upright_art_onto_the_orb_direction() -> void:
	var p := SubFx.wand_pose(0.5, Vector2(1, 0), 1, 84.0)
	# the art stands upright (orb at the top, -y); turned by rot it must point along dir
	assert_float(Vector2(0, -1).rotated(float(p.rot)).dot(p.dir)).is_greater(0.999)
