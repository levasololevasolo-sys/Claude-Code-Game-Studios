## Bug 2026-12-01: the game closed at the Пряха and godot.log ended mid-line at
## 8192 bytes: the file logger flushes only on errors, so the last lines (and
## the stack) of a crash were lost. Every print now reaches the file at once.
extends GdUnitTestSuite

func test_log_lines_are_flushed_on_every_print() -> void:
	assert_bool(bool(ProjectSettings.get_setting("application/run/flush_stdout_on_print", false))).is_true()
