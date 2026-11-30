## ForegroundBand.blade_points (review r4 ТЗ-GG-01): blade outlines whose edges
## sit on the centre line's normal, so no lean folds a blade over itself (the
## old x-only offset gave "triangulation failed" on leaning blades).
extends GdUnitTestSuite

## Signed doubled area of triangle a, b, c.
func _cross(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b - a).cross(c - a)

## Every convex piece the band draws (a quad per segment, the tip triangle) keeps
## one winding: true when none is folded or flat.
func _pieces_ok(pts: PackedVector2Array) -> bool:
	var n := (pts.size() - 1) / 2
	var sign0 := 0.0
	for s in n - 1:
		var r0 := pts[s]
		var r1 := pts[s + 1]
		var l1 := pts[2 * n - s - 1]
		var l0 := pts[2 * n - s]
		for t: float in [_cross(r0, r1, l1), _cross(r0, l1, l0), _cross(r1, l1, l0), _cross(r0, r1, l0)]:
			if absf(t) < 1e-6:
				return false
			if sign0 == 0.0:
				sign0 = signf(t)
			elif signf(t) != sign0:
				return false
	var tip := _cross(pts[n - 1], pts[n], pts[n + 1])
	return absf(tip) > 1e-6 and (sign0 == 0.0 or signf(tip) == sign0)

func test_blade_points_any_lean_never_folds() -> void:
	# Arrange: 5000 seeded combinations over the band's ranges and past them
	# (the band leans a blade at most 0.95 rad: a snag branch).
	var bad := 0
	for i in 5000:
		var lean := (ForegroundBand.hash01(i, 7, 1) - 0.5) * 2.4
		var hh := lerpf(1.0, 220.0, ForegroundBand.hash01(i, 7, 2))
		var w := lerpf(2.0, 12.0, ForegroundBand.hash01(i, 7, 3))
		var steps := 2 + int(ForegroundBand.hash01(i, 7, 4) * 9.0)
		# Act
		var pts := ForegroundBand.blade_points(Vector2(100, 1086), hh, lean, w, steps)
		# Assert (counted, one assert below)
		if pts.size() != 2 * steps + 1 or not _pieces_ok(pts):
			bad += 1
	assert_int(bad).is_equal(0)

func test_blade_points_straight_blade_matches_x_offset() -> void:
	# Arrange / Act: lean 0, the old look (edges ± half width along x).
	var pts := ForegroundBand.blade_points(Vector2(0, 0), 60.0, 0.0, 6.0, 6)
	# Assert: root right edge at +3, root left edge at -3, tip on the axis.
	assert_vector(pts[0]).is_equal_approx(Vector2(3, 0), Vector2(0.001, 0.001))
	assert_vector(pts[12]).is_equal_approx(Vector2(-3, 0), Vector2(0.001, 0.001))
	assert_vector(pts[6]).is_equal_approx(Vector2(0, -60), Vector2(0.001, 0.001))

func test_blade_points_under_one_px_is_just_the_base() -> void:
	var pts := ForegroundBand.blade_points(Vector2(5, 5), 0.5, 0.3, 6.0, 6)
	assert_int(pts.size()).is_equal(1)

func test_blade_points_snag_lean_old_offset_folded() -> void:
	# The case the review found: a snag branch leaning 0.95 rad. With the old
	# x-only edges the right edge crosses the centre line; the new outline holds.
	var pts := ForegroundBand.blade_points(Vector2(0, 0), 40.0, 0.95, 9.0, 6)
	assert_bool(_pieces_ok(pts)).is_true()

func test_visible_range_moves_only_on_step_change() -> void:
	# Redraw trigger: the range is the same within one step of travel.
	var a := ForegroundBand.visible_range(100.0, 1920.0, 45.45)
	var b := ForegroundBand.visible_range(120.0, 1920.0, 45.45)
	var c := ForegroundBand.visible_range(150.0, 1920.0, 45.45)
	assert_that(a).is_equal(b)
	assert_that(a).is_not_equal(c)
