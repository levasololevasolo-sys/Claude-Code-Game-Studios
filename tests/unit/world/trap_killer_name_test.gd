## Regression (QA bot, 2026-11-28): a death on a trap said «killed by неизвестно».
extends GdUnitTestSuite

func test_trap_title_names_each_kind() -> void:
	var t: Trap = auto_free(Trap.new())
	t.kind = "thorns"
	assert_str(t.title()).is_equal("Терновник")
	t.kind = "spikes"
	assert_str(t.title()).is_equal("Колья")
	t.kind = "something"
	assert_str(t.title()).is_equal("Ловушка")
