## Inked rings (InkStroke): wobble, pressure and gaps stay in their bounds.
extends GdUnitTestSuite

func test_ring_radius_stays_inside_the_wobble_band() -> void:
	for i in 64:
		var a := TAU * float(i) / 64.0
		var rr := InkStroke.ring_radius(100.0, a, 0.05, 1234)
		assert_float(rr).is_between(95.0, 105.0)

func test_ring_radius_without_wobble_is_the_circle() -> void:
	assert_float(InkStroke.ring_radius(80.0, 1.0, 0.0, 7)).is_equal_approx(80.0, 0.0001)

func test_ring_is_closed_the_same_at_zero_and_tau() -> void:
	assert_float(InkStroke.ring_radius(100.0, 0.0, 0.05, 99)).is_equal_approx(InkStroke.ring_radius(100.0, TAU, 0.05, 99), 0.001)

func test_pressure_stays_inside_its_band() -> void:
	for i in 64:
		var k := InkStroke.pressure_k(TAU * float(i) / 64.0, 0.6, 42)
		assert_float(k).is_between(0.7, 1.3)

func test_gaps_cover_a_small_share_of_the_ring() -> void:
	var n := 0
	for i in 56:
		if InkStroke.in_gap(i, 56, 3, 5):
			n += 1
	assert_int(n).is_between(1, 3)

func test_no_gaps_when_gaps_is_zero() -> void:
	for i in 56:
		assert_bool(InkStroke.in_gap(i, 56, 0, 5)).is_false()

# GG-01 (r4 package 5): no ring segment is a self-crossing polygon.
func test_ring_segments_triangulate_for_small_radii() -> void:
	var s := InkStroke.cfg()
	var bad := 0
	var r := 1.5
	while r <= 20.0:
		for i in InkStroke.SEGMENTS:
			var a0 := TAU * float(i) / InkStroke.SEGMENTS
			var a1 := TAU * float(i + 1) / InkStroke.SEGMENTS
			var r0 := InkStroke.ring_radius(r, a0, float(s.wobble), 7)
			var r1 := InkStroke.ring_radius(r, a1, float(s.wobble), 7)
			var w0 := 10.0 * float(s.ink_k) * InkStroke.pressure_k(a0, float(s.pressure), 7) * 0.5
			var w1 := 10.0 * float(s.ink_k) * InkStroke.pressure_k(a1, float(s.pressure), 7) * 0.5
			var poly := InkStroke.ring_segment(Vector2(100, 100), Vector2.from_angle(a0), Vector2.from_angle(a1), r0, r1, w0, w1)
			if Geometry2D.triangulate_polygon(poly).is_empty():
				bad += 1
		r += 0.5
	assert_int(bad).is_equal(0)

func test_ring_segment_wide_stroke_is_a_triangle_to_the_centre() -> void:
	var poly := InkStroke.ring_segment(Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, 3.0, 3.0, 5.0, 5.0)
	assert_int(poly.size()).is_equal(3)
	assert_vector(poly[0]).is_equal(Vector2.ZERO)
