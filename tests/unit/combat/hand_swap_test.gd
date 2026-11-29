## Two hands and Перехват (overhaul plan Б-2, СВ-4): HandSwap. The rule is
## tested with the flag on (TUNE); the shipped default (intercept false, cut per
## the creative-director ТЗ) is tested by the *_off tests.
extends GdUnitTestSuite

const TUNE := { "hand_swap": { "intercept": true, "window": 0.3, "fresh_time": 3.0, "fresh_dmg": 0.15, "fresh_charge": 2.0,
	"flare_cost": 30, "hold": 0.25, "cd": 0.25 } }

func _two_hands() -> HandSwap:
	var h := HandSwap.make(TUNE)
	h.spare = Weapon.make("spear")
	return h

func _off_hands(tune: Dictionary) -> HandSwap:
	var h := HandSwap.make(tune)
	h.spare = Weapon.make("spear")
	return h

func test_intercept_off_by_default_finisher_swap_is_plain() -> void:
	var h := _off_hands({})
	h.open_window(0.3)
	assert_bool(h.in_window()).is_false()
	var r := h.press()
	assert_bool(bool(r.intercept)).is_false()
	assert_bool(h.fresh()).is_false()
	assert_str(h.tick(0.05, false, 100.0)).is_equal(HandSwap.NONE)
	assert_float(h.word_t).is_equal(0.0)

func test_intercept_off_in_shipped_tuning() -> void:
	var h := _off_hands(Tune.data)
	h.open_window(0.3)
	assert_bool(bool(h.press().intercept)).is_false()

func test_no_spare_means_no_swap() -> void:
	var h := HandSwap.make(TUNE)
	h.open_window(0.3)
	assert_dict(h.press()).is_empty()

func test_swap_outside_the_window_is_a_plain_swap() -> void:
	var h := _two_hands()
	var r := h.press()
	assert_bool(bool(r.intercept)).is_false()
	assert_bool(h.fresh()).is_false()

func test_swap_inside_the_finisher_window_intercepts_and_gives_fresh_hand() -> void:
	var h := _two_hands()
	h.open_window(0.32)
	h.tick(0.5, false, 0.0)  # 0.32 swing + 0.3 after: still open at 0.5
	var r := h.press()
	assert_bool(bool(r.intercept)).is_true()
	assert_float(h.dmg_mult()).is_equal_approx(1.15, 0.0001)
	assert_float(h.charge_mult()).is_equal(2.0)

func test_window_closes_after_swing_plus_window() -> void:
	var h := _two_hands()
	h.open_window(0.32)
	h.tick(0.7, false, 0.0)
	assert_bool(bool(h.press().intercept)).is_false()

func test_fresh_hand_ends_after_three_seconds() -> void:
	var h := _two_hands()
	h.open_window(0.3)
	h.press()
	h.tick(0.01, true, 0.0)
	h.tick(3.0, false, 0.0)
	assert_bool(h.fresh()).is_false()
	assert_float(h.dmg_mult()).is_equal(1.0)

func test_tap_with_enough_charge_releases_the_flare() -> void:
	var h := _two_hands()
	h.open_window(0.3)
	h.press()
	assert_str(h.tick(0.05, false, 30.0)).is_equal(HandSwap.FLARE)

func test_tap_below_the_cost_gives_no_flare() -> void:
	var h := _two_hands()
	h.open_window(0.3)
	h.press()
	assert_str(h.tick(0.05, false, 29.0)).is_equal(HandSwap.NONE)

func test_holding_the_key_makes_the_intercept_free() -> void:
	var h := _two_hands()
	h.open_window(0.3)
	h.press()
	assert_str(h.tick(0.1, true, 100.0)).is_equal(HandSwap.NONE)
	assert_str(h.tick(0.2, true, 100.0)).is_equal(HandSwap.FREE)
	# resolved once: letting go later spends nothing
	assert_str(h.tick(0.05, false, 100.0)).is_equal(HandSwap.NONE)

func test_cooldown_blocks_a_second_swap() -> void:
	var h := _two_hands()
	h.press()
	assert_dict(h.press()).is_empty()
	h.tick(0.3, false, 0.0)
	assert_dict(h.press()).is_not_empty()

func test_every_body_has_a_swap_strike() -> void:
	var bodies: Dictionary = Tune.table("weapon_bodies")
	for id: String in bodies:
		if id.begins_with("_"):
			continue
		var b: Dictionary = bodies[id]
		assert_bool(b.has("swap_strike")).override_failure_message(id).is_true()
		assert_float(float(HandSwap.strike_row(b).mult)).is_greater(1.0)

func test_strike_row_fills_defaults() -> void:
	var r := HandSwap.strike_row({})
	assert_float(float(r.kb)).is_equal(1.0)
	assert_str(String(r.name)).is_equal("Перехват")
