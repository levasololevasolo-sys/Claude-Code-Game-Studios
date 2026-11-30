extends GdUnitTestSuite

## ElevationDress.find: which rock of a grid gets painted pillars and blocks.

func _grid(lines: Array) -> Callable:
	return func(c: Vector2i) -> bool: return String(lines[c.y])[c.x] == "#"

func _find(lines: Array) -> Array:
	return ElevationDress.find(String(lines[0]).length(), lines.size(), _grid(lines))

func test_find_lone_column_on_floor_is_pillar_with_open_top() -> void:
	# Arrange
	var g := [
		"#........#",
		"#...#....#",
		"#...#....#",
		"#...#....#",
		"##########",
	]
	# Act
	var out := _find(g)
	# Assert
	assert_int(out.size()).is_equal(1)
	assert_str(String(out[0].kind)).is_equal("pillar")
	assert_object(out[0].rect).is_equal(Rect2i(4, 1, 1, 3))
	assert_bool(out[0].top_open).is_true()
	assert_bool(out[0].bottom_open).is_false()

func test_find_column_hanging_from_ceiling_has_closed_top_open_bottom() -> void:
	var g := [
		"##########",
		"#.....##.#",
		"#.....##.#",
		"#........#",
		"##########",
	]
	var out := _find(g)
	assert_int(out.size()).is_equal(1)
	assert_object(out[0].rect).is_equal(Rect2i(6, 1, 2, 2))
	assert_bool(out[0].top_open).is_false()
	assert_bool(out[0].bottom_open).is_true()

func test_find_wide_raised_rock_is_block() -> void:
	var g := [
		"#..........#",
		"#..#####...#",
		"############",
	]
	var out := _find(g)
	assert_int(out.size()).is_equal(1)
	assert_str(String(out[0].kind)).is_equal("block")
	assert_object(out[0].rect).is_equal(Rect2i(3, 1, 5, 1))

func test_find_floor_and_walls_touching_the_edge_are_not_dressed() -> void:
	var g := [
		"#........#",
		"##.......#",
		"##########",
	]
	assert_array(_find(g)).is_empty()

func test_find_single_cell_nub_is_not_dressed() -> void:
	var g := [
		"#........#",
		"#....#...#",
		"##########",
	]
	assert_array(_find(g)).is_empty()

func test_find_column_wider_on_top_splits_into_block_and_pillar() -> void:
	var g := [
		"#.........#",
		"#..####...#",
		"#...##....#",
		"#...##....#",
		"###########",
	]
	var out := _find(g)
	assert_int(out.size()).is_equal(2)
	assert_str(String(out[0].kind)).is_equal("block")
	assert_object(out[0].rect).is_equal(Rect2i(3, 1, 4, 1))
	assert_str(String(out[1].kind)).is_equal("pillar")
	assert_object(out[1].rect).is_equal(Rect2i(4, 2, 2, 2))
	assert_bool(out[1].top_open).is_false()
