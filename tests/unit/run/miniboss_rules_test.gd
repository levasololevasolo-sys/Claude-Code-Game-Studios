## The dangerous door (redesign-plan БС-1) and the knight's tiers (У-14):
## src/run/miniboss_rules.gd. Pure rules on fixture tables.
extends GdUnitTestSuite

func _tbl() -> Dictionary:
	return { "door": { "pref_fork": 1 }, "knight": { "tiers": [1, 2] },
		"defaults": { "rest": 0.9, "w": 10 },
		"a": { "tier": 1, "w": 99 }, "b": { "tier": 3 } }

func test_id_for_tier_and_row_over_defaults() -> void:
	assert_str(MiniBossRules.id_for_tier(_tbl(), 1)).is_equal("a")
	assert_str(MiniBossRules.id_for_tier(_tbl(), 2)).is_equal("")
	var r := MiniBossRules.row(_tbl(), "a")
	assert_float(float(r.rest)).is_equal(0.9)
	assert_int(int(r.w)).is_equal(99)
	assert_dict(MiniBossRules.row(_tbl(), "door")).is_empty()

func test_door_once_per_location() -> void:
	assert_bool(MiniBossRules.door_ok(_tbl(), 1, [])).is_true()
	assert_bool(MiniBossRules.door_ok(_tbl(), 1, [1])).is_false()
	assert_bool(MiniBossRules.door_ok(_tbl(), 1, [3])).is_true()
	assert_bool(MiniBossRules.door_ok(_tbl(), 2, [])).is_false()

func test_door_on_the_preferred_fork_last_trail() -> void:
	assert_that(MiniBossRules.door_slot(_tbl(), [2, 3, 2], {})).is_equal(Vector2i(1, 2))

func test_door_skips_the_knight_trail() -> void:
	assert_that(MiniBossRules.door_slot(_tbl(), [2, 2, 2], { "fork": 1, "trail": 1 })).is_equal(Vector2i(1, 0))

func test_door_needs_a_real_choice() -> void:
	# fork 1 has one gate: the next fork, then the earlier ones
	assert_that(MiniBossRules.door_slot(_tbl(), [2, 1, 1], {})).is_equal(Vector2i(0, 1))
	assert_that(MiniBossRules.door_slot(_tbl(), [2, 1, 3], {})).is_equal(Vector2i(2, 2))
	assert_that(MiniBossRules.door_slot(_tbl(), [1, 1], {})).is_equal(Vector2i(-1, -1))
	assert_that(MiniBossRules.door_slot(_tbl(), [], {})).is_equal(Vector2i(-1, -1))

func test_preferred_fork_clamped_to_the_last() -> void:
	assert_that(MiniBossRules.door_slot(_tbl(), [3], {})).is_equal(Vector2i(0, 2))

func test_knight_only_on_tiers_one_two_and_in_ash() -> void:
	assert_bool(MiniBossRules.knight_on(_tbl(), 1, false)).is_true()
	assert_bool(MiniBossRules.knight_on(_tbl(), 2, false)).is_true()
	for t in [3, 4, 5]:
		assert_bool(MiniBossRules.knight_on(_tbl(), t, false)).is_false()
		assert_bool(MiniBossRules.knight_on(_tbl(), t, true)).is_true()

func test_live_table_has_the_door_and_the_knight_rule() -> void:
	var t := Tune.table(MiniBossRules.TABLE)
	assert_bool(MiniBossRules.knight_on(t, 3, false)).is_false()
	assert_bool(MiniBossRules.knight_on(t, 1, false)).is_true()
	for tier in range(1, 6):
		assert_bool(MiniBossRules.door_ok(t, tier, [])).is_true()

## VD-02: the code-drawn placeholder never ships.
func _sheet_tbl() -> Dictionary:
	return { "defaults": { "sheet": "" },
		"drawn": { "tier": 1, "sheet": "res://x/" }, "bare": { "tier": 2 } }

func test_release_build_without_sheet_has_no_door() -> void:
	assert_bool(MiniBossRules.door_ok(_sheet_tbl(), 2, [], "", true)).is_false()

func test_release_build_with_sheet_keeps_the_door() -> void:
	assert_bool(MiniBossRules.door_ok(_sheet_tbl(), 1, [], "", true)).is_true()

func test_debug_build_without_sheet_keeps_the_door() -> void:
	assert_bool(MiniBossRules.door_ok(_sheet_tbl(), 2, [], "", false)).is_true()

func test_shippable_needs_the_sheet_only_in_release() -> void:
	assert_bool(MiniBossRules.shippable(_sheet_tbl(), "bare", true)).is_false()
	assert_bool(MiniBossRules.shippable(_sheet_tbl(), "bare", false)).is_true()
	assert_bool(MiniBossRules.shippable(_sheet_tbl(), "drawn", true)).is_true()
