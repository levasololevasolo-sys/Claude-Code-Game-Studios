## БС-3: the boss poster fades in, holds, fades out; every boss has its art and row.
extends GdUnitTestSuite

func test_alpha_at_fades_in_holds_and_fades_out() -> void:
	assert_float(BossPoster.alpha_at(0.0, 2.6, 0.35)).is_equal(0.0)
	assert_float(BossPoster.alpha_at(0.35, 2.6, 0.35)).is_equal_approx(1.0, 0.001)
	assert_float(BossPoster.alpha_at(1.5, 2.6, 0.35)).is_equal_approx(1.0, 0.001)
	assert_float(BossPoster.alpha_at(2.4, 2.6, 0.35)).is_equal_approx(0.5, 0.001)
	assert_float(BossPoster.alpha_at(2.6, 2.6, 0.35)).is_equal(0.0)

func test_every_boss_has_poster_row_and_art() -> void:
	for id: String in ["kikimora", "likho", "morena", "gorynych", "koschei", "yaga"]:
		var row: Dictionary = (Tune.table("bosses").get(id, {}) as Dictionary).get("poster", {})
		assert_str(String(row.get("nick", ""))).is_not_empty()
		assert_str(String(row.get("line", ""))).is_not_empty()
		assert_str(BossPoster.art_path(id)).override_failure_message("no poster art for " + id).is_not_empty()

## Б12: every boss whose stats carry a poster row ships its picture, so no
## poster comes up as a plaque with no one on it.
func test_every_poster_row_has_its_picture() -> void:
	for id: String in Tune.table("bosses"):
		var b: Variant = Tune.table("bosses")[id]
		if b is Dictionary and (b as Dictionary).has("poster"):
			assert_str(BossPoster.art_path(id)).override_failure_message("no poster art for " + id).is_not_empty()

