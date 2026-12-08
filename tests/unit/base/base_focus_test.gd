## UX-3 (ux-designer ТЗ): one «!» at the base, by unlock_flow base_first_order.
extends GdUnitTestSuite

const ORDER: Array = ["dolya", "bayun", "chur"]

func test_first_in_order_gets_the_one_mark() -> void:
	var m := Base.news_marks(ORDER, { "dolya": true, "bayun": true, "chur": true })
	assert_str(String(m.dolya)).is_equal("focus")
	assert_str(String(m.bayun)).is_equal("dot")
	assert_str(String(m.chur)).is_equal("dot")

func test_mark_moves_on_after_a_talk() -> void:
	var m := Base.news_marks(ORDER, { "dolya": false, "bayun": true, "chur": true })
	assert_bool(m.has("dolya")).is_false()
	assert_str(String(m.bayun)).is_equal("focus")
	assert_str(String(m.chur)).is_equal("dot")

func test_npc_outside_the_order_waits_with_a_dot() -> void:
	var m := Base.news_marks(ORDER, { "potap": true, "chur": true })
	assert_str(String(m.chur)).is_equal("focus")
	assert_str(String(m.potap)).is_equal("dot")

func test_exactly_one_focus() -> void:
	var m := Base.news_marks(ORDER, { "potap": true, "bayun": true, "dolya": true })
	assert_int(m.values().count("focus")).is_equal(1)

func test_none_of_the_order_left_plain_marks() -> void:
	var m := Base.news_marks(ORDER, { "potap": true })
	assert_str(String(m.potap)).is_equal("news")
	assert_bool(Base.news_marks(ORDER, {}).is_empty()).is_true()

func test_afford_hidden_on_first_two_visits() -> void:
	assert_bool(Base.afford_on(1, 2)).is_false()
	assert_bool(Base.afford_on(2, 2)).is_false()
	assert_bool(Base.afford_on(3, 2)).is_true()

func test_order_is_in_data() -> void:
	var o: Array = UnlockFlow.table().get("base_first_order", [])
	assert_str(String(o[0])).is_equal("dolya")
	assert_str(String(o[1])).is_equal("bayun")
	assert_str(String(o[2])).is_equal("chur")
