## ViewCull: the on-screen check props use to skip redraws off screen.
extends GdUnitTestSuite

func test_outside_a_tree_everything_is_near() -> void:
	# Arrange
	var n: Node2D = auto_free(Node2D.new())
	# Act
	var near := ViewCull.near(n, Rect2(1.0e6, 1.0e6, 10, 10), 0.0)
	# Assert
	assert_bool(near).is_true()

func test_critter_bounds_cover_every_home_and_the_flee_range() -> void:
	# Arrange
	var c: Critters = auto_free(Critters.new())
	c.spec = { "critter_flee": 100.0 }
	c.items = [{ "home": Vector2(0, 0) }, { "home": Vector2(500, -40) }]
	# Act
	var b := c._bounds()
	# Assert
	assert_bool(b.has_point(Vector2(0, 0))).is_true()
	assert_bool(b.has_point(Vector2(500, -40))).is_true()
	assert_bool(b.has_point(Vector2(-300, 0))).is_true()
