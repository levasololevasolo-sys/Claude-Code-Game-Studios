## Review P1-4: rune cards show their numbers and what the next level gives.
extends GdUnitTestSuite

const CFG := { "max": 2, "labels": { "amount": "сила", "jumps": "прыжков" } }

func test_new_rune_shows_level_one_numbers() -> void:
	assert_str(RuneOfferScreen.nums_line({ "amount": [2, 3, 4], "desc": "x" }, 0, CFG)).is_equal("сила 2")

func test_level_up_shows_arrow() -> void:
	assert_str(RuneOfferScreen.nums_line({ "amount": [2, 3, 4], "jumps": [0, 1, 2] }, 1, CFG)).is_equal("сила 2 → 3, прыжков 0 → 1")

func test_unlabelled_fields_hidden() -> void:
	assert_str(RuneOfferScreen.nums_line({ "secret": [1, 2] }, 0, CFG)).is_equal("")

func test_fraction_formatting() -> void:
	assert_str(RuneOfferScreen.nums_line({ "amount": [0.25, 0.5] }, 1, CFG)).is_equal("сила 0.25 → 0.5")

func test_zero_on_new_rune_hidden() -> void:
	assert_str(RuneOfferScreen.nums_line({ "jumps": [0, 1, 2] }, 0, CFG)).is_equal("")
