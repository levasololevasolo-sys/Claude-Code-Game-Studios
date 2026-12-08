## Redesign И-3: Доля offers «Нить Мокоши» after 3 deaths in a row, once per streak.
extends GdUnitTestSuite

const T := 3

func test_no_offer_below_the_threshold() -> void:
	assert_bool(MokoshOffer.should_offer(2, 0, "bylina", "skazka", T)).is_false()

func test_offer_at_the_threshold() -> void:
	assert_bool(MokoshOffer.should_offer(3, 0, "bylina", "skazka", T)).is_true()

func test_no_offer_when_already_on_the_gentle_level() -> void:
	assert_bool(MokoshOffer.should_offer(5, 0, "skazka", "skazka", T)).is_false()

func test_refusal_waits_for_another_threshold_of_deaths() -> void:
	assert_bool(MokoshOffer.should_offer(4, 3, "bylina", "skazka", T)).is_false()
	assert_bool(MokoshOffer.should_offer(5, 3, "bylina", "skazka", T)).is_false()
	assert_bool(MokoshOffer.should_offer(6, 3, "bylina", "skazka", T)).is_true()

func test_a_broken_streak_clears_the_marker() -> void:
	assert_int(MokoshOffer.marker_after(0, 3, false)).is_equal(0)
	assert_int(MokoshOffer.marker_after(4, 3, false)).is_equal(3)
	assert_int(MokoshOffer.marker_after(3, 0, true)).is_equal(3)

func test_zero_threshold_never_offers() -> void:
	assert_bool(MokoshOffer.should_offer(10, 0, "nav", "skazka", 0)).is_false()

func test_row_fills_defaults() -> void:
	var r := MokoshOffer.row({ "mokosh_offer": { "streak": 4 } })
	assert_int(int(r.streak)).is_equal(4)
	assert_str(String(r.level)).is_equal("skazka")
