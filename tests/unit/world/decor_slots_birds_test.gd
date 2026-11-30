## LR-25 dress slots per room kind, LR-26 night-bird flocks.
extends GdUnitTestSuite

const SPEC: Dictionary = { "dress_slots": { "open": [3, 6], "cave": [2, 4], "link": [1, 2] }, "birds_every": [20, 40] }

func test_slot_range_by_room_kind_and_size() -> void:
	assert_object(LevelDecor.slot_range({ "kind": "hall", "band": 0, "w": 2, "h": 1 }, SPEC)).is_equal(Vector2i(6, 12))
	assert_object(LevelDecor.slot_range({ "kind": "hall", "band": 1, "w": 1, "h": 1 }, SPEC)).is_equal(Vector2i(2, 4))
	assert_object(LevelDecor.slot_range({ "kind": "link", "band": 1, "w": 1, "h": 1 }, SPEC)).is_equal(Vector2i(1, 2))

func test_budget_fills_a_bare_room_up_to_the_minimum() -> void:
	# Arrange: two runs that by length alone would get nothing
	# Act
	var out := LevelDecor.budget([0, 0], [10, 4], 3, 6)
	# Assert: three pieces, the long run takes more
	assert_int(int(out[0]) + int(out[1])).is_equal(3)
	assert_int(int(out[0])).is_greater(int(out[1]))

func test_budget_cuts_a_crowded_room_to_the_maximum() -> void:
	var out := LevelDecor.budget([5, 2], [40, 16], 2, 4)
	assert_int(int(out[0]) + int(out[1])).is_equal(4)

func test_budget_never_crowds_a_short_run() -> void:
	# a 3-cell run holds one piece at most; the minimum cannot be reached
	var out := LevelDecor.budget([0], [3], 3, 6)
	assert_int(int(out[0])).is_equal(1)

func test_birds_wait_twenty_to_forty_seconds() -> void:
	assert_float(NightBirds.next_wait(SPEC, 0.0)).is_equal(20.0)
	assert_float(NightBirds.next_wait(SPEC, 0.999)).is_equal_approx(40.0, 0.05)

func test_flock_enters_from_the_side_it_flies_from() -> void:
	# Arrange
	var view := Rect2(0, 0, 1000, 600)
	# Act
	var f := NightBirds.flock(view, 7, -1.0, 170.0, 0.5)
	# Assert: seven birds, right of the view, flying left, in the upper half
	assert_int(f.size()).is_equal(7)
	for b: Dictionary in f:
		assert_float((b.pos as Vector2).x).is_greater(1000.0)
		assert_float((b.vel as Vector2).x).is_less(0.0)
		assert_float((b.pos as Vector2).y).is_less(300.0)
