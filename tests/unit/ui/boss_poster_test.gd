## БС-3: the boss poster fades in, holds, fades out; every boss has its art and row.
extends GdUnitTestSuite

func test_alpha_at_fades_in_holds_and_fades_out() -> void:
	assert_float(BossPoster.alpha_at(0.0, 2.6, 0.35)).is_equal(0.0)
	assert_float(BossPoster.alpha_at(0.35, 2.6, 0.35)).is_equal_approx(1.0, 0.001)
	assert_float(BossPoster.alpha_at(1.5, 2.6, 0.35)).is_equal_approx(1.0, 0.001)
	assert_float(BossPoster.alpha_at(2.4, 2.6, 0.35)).is_equal_approx(0.5, 0.001)
	assert_float(BossPoster.alpha_at(2.6, 2.6, 0.35)).is_equal(0.0)

func test_every_boss_has_poster_row_and_art() -> void:
	for id: String in ["kikimora", "likho", "morena", "gorynych", "koschei"]:
		var row: Dictionary = (Tune.table("bosses").get(id, {}) as Dictionary).get("poster", {})
		assert_str(String(row.get("nick", ""))).is_not_empty()
		assert_str(String(row.get("line", ""))).is_not_empty()
		assert_str(BossPoster.art_path(id)).is_not_empty()

