## Two hands (overhaul plan Б-2): HandSwap — the swap and its cooldown.
extends GdUnitTestSuite

const TUNE := { "hand_swap": { "cd": 0.25 } }

func _two_hands() -> HandSwap:
	var h := HandSwap.make(TUNE)
	h.spare = Weapon.make("spear")
	return h

func test_no_spare_means_no_swap() -> void:
	var h := HandSwap.make(TUNE)
	assert_bool(h.press()).is_false()

func test_a_spare_swaps() -> void:
	assert_bool(_two_hands().press()).is_true()

func test_cooldown_blocks_a_second_swap() -> void:
	var h := _two_hands()
	h.press()
	assert_bool(h.press()).is_false()
	h.tick(0.3)
	assert_bool(h.press()).is_true()

func test_shipped_tuning_sets_the_cooldown() -> void:
	var h := HandSwap.make(Tune.data)
	assert_float(float(h.cfg.cd)).is_greater(0.0)
