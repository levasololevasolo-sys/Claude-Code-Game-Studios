## UnlockFlow (redesign-plan И-2): mechanics open one at a time over the
## first runs; lessons and teacher news follow; the live gate is off unless enforced.
extends GdUnitTestSuite

const T := { "mechanics": [
	{ "id": "core", "run": 0, "lessons": ["jump", "strike"] },
	{ "id": "parry", "run": 1, "teacher": "dolya", "gates": ["parry"], "lessons": ["parry"], "line": "P" },
	{ "id": "sub", "run": 2, "teacher": "potap", "gates": ["sub"], "lessons": ["sub"], "line": "S" },
	{ "id": "armor", "run": 4, "teacher": "potap", "line": "A" },
] }

func after_test() -> void:
	UnlockFlow.enforce = false
	UnlockFlow.runs = 0

func test_first_run_teaches_only_the_core() -> void:
	assert_array(UnlockFlow.lessons(0, T, {})).is_equal(["jump", "strike"])
	assert_array(UnlockFlow.opened(0, T)).is_equal(["core"])

func test_one_mechanic_opens_per_run() -> void:
	var taught := { "lesson_jump": true, "lesson_strike": true }
	assert_array(UnlockFlow.lessons(1, T, taught)).is_equal(["parry"])
	taught["lesson_parry"] = true
	assert_array(UnlockFlow.lessons(2, T, taught)).is_equal(["sub"])

func test_gates_close_until_their_run() -> void:
	assert_bool(UnlockFlow.gate_open("parry", 0, T)).is_false()
	assert_bool(UnlockFlow.gate_open("parry", 1, T)).is_true()
	assert_bool(UnlockFlow.gate_open("jump", 0, T)).is_true()

func test_live_gate_is_open_unless_enforced() -> void:
	UnlockFlow.enforce = false
	UnlockFlow.runs = 0
	assert_bool(UnlockFlow.open("parry")).is_true()

func test_news_one_per_teacher_and_told_once() -> void:
	var nw := UnlockFlow.news(4, T, {})
	assert_str(String(nw.dolya.id)).is_equal("parry")
	assert_str(String(nw.potap.id)).is_equal("sub")  # the earlier one first
	nw = UnlockFlow.news(4, T, { "told_parry": true, "told_sub": true })
	assert_bool(nw.has("dolya")).is_false()
	assert_str(String(nw.potap.id)).is_equal("armor")
	assert_dict(UnlockFlow.news(0, T, {})).is_empty()
