## BuildBar (redesign-plan И-4): which slot an act fires, the cooldown ring
## and the flash strength.
extends GdUnitTestSuite

func test_acts_map_to_slots() -> void:
	assert_str(BuildBar.slot_for_act("swing")).is_equal("strike")
	assert_str(BuildBar.slot_for_act("dash")).is_equal("dash")
	assert_str(BuildBar.slot_for_act("roll")).is_equal("dash")
	assert_str(BuildBar.slot_for_act("flare")).is_equal("flare")
	assert_str(BuildBar.slot_for_act("jump")).is_equal("")

func test_cooldown_fraction() -> void:
	assert_float(BuildBar.cd_frac(0.5, 1.0)).is_equal_approx(0.5, 0.001)
	assert_float(BuildBar.cd_frac(-0.2, 1.0)).is_equal(0.0)
	assert_float(BuildBar.cd_frac(2.0, 1.0)).is_equal(1.0)
	assert_float(BuildBar.cd_frac(0.3, 0.0)).is_equal(0.0)

func test_flash_fades() -> void:
	assert_float(BuildBar.flash_k(0.45, 0.45)).is_equal(1.0)
	assert_float(BuildBar.flash_k(0.0, 0.45)).is_equal(0.0)
