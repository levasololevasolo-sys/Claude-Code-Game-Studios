## Fork gates are picked with the interact button at the door, and the hero goes
## through the door with a fade (owner request 2026-12-01): where the hero comes
## out past the opening, and the black curve of the passage.
extends GdUnitTestSuite

const WALK: float = 0.25
const OUT: float = 0.3
const HOLD: float = 0.12
const INN: float = 0.35

func _cells(a: Vector2i, step: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in 4:
		out.append(a + step * i)
	return out

func test_past_socket_left_goes_left_of_the_opening() -> void:
	# an L socket: a column of 4 cells at x 32, rows 4..7
	assert_vector(Vector2(LevelFlow.past_socket("L0", _cells(Vector2i(32, 4), Vector2i(0, 1)), 3))).is_equal(Vector2(29, 6))

func test_past_socket_right_goes_right() -> void:
	assert_vector(Vector2(LevelFlow.past_socket("R1", _cells(Vector2i(63, 13), Vector2i(0, 1)), 3))).is_equal(Vector2(66, 15))

func test_past_socket_bottom_goes_down_and_top_goes_up() -> void:
	var row := _cells(Vector2i(6, 17), Vector2i(1, 0))
	assert_vector(Vector2(LevelFlow.past_socket("B0", row, 3))).is_equal(Vector2(8, 20))
	assert_vector(Vector2(LevelFlow.past_socket("T0", row, 3))).is_equal(Vector2(8, 14))

func test_past_socket_without_cells_is_origin() -> void:
	assert_vector(Vector2(LevelFlow.past_socket("L0", [] as Array[Vector2i], 3))).is_equal(Vector2.ZERO)

func test_passage_starts_clear_and_ends_clear() -> void:
	assert_float(DoorPassage.black_at(0.0, WALK, OUT, HOLD, INN)).is_equal(0.0)
	assert_float(DoorPassage.black_at(WALK + OUT + HOLD + INN + 0.01, WALK, OUT, HOLD, INN)).is_equal(0.0)

func test_passage_is_black_while_the_next_room_is_built() -> void:
	assert_float(DoorPassage.black_at(WALK + OUT, WALK, OUT, HOLD, INN)).is_equal(1.0)
	assert_float(DoorPassage.black_at(WALK + OUT + HOLD * 0.5, WALK, OUT, HOLD, INN)).is_equal(1.0)

func test_passage_darkens_then_lightens_monotonically() -> void:
	var prev := 0.0
	var t := 0.0
	while t <= WALK + OUT:
		var a := DoorPassage.black_at(t, WALK, OUT, HOLD, INN)
		assert_bool(a >= prev).is_true()
		prev = a
		t += 0.02
	prev = 1.0  # full black between the two ramps
	t = WALK + OUT + HOLD
	while t <= WALK + OUT + HOLD + INN:
		var a := DoorPassage.black_at(t, WALK, OUT, HOLD, INN)
		assert_bool(a <= prev).is_true()
		prev = a
		t += 0.02

func test_tuning_has_the_passage_timings() -> void:
	var lv := Tune.data.get("level", {}) as Dictionary
	for k: String in ["door_pass_walk", "door_pass_out", "door_pass_hold", "door_pass_in"]:
		assert_float(float(lv.get(k, -1.0))).is_greater(0.0)
