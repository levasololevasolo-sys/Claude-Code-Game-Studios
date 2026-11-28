## Level critters (Critters): a critter sits still until the hero comes
## within critter_flee, then runs away from the hero and fades out.
extends GdUnitTestSuite

const SPEC: Dictionary = { "critter_flee": 150.0, "critter_speed": 200.0 }

func _one(kind: String) -> Critters:
	var c: Critters = auto_free(Critters.new())
	c.spec = SPEC
	c.items = [{ "name": "hare", "kind": kind, "h": 24.0, "pos": Vector2(500, 300), "home": Vector2(500, 300),
		"face": 1.0, "state": "idle", "t": 0.0, "f": 0, "a": 1.0, "vel": Vector2.ZERO }]
	return c

func test_far_hero_leaves_critter_sitting() -> void:
	var c := _one("ground")
	assert_int(c.step(0.1, Vector2(100, 300))).is_equal(0)
	assert_vector(c.items[0].pos).is_equal(Vector2(500, 300))

func test_near_hero_makes_ground_critter_run_away() -> void:
	# Arrange
	var c := _one("ground")
	# Act: hero on the left, close
	var n := c.step(0.1, Vector2(420, 300))
	# Assert: flees right (away), moved
	assert_int(n).is_equal(1)
	assert_float(c.items[0].pos.x).is_greater(500.0)

func test_fled_critter_fades_out_and_is_dropped() -> void:
	var c := _one("bird")
	c.step(0.1, Vector2(450, 300))
	for i in 20:
		c.step(0.1, null)
	assert_int(c.items.size()).is_equal(0)
