## Painted health bars (HpBarArt, user 2026-12-02 «хп босса и мобов нужно
## сделать красивыми»): the frame's slices tile the bar with no gap, the ends
## keep their shape at any length, and the ghost of the lost part holds, then
## drains, and never lags a heal.
extends GdUnitTestSuite

const HOLD: float = 0.45
const RATE: float = 0.9
const DT: float = 1.0 / 60.0

func test_every_bar_has_its_three_layers() -> void:
	for n: String in ["mob", "mini", "boss"]:
		var r := HpBarArt.row(n)
		assert_bool(r.is_empty()).override_failure_message(n).is_false()
		for part in ["back", "fill", "front"]:
			assert_bool(ResourceLoader.exists(String(r.get(part, "")))).override_failure_message("%s %s" % [n, part]).is_true()

func test_slices_tile_the_frame_without_gaps() -> void:
	for n: String in ["mob", "mini", "boss"]:
		var r := HpBarArt.row(n)
		for fill: Rect2 in [Rect2(100, 50, 960, 24), Rect2(-30, -60, 60, 4.7), Rect2(0, 0, 300, 30)]:
			var sl := HpBarArt.slices(r, fill)
			var fr := HpBarArt.frame_rect(r, fill)
			assert_float(float(sl[0][2])).is_equal_approx(fr.position.x, 0.01)
			assert_float(float(sl[sl.size() - 1][3])).is_equal_approx(fr.end.x, 0.01)
			for i in range(1, sl.size()):
				assert_float(float(sl[i][2])).is_equal_approx(float(sl[i - 1][3]), 0.01)
				assert_float(float(sl[i][0])).is_equal_approx(float(sl[i - 1][1]), 0.01)
			# the fill spans exactly from the left end to the right end
			assert_float(float(sl[1][2])).is_equal_approx(fill.position.x, 0.01)
			assert_float(float(sl[3][3])).is_equal_approx(fill.end.x, 0.01)

func test_ends_and_centre_keep_their_shape_at_any_length() -> void:
	var r := HpBarArt.row("boss")
	var s := 24.0 / float((r.fill_rect as Array)[3])
	for w in [500.0, 960.0, 1500.0]:
		var sl := HpBarArt.slices(r, Rect2(0, 0, w, 24))
		for i in [0, 2, 4]:
			var src_w := float(sl[i][1]) - float(sl[i][0])
			var dst_w := float(sl[i][3]) - float(sl[i][2])
			assert_float(dst_w).is_equal_approx(src_w * s, 0.01)

func test_natural_fill_keeps_the_texture_aspect() -> void:
	var r := HpBarArt.row("mob")
	var fr: Array = r.fill_rect
	var f := HpBarArt.natural_fill(r, 60.0, Vector2(0, -80))
	assert_float(f.size.x / f.size.y).is_equal_approx(float(fr[2]) / float(fr[3]), 0.001)
	assert_float(f.get_center().y).is_equal_approx(-80.0, 0.001)
	var fy := HpBarArt.frame_rect(r, f)
	assert_float(fy.size.x / fy.size.y).is_equal_approx(float(r.size[0]) / float(r.size[1]), 0.01)

func test_ghost_holds_after_a_hit_then_drains_to_the_health() -> void:
	var g := Vector3(1.0, 0.0, 1.0)
	g = HpBarArt.lag_step(g.x, g.y, g.z, 0.6, DT, HOLD, RATE)
	assert_float(g.x).is_equal_approx(1.0, 0.0001)
	assert_float(g.y).is_equal_approx(HOLD, 0.0001)
	var t := 0.0
	while t < HOLD - DT * 2.0:
		g = HpBarArt.lag_step(g.x, g.y, g.z, 0.6, DT, HOLD, RATE)
		t += DT
	assert_float(g.x).is_equal_approx(1.0, 0.0001)
	for i in 120:
		g = HpBarArt.lag_step(g.x, g.y, g.z, 0.6, DT, HOLD, RATE)
	assert_float(g.x).is_equal_approx(0.6, 0.0001)

func test_a_new_hit_restarts_the_hold() -> void:
	var g := HpBarArt.lag_step(1.0, 0.0, 1.0, 0.8, DT, HOLD, RATE)
	for i in 20:
		g = HpBarArt.lag_step(g.x, g.y, g.z, 0.8, DT, HOLD, RATE)
	g = HpBarArt.lag_step(g.x, g.y, g.z, 0.5, DT, HOLD, RATE)
	assert_float(g.x).is_equal_approx(1.0, 0.0001)
	assert_float(g.y).is_equal_approx(HOLD, 0.0001)

func test_a_heal_pulls_the_ghost_up_at_once() -> void:
	var g := HpBarArt.lag_step(0.4, 0.2, 0.4, 0.7, DT, HOLD, RATE)
	assert_float(g.x).is_equal_approx(0.7, 0.0001)
	assert_float(g.y).is_equal_approx(0.0, 0.0001)
