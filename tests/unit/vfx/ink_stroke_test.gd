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
