## Breakables of a level room (LevelDecor): a swing rect through a whole piece
## smashes it once; a rect that misses leaves it whole.
extends GdUnitTestSuite

func _decor() -> LevelDecor:
	var d: LevelDecor = auto_free(LevelDecor.new())
	d.breakables = [["pot", Rect2(100, 60, 30, 40), false], ["crate", Rect2(300, 60, 40, 40), false]]
	return d

func test_swing_through_pot_smashes_it_once() -> void:
	# Arrange
	var d := _decor()
	# Act
	var first := d.smash([Rect2(90, 50, 40, 40)])
	var again := d.smash([Rect2(90, 50, 40, 40)])
	# Assert
	assert_int(first).is_equal(1)
	assert_int(again).is_equal(0)
	assert_bool(bool(d.breakables[0][2])).is_true()
	assert_bool(bool(d.breakables[1][2])).is_false()

func test_swing_that_misses_leaves_all_whole() -> void:
	var d := _decor()
	assert_int(d.smash([Rect2(0, 0, 20, 20)])).is_equal(0)
	assert_bool(bool(d.breakables[0][2])).is_false()
