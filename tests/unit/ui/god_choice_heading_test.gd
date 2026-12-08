## Lair god screen with one open god reads as a gift, not a «1 of 1» choice.
extends GdUnitTestSuite

func test_one_god_is_a_gift_without_choice_words() -> void:
	var one: Array[String] = ["kupala"]
	var h := GodChoiceScreen.heading(one, "Хозяин повержен — выбери бога")
	assert_str(String(h.title)).contains("дарит руну")
	assert_str(String(h.hint)).not_contains("1–1")

func test_three_gods_keep_the_choice() -> void:
	var three: Array[String] = ["kupala", "perun", "veles"]
	var h := GodChoiceScreen.heading(three, "Хозяин повержен — выбери бога")
	assert_str(String(h.title)).is_equal("Хозяин повержен — выбери бога")
	assert_str(String(h.hint)).contains("1–3")
