## Review P0-10: first-run lessons, one at a time, finished by doing them.
extends GdUnitTestSuite

func _data() -> Dictionary:
	return { "step_timeout": 10.0, "steps": [
		{ "id": "jump", "action": "jump", "text": "{key} — прыжок", "done": ["jump"] },
		{ "id": "dash", "action": "dash", "text": "{key} — перекат", "done": ["dash", "roll"] },
		{ "id": "flare", "action": "flare", "text": "{key}: Вспышка", "done": ["flare"], "needs_full": true } ] }

func test_wrong_act_keeps_the_step() -> void:
	var r := TutorialRules.make(_data())
	assert_bool(r.on_act("swing")).is_false()
	assert_str(String(r.current().id)).is_equal("jump")

func test_acts_finish_steps_in_order() -> void:
	var r := TutorialRules.make(_data())
	assert_bool(r.on_act("jump")).is_true()
	assert_bool(r.on_act("roll")).is_true()
	assert_bool(r.on_act("flare")).is_true()
	assert_bool(r.finished()).is_true()

func test_undone_step_times_out() -> void:
	var r := TutorialRules.make(_data())
	assert_bool(r.tick(9.9, false)).is_false()
	assert_bool(r.tick(0.2, false)).is_true()
	assert_str(String(r.current().id)).is_equal("dash")

func test_needs_full_step_waits_for_full_ring() -> void:
	var r := TutorialRules.make(_data())
	r.i = 2
	assert_bool(r.showing(false)).is_false()
	assert_bool(r.tick(100.0, false)).is_false()
	assert_bool(r.showing(true)).is_true()

func test_step_text_puts_the_key() -> void:
	assert_str(TutorialRules.step_text({ "text": "{key} — прыжок" }, "Пробел")).is_equal("Пробел — прыжок")

func test_only_keeps_this_runs_lessons() -> void:
	var r := TutorialRules.make(_data(), ["dash"] as Array[String])
	assert_int(r.steps.size()).is_equal(1)
	assert_str(String(r.current().id)).is_equal("dash")

func test_timed_out_step_comes_back_once_after_the_others() -> void:
	# Arrange
	var r := TutorialRules.make(_data())
	# Act: jump times out, dash and flare are done
	r.tick(10.5, false)
	r.on_act("dash")
	r.on_act("flare")
	# Assert: jump is shown again, last
	assert_str(String(r.current().id)).is_equal("jump")
	# Act: it times out a second time
	r.tick(10.5, false)
	# Assert: gone for good, the lessons end
	assert_bool(r.finished()).is_true()
