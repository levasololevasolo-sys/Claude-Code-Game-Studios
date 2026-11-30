## LD-9 QA: props (the chained oak, walls, nests, bushes, svetets targets)
## stand there already; the emerge rise never squashes them (the oak was left
## at the rise's first frame, scale (1.15, 0.12), when the rise did not finish).
extends GdUnitTestSuite

func test_emerge_skips_a_prop_and_leaves_its_scale() -> void:
	# Arrange
	var vfx: Vfx = auto_free(Vfx.new())
	var oak: OakPiece = auto_free(OakPiece.new())
	oak.prop = true
	# Act
	var made := vfx.emerge_fx(oak)
	# Assert
	assert_int(made).is_equal(0)
	assert_int(vfx._risers.size()).is_equal(0)
	assert_vector(oak.scale).is_equal(Vector2.ONE)
