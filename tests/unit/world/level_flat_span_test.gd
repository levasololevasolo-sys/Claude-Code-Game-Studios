## A ground piece wider than a cell (a navi patch, 140 px) lies only on a flat
## span: navi-late found a patch half over bog water, and the hero standing in
## its half sank into the bog and out of the patch.
extends GdUnitTestSuite

func _at(rows: Array) -> Callable:
	var g := PackedStringArray(rows)
	return func(c: Vector2i) -> String:
		if c.y < 0 or c.y >= g.size() or c.x < 0 or c.x >= g[c.y].length():
			return "#"
		return g[c.y][c.x]

func test_flat_span_on_plain_floor_is_true() -> void:
	var at := _at([
		"........",
		"........",
		"########",
	])
	assert_bool(LevelRoom.flat_span(at, {}, Vector2i(3, 1), 2)).is_true()

func test_flat_span_reaching_bog_water_is_false() -> void:
	# Arrange: the floor turns to bog two cells right of the centre
	var at := _at([
		"........",
		"........",
		"#####~~~",
	])
	# Act / Assert
	assert_bool(LevelRoom.flat_span(at, {}, Vector2i(3, 1), 2)).is_false()
	assert_bool(LevelRoom.flat_span(at, {}, Vector2i(2, 1), 2)).is_true()

func test_flat_span_over_a_drop_is_false() -> void:
	var at := _at([
		"........",
		"........",
		"####....",
		"########",
	])
	assert_bool(LevelRoom.flat_span(at, {}, Vector2i(2, 1), 2)).is_false()

func test_flat_span_beside_a_ramp_is_false() -> void:
	var at := _at([
		"........",
		"........",
		"########",
	])
	assert_bool(LevelRoom.flat_span(at, {Vector2i(5, 2): 0}, Vector2i(3, 1), 2)).is_false()
