## TriBatch (perf ТЗ 29.11): the VFX triangle soup sent as one draw command.
extends GdUnitTestSuite

func test_disc_makes_one_triangle_per_segment() -> void:
	var b := TriBatch.new()
	b.disc(Vector2(10, 10), 4.0, Color.RED, 8)
	assert_int(b.triangles()).is_equal(8)

func test_clear_keeps_capacity_and_forgets_triangles() -> void:
	var b := TriBatch.new()
	b.rect(Rect2(0, 0, 4, 4), Color.WHITE)
	var cap := b.pts.size()
	b.clear()
	assert_int(b.triangles()).is_equal(0)
	assert_int(b.pts.size()).is_equal(cap)

func test_line_is_a_quad_of_the_given_width() -> void:
	var b := TriBatch.new()
	b.line(Vector2(0, 0), Vector2(10, 0), Color.WHITE, 2.0)
	assert_int(b.triangles()).is_equal(2)
	assert_float(b.pts[0].y).is_equal_approx(1.0, 0.0001)
	assert_float(b.pts[2].y).is_equal_approx(-1.0, 0.0001)

func test_zero_length_line_adds_nothing() -> void:
	var b := TriBatch.new()
	b.line(Vector2(3, 3), Vector2(3, 3), Color.WHITE, 2.0)
	assert_int(b.triangles()).is_equal(0)

func test_tex_rect_writes_uv_corners() -> void:
	var b := TriBatch.new(true)
	b.tex_rect(Rect2(0, 0, 8, 8), Color.WHITE)
	assert_int(b.triangles()).is_equal(2)
	assert_vector(b.uvs[2]).is_equal(Vector2(1, 1))

func test_ring_of_sixteen_segments_is_thirty_two_triangles() -> void:
	var b := TriBatch.new()
	b.arc(Vector2.ZERO, 10.0, 2.0, Color.WHITE, 16, 0.25)
	assert_int(b.triangles()).is_equal(32)

func test_tex_region_maps_the_uv_rect_and_mirrors() -> void:
	var b := TriBatch.new(true)
	b.tex_region(Rect2(0, 0, 8, 8), Rect2(1, 0, -1, 1), Color.WHITE)
	assert_int(b.triangles()).is_equal(2)
	assert_vector(b.uvs[0]).is_equal(Vector2(1, 0))
	assert_vector(b.uvs[2]).is_equal(Vector2(0, 1))
