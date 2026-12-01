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
