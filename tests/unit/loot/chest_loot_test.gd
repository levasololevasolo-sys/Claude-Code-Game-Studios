## Chest grades stay economy-neutral and their gifts follow loot.json
## (design/gdd/loot-and-chests.md §3.3, AC 1-4).
extends GdUnitTestSuite

func _g() -> Dictionary:
	return Tune.table("loot").grades

func test_mean_multiplier_is_one_at_every_tier_and_turn() -> void:
	for tier in range(1, 6):
		for navi in [0, 1, 3, 7]:
			var w := ChestLoot.weights(tier, navi, _g())
			var tot := 0.0
			var ev := 0.0
			for k: String in w:
				tot += float(w[k])
				ev += float(w[k]) * ChestLoot.norm_mult(k, tier, navi, _g())
			assert_float(ev / tot).is_equal_approx(1.0, 0.0001)

func test_better_grades_give_more() -> void:
	for tier in range(1, 6):
		var p := ChestLoot.norm_mult(ChestLoot.PLAIN, tier, 0, _g())
		var s := ChestLoot.norm_mult(ChestLoot.STURDY, tier, 0, _g())
		var o := ChestLoot.norm_mult(ChestLoot.ORNATE, tier, 0, _g())
		assert_bool(p < s and s < o).is_true()

func test_later_tiers_and_navi_turns_hold_more_ornate_chests() -> void:
	assert_float(float(ChestLoot.weights(5, 0, _g()).ornate)).is_greater(float(ChestLoot.weights(1, 0, _g()).ornate))
	assert_float(float(ChestLoot.weights(1, 3, _g()).ornate)).is_greater(float(ChestLoot.weights(1, 0, _g()).ornate))
	# the shift is capped
	assert_float(float(ChestLoot.weights(1, 99, _g()).ornate)).is_equal(6.0 + float(_g().navi_cap))

func test_roll_grade_follows_the_weights() -> void:
	assert_str(ChestLoot.roll_grade(0.0, 1, 0, _g())).is_equal(ChestLoot.PLAIN)
	assert_str(ChestLoot.roll_grade(0.69, 1, 0, _g())).is_equal(ChestLoot.PLAIN)
	assert_str(ChestLoot.roll_grade(0.71, 1, 0, _g())).is_equal(ChestLoot.STURDY)
	assert_str(ChestLoot.roll_grade(0.95, 1, 0, _g())).is_equal(ChestLoot.ORNATE)
	assert_str(ChestLoot.roll_grade(0.9999, 5, 0, _g())).is_equal(ChestLoot.ORNATE)

func test_scaled_keeps_the_mean_exact() -> void:
	# base 3 × 1.3 = 3.9: 90% of the rolls give 4, 10% give 3
	var sum := 0
	for i in 1000:
		sum += ChestLoot.scaled(3.0, 1.3, (i + 0.5) / 1000.0)
	assert_float(sum / 1000.0).is_equal_approx(3.9, 0.002)
	assert_int(ChestLoot.scaled(18.0, 1.0, 0.99)).is_equal(18)

func test_spot_u_is_stable_and_in_range() -> void:
	var a := ChestLoot.spot_u(42, Vector2(300, 600))
	assert_float(a).is_equal(ChestLoot.spot_u(42, Vector2(300, 600)))
	assert_float(a).is_between(0.0, 1.0)
	assert_float(a).is_not_equal(ChestLoot.spot_u(43, Vector2(300, 600)))

func test_extras_only_where_the_table_allows() -> void:
	var ex: Dictionary = Tune.table("loot").extras
	assert_dict(ChestLoot.extras(ChestLoot.PLAIN, [0.0, 0.0, 0.0], ex)).contains_keys(["light", "heal"])
	assert_bool(ChestLoot.extras(ChestLoot.PLAIN, [0.0, 0.0, 0.0], ex).has("heart")).is_false()
	assert_dict(ChestLoot.extras(ChestLoot.ORNATE, [0.0, 0.0, 0.0], ex)).contains_keys(["light", "heal", "heart"])
	assert_dict(ChestLoot.extras(ChestLoot.ORNATE, [0.99, 0.99, 0.99], ex)).is_empty()
	assert_int(int(ChestLoot.extras(ChestLoot.ORNATE, [1.0, 1.0, 0.1], ex).heart)).is_equal(1)
