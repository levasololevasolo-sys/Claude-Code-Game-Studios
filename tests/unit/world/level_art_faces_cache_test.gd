## LevelArt.faces_of: the rock faces of a level are found once and kept on the
## level (hang of 2026-12-02 «зайти в Навь»: every room's _draw scanned the
## whole grid, 6-8 s in one frame on a 40-50 room level).
extends GdUnitTestSuite

## A LevelRoom over `rows` (top row first), never added to the tree.
func _lr(rows: Array) -> LevelRoom:
	var lr: LevelRoom = auto_free(LevelRoom.new())
	lr.cell = 40.0
	lr.grid = PackedStringArray(rows)
	lr.rows = rows.size()
	lr.cols = String(rows[0]).length()
	lr.mw = lr.cols
	lr.mh = lr.rows
	lr.level = {"rooms": [{"i": 0, "x": 0, "y": 0, "w": 1, "h": 1}]}
	return lr

const STEP: Array = [
	"##########",
	"#........#",
	"#........#",
	"#....#####",
	"#....#####",
	"##########",
]

func test_faces_of_matches_faces() -> void:
	# Arrange
	var lr := _lr(STEP)
	# Act
	var cached := LevelArt.faces_of(lr)
	# Assert
	assert_array(cached).is_equal(LevelArt.faces(lr))
	assert_int(cached.size()).is_greater(0)

func test_faces_of_scans_the_grid_once_per_level() -> void:
	# Arrange
	var lr := _lr(STEP)
	var first := LevelArt.faces_of(lr)
	# Act: the grid is not read again, so a changed grid leaves the faces as found
	lr.grid = PackedStringArray(["##########", "##########", "##########", "##########", "##########", "##########"])
	var second := LevelArt.faces_of(lr)
	# Assert
	assert_bool(is_same(first, second)).is_true()
	assert_array(second).is_not_empty()

func test_faces_of_is_per_level() -> void:
	# Arrange
	var a := _lr(STEP)
	var b := _lr(["######", "#....#", "######"])
	# Act
	var fa := LevelArt.faces_of(a)
	var fb := LevelArt.faces_of(b)
	# Assert
	assert_array(fb).is_equal(LevelArt.faces(b))
	assert_bool(is_same(fa, fb)).is_false()
