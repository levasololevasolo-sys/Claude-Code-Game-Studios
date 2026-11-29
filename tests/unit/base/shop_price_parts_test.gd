## UX review 2026-11-29: the weapon rack marks each currency as there or short.
extends GdUnitTestSuite

func _meta(embers: int, cores: int) -> MetaState:
	var m := MetaState.new()
	m.embers = embers
	m.res = { "cores": cores }
	return m

func test_affordable_parts_show_the_price() -> void:
	var parts := ShopRules.price_parts(_meta(100, 5), { "embers": 60, "res": { "cores": 2 } })
	assert_int(parts.size()).is_equal(2)
	assert_bool(bool(parts[0].ok)).is_true()
	assert_str(String(parts[0].text)).is_equal("угли 60")
	assert_str(String(parts[1].text)).is_equal("сердца 2")

func test_short_part_shows_have_over_need() -> void:
	var parts := ShopRules.price_parts(_meta(100, 1), { "embers": 0, "res": { "cores": 3 } })
	assert_int(parts.size()).is_equal(1)
	assert_bool(bool(parts[0].ok)).is_false()
	assert_str(String(parts[0].text)).is_equal("сердца 1/3")

func test_short_embers_show_have_over_need() -> void:
	var parts := ShopRules.price_parts(_meta(20, 0), { "embers": 50, "res": {} })
	assert_str(String(parts[0].text)).is_equal("угли 20/50")
	assert_bool(bool(parts[0].ok)).is_false()
