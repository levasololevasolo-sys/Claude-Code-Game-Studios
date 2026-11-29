## А-6: BuildTint picks the dominant god and mixes its colour.
extends GdUnitTestSuite

func test_dominant_most_runes_wins() -> void:
	assert_str(BuildTint.dominant(["perun", "veles", "perun"])).is_equal("perun")

func test_dominant_tie_goes_to_the_latest_taken() -> void:
	assert_str(BuildTint.dominant(["perun", "veles"])).is_equal("veles")
	assert_str(BuildTint.dominant(["veles", "perun"])).is_equal("perun")

func test_dominant_ignores_rod_and_empty() -> void:
	assert_str(BuildTint.dominant(["rod", "", "rod"])).is_equal("")
	assert_str(BuildTint.dominant(["rod", "rod", "zhiva"])).is_equal("zhiva")

func test_dominant_respects_min_runes() -> void:
	assert_str(BuildTint.dominant(["perun", "veles"], 2)).is_equal("")
	assert_str(BuildTint.dominant(["perun", "perun"], 2)).is_equal("perun")

func test_tint_without_god_keeps_the_base() -> void:
	assert_object(BuildTint.tint(Color(0.5, 0.5, 0.5, 0.3), "", Color.RED, 0.6)).is_equal(Color(0.5, 0.5, 0.5, 0.3))

func test_tint_mixes_toward_the_god_and_keeps_alpha() -> void:
	var c := BuildTint.tint(Color(1, 1, 1, 0.4), "kupala", Color(1, 0, 0, 1), 0.5)
	assert_float(c.g).is_equal_approx(0.5, 0.0001)
	assert_float(c.r).is_equal_approx(1.0, 0.0001)
	assert_float(c.a).is_equal_approx(0.4, 0.0001)
