## The lesson line hides under modal screens, pause, the base and death (QA 2026-11-28).
extends GdUnitTestSuite

func test_shown_only_in_free_play() -> void:
	assert_bool(TutorialHint.shown(null, "fight", false)).is_true()
	assert_bool(TutorialHint.shown(null, "level", false)).is_true()
	assert_bool(TutorialHint.shown(null, "fight", true)).is_false()
	assert_bool(TutorialHint.shown(null, "base", false)).is_false()
	assert_bool(TutorialHint.shown(null, "dead", false)).is_false()
	var screen: Node = auto_free(Node.new())
	assert_bool(TutorialHint.shown(screen, "fight", false)).is_false()
