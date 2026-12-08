## LabelStack: the world-space labels over one enemy stack without overlap
## (QA 2026-11-29 r2: mark word, grudge tag and lore sign shared lines).
extends GdUnitTestSuite

func test_entries_stack_upwards_without_overlap() -> void:
	var st := LabelStack.layout(-100.0, [["mark", 28.0], ["grudge", 44.0], ["sign", 69.0], ["words", 0.0]])
	assert_float(float(st.mark)).is_equal(-100.0)
	assert_float(float(st.grudge)).is_equal(-100.0 - 28.0 - LabelStack.PAD)
	assert_float(float(st.sign)).is_equal(float(st.grudge) - 44.0 - LabelStack.PAD)
	assert_float(float(st.words)).is_equal(float(st.sign) - 69.0 - LabelStack.PAD)

func test_absent_entries_take_no_room() -> void:
	var st := LabelStack.layout(-50.0, [["mark", 0.0], ["grudge", 0.0], ["sign", 40.0]])
	assert_float(float(st.sign)).is_equal(-50.0)
	assert_float(float(st.top)).is_equal(-50.0 - 40.0 - LabelStack.PAD)
