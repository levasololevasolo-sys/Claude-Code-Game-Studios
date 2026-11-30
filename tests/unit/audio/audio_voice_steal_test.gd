## ТЗ-SN-04: when every player is busy, a new sound takes over the least
## important one (the oldest among equals) and is dropped when all busy players
## carry something more important. A telegraph is never cut for a footstep.
extends GdUnitTestSuite

const AudioScript := preload("res://src/core/audio.gd")

func _cfg() -> Dictionary:
	return AudioScript.load_config(AudioScript.CONFIG_PATH)

func test_lowest_priority_is_taken() -> void:
	assert_int(AudioScript.steal_index([3, 0, 2], [5.0, 0.1, 9.0], 2)).is_equal(1)

func test_oldest_among_equals() -> void:
	assert_int(AudioScript.steal_index([0, 0, 0], [0.2, 0.9, 0.5], 1)).is_equal(1)

func test_more_important_sounds_are_not_cut() -> void:
	assert_int(AudioScript.steal_index([3, 3, 3], [1.0, 1.0, 1.0], 0)).is_equal(-1)
	assert_int(AudioScript.steal_index([2, 3], [1.0, 1.0], 1)).is_equal(-1)

func test_telegraph_takes_over_an_older_telegraph() -> void:
	assert_int(AudioScript.steal_index([3, 3], [0.4, 1.2], 3)).is_equal(1)

func test_empty_pool_has_nothing_to_take() -> void:
	assert_int(AudioScript.steal_index([], [], 3)).is_equal(-1)

func test_every_state_sound_is_a_telegraph() -> void:
	var cfg := _cfg()
	for kind: String in cfg.states:
		for st: String in cfg.states[kind]:
			var id := String(cfg.states[kind][st])
			assert_int(AudioScript.prio_of(cfg, id)).override_failure_message("%s.%s -> %s" % [kind, st, id]).is_equal(3)

func test_steps_are_lowest_and_default_is_one() -> void:
	var cfg := _cfg()
	for surface: String in cfg.surfaces:
		assert_int(AudioScript.prio_of(cfg, String(cfg.surfaces[surface]))).is_equal(0)
	assert_int(AudioScript.prio_of(cfg, "no_such_sound")).is_equal(1)
	assert_int(AudioScript.prio_of({"sounds": {"x": {"prio": 9}}}, "x")).is_equal(3)
