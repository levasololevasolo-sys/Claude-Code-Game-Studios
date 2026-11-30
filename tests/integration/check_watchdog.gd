## Watchdog node of a scenario check (ТЗ-TD-01). world.gd adds it when the launch
## has `--watchdog=<seconds>` (set by tools/ci/run_checks.sh from checks.json).
##  - a script error raised in res://src or res://tests: appends
##    `FAIL script error <file>:<line>` to <out>/watchdog-log.txt, quit(3);
##  - the timer (wall clock) runs out: `FAIL watchdog timeout after N s, last
##    note: <last printed line>`, quit(4);
##  - a check that already quit() leaves nothing behind.
## `--watchdog-dir=<dir>` names the check's output folder (the log must sit in a
## `*-log.txt` that run_checks.sh greps). Engine warnings and ERROR lines raised
## by C++ code are not script errors; the `^ERROR:` gate of run_checks.sh sees them.
extends Node

## Process exit code after a script error.
const EXIT_SCRIPT_ERROR: int = 3
## Process exit code after the timer ran out.
const EXIT_TIMEOUT: int = 4
const LOG_FILE: String = "watchdog-log.txt"

## Collects errors on whichever thread the engine logs from; read by the node.
class WatchLogger extends Logger:
	var mutex := Mutex.new()
	var first_error: String = ""
	var last_note: String = ""

	func _log_message(message: String, error: bool) -> void:
		if error:
			return
		var m := message.strip_edges()
		if m != "":
			mutex.lock()
			last_note = m
			mutex.unlock()

	func _log_error(_function: String, file: String, line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_SCRIPT:
			return
		if not (file.begins_with("res://src") or file.begins_with("res://tests")):
			return
		mutex.lock()
		if first_error == "":
			first_error = "%s:%d" % [file, line]
		mutex.unlock()

var timeout_s: float = 0.0
var out_dir: String = ""
var _logger := WatchLogger.new()
var _t0: int = 0
var _done: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--watchdog="):
			timeout_s = float(a.trim_prefix("--watchdog="))
		elif a.begins_with("--watchdog-dir="):
			out_dir = a.trim_prefix("--watchdog-dir=")
	_t0 = Time.get_ticks_msec()
	OS.add_logger(_logger)

func _exit_tree() -> void:
	OS.remove_logger(_logger)

func _process(_delta: float) -> void:
	if _done:
		return
	_logger.mutex.lock()
	var err := _logger.first_error
	var note := _logger.last_note
	_logger.mutex.unlock()
	if err != "":
		_fail("FAIL script error %s" % err, EXIT_SCRIPT_ERROR)
		return
	var elapsed := float(Time.get_ticks_msec() - _t0) / 1000.0
	if timeout_s > 0.0 and elapsed >= timeout_s:
		_fail("FAIL watchdog timeout after %d s, last note: %s" % [int(elapsed), note], EXIT_TIMEOUT)

func _fail(line: String, code: int) -> void:
	_done = true
	print("[watchdog] ", line)
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
		var f := FileAccess.open(out_dir.path_join(LOG_FILE), FileAccess.READ_WRITE if FileAccess.file_exists(out_dir.path_join(LOG_FILE)) else FileAccess.WRITE)
		if f:
			f.seek_end()
			f.store_line(line)
			f.close()
	CheckExit.quit(self, code)
