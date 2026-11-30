## Self-test of the harness (ТЗ-TD-01): raises a script error on purpose. The
## watchdog must turn it into RED, exit 3, within seconds, not into a 600 s hang.
## Started by world.gd with `-- --selftest-error-check=<dir>`; run it with
## `tools/ci/run_checks.sh --check-selftest-error`.
extends Node

var out_dir: String = "user://selftest_error"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	_boom.call_deferred()

func _boom() -> void:
	await get_tree().create_timer(1.0).timeout
	var a: Array = []
	var x: int = a[5]  # out of bounds: a script error from res://tests
	print("selftest unreachable ", x)
