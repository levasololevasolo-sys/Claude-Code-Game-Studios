## LootCard modes (design/gdd/loot-and-chests.md §3.4): the HUD comparison card
## hides with an enemy near, opens the full view only when calm.
extends GdUnitTestSuite

const CFG := { "expand_t": 0.6, "calm_r": 420, "hide_r": 250 }

func test_mode_enemy_within_hide_r_hidden() -> void:
	assert_str(LootCard.mode(200.0, 5.0, CFG)).is_equal("hidden")

func test_mode_fresh_by_drop_compact() -> void:
	assert_str(LootCard.mode(INF, 0.1, CFG)).is_equal("compact")

func test_mode_calm_after_expand_t_full() -> void:
	assert_str(LootCard.mode(INF, 0.6, CFG)).is_equal("full")

func test_mode_enemy_between_hide_and_calm_stays_compact() -> void:
	assert_str(LootCard.mode(300.0, 5.0, CFG)).is_equal("compact")

func test_pick_no_near_drop_null() -> void:
	assert_object(LootCard.pick([], Vector2.ZERO)).is_null()
