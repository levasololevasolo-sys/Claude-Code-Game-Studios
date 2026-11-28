## RunState.from_dict holds the hero's hp to the game's maximum (bot review
## 2026-11-28: a test driver's hp 1e6 leaked into a real save and showed 1000000/100).
extends GdUnitTestSuite

func test_from_dict_huge_hp_clamped_to_player_hp() -> void:
	# Arrange
	var d := { "hp": 1.0e6, "max_hp": 1.0e6, "tier": 2 }
	# Act
	var r := RunState.from_dict(d)
	# Assert
	assert_float(r.max_hp).is_equal(Tune.f("player_hp"))
	assert_float(r.hp).is_equal(Tune.f("player_hp"))

func test_from_dict_normal_hp_kept() -> void:
	var r := RunState.from_dict({ "hp": 42.0, "max_hp": 100.0 })
	assert_float(r.hp).is_equal(42.0)

func test_clamp_hp_nan_gives_fallback() -> void:
	assert_float(RunState.clamp_hp(NAN, 100.0, 77.0)).is_equal(77.0)

func test_clamp_hp_negative_is_zero() -> void:
	assert_float(RunState.clamp_hp(-5.0, 100.0, 100.0)).is_equal(0.0)
