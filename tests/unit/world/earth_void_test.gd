## LevelArt.void_depth: rock fades into the void away from open space
## (QA review r2 item 2: the camera showed a wall of the earth tile).
extends GdUnitTestSuite

const GRID: Array[String] = [
	"#######",
	"#.....#",
	"#######",
	"#######",
	"#######",
]

func _solid(c: Vector2i) -> bool:
	return GRID[c.y][c.x] == "#"

func test_open_cells_are_zero() -> void:
	var d := LevelArt.void_depth(7, 5, _solid)
	assert_int(d[1 * 7 + 3]).is_equal(0)

func test_rock_face_is_one_and_deeper_grows() -> void:
	var d := LevelArt.void_depth(7, 5, _solid)
	assert_int(d[0 * 7 + 3]).is_equal(1)
	assert_int(d[2 * 7 + 3]).is_equal(1)
	assert_int(d[3 * 7 + 3]).is_equal(2)
	assert_int(d[4 * 7 + 3]).is_equal(3)

func test_corners_count_diagonally() -> void:
	var d := LevelArt.void_depth(7, 5, _solid)
	assert_int(d[0]).is_equal(1)

func test_depth_is_capped() -> void:
	var d := LevelArt.void_depth(7, 5, _solid, 2)
	assert_int(d[4 * 7 + 3]).is_equal(2)

func test_all_rock_is_cap() -> void:
	var d := LevelArt.void_depth(3, 3, func(_c: Vector2i) -> bool: return true)
	assert_int(d[4]).is_equal(LevelArt.VOID_CAP)
