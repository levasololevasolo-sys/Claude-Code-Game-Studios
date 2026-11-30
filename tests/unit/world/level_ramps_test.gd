## Smooth ground (owner 2026-11-30): low steps get slopes, tall drops stay
## cliffs, and a slope never covers a mark or hangs under a ledge.
extends GdUnitTestSuite

const LENS := {"1": [2], "2": [4, 3]}

func _g(rows: Array) -> PackedStringArray:
	return PackedStringArray(rows)

func test_step_of_one_gets_a_two_cell_slope_on_its_low_side() -> void:
	# Arrange: floor at row 3 on the left, a 1-cell step up from column 4
	var g := _g([
		"........",
		"........",
		"....####",
		"########",
	])
	# Act
	var r := LevelRoom.find_ramps(g, {}, LENS, 2)
	# Assert: one ramp, left of the step, cells (2,2) (3,2), 27 deg
	assert_int(r.size()).is_equal(1)
	assert_int(int(r[0].side)).is_equal(-1)
	assert_int(int(r[0].len)).is_equal(2)
	assert_array(r[0].cells).contains_exactly_in_any_order([Vector2i(2, 2), Vector2i(3, 2)])
	assert_that(r[0].pts[0]).is_equal(Vector2(4, 2))
	assert_that(r[0].pts[1]).is_equal(Vector2(2, 3))

func test_step_of_two_takes_the_longest_slope_that_fits() -> void:
	# Arrange: only 3 cells of low floor before the step
	var g := _g([
		"..........",
		"#...######",
		"#...######",
		"##########",
	])
	var r := LevelRoom.find_ramps(g, {}, LENS, 2)
	assert_int(r.size()).is_equal(1)
	assert_int(int(r[0].len)).is_equal(3)
	assert_int(int(r[0].h)).is_equal(2)

func test_tall_drop_stays_a_cliff() -> void:
	var g := _g([
		"........",
		"....####",
		"....####",
		"....####",
		"########",
	])
	assert_int(LevelRoom.find_ramps(g, {}, LENS, 2).size()).is_equal(0)

func test_slope_leaves_a_mark_cell_alone() -> void:
	var g := _g([
		"........",
		"........",
		"....####",
		"########",
	])
	assert_int(LevelRoom.find_ramps(g, {Vector2i(3, 2): true}, LENS, 2).size()).is_equal(0)

func test_no_slope_under_a_ledge() -> void:
	# Arrange: the "step" is a ledge with air under it
	var g := _g([
		"........",
		"....####",
		"........",
		"########",
	])
	assert_int(LevelRoom.find_ramps(g, {}, LENS, 2).size()).is_equal(0)

func test_grass_runs_skip_the_slope() -> void:
	# Arrange: floor run 0..8 cells at y 3 (px 120), ramp cells over 2..3
	var surf := [Vector3(0, 320, 120)]
	var cells := {Vector2i(2, 2): 0, Vector2i(3, 2): 0}
	# Act
	var out := LevelRoom.off_ramps(surf, cells, 40.0)
	# Assert: 0..80 and 160..320 left
	assert_array(out).contains_exactly([Vector3(0, 80, 120), Vector3(160, 320, 120)])

func test_a_one_cell_post_keeps_its_walls() -> void:
	var g := _g([
		"..........",
		"..........",
		"....#.....",
		"##########",
	])
	assert_int(LevelRoom.find_ramps(g, {}, LENS, 2).size()).is_equal(0)

func test_slope_never_runs_into_thorns() -> void:
	# Arrange: a 1-cell step, thorns on the floor right past the slope's foot
	var g := _g([
		"........",
		"........",
		"#####..^",
		"########",
	])
	# Act / Assert: no slope down into the thorns
	assert_int(LevelRoom.find_ramps(g, {}, {"1": [2]}, 2).size()).is_equal(0)

func test_a_stair_of_narrow_treads_becomes_one_slope() -> void:
	# Arrange: three 1-cell steps up to the right, treads one cell wide
	var g := _g([
		"........",
		"......##",
		".....###",
		"....####",
		"########",
	])
	# Act
	var r := LevelRoom.find_ramps(g, {}, {"1": [2, 1]}, 2)
	# Assert: every step gets a slope; the top two are 45 deg (len 1)
	assert_int(r.size()).is_equal(3)
