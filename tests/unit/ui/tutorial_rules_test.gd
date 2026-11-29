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

# ---------------- UX-6: pending_context ----------------

func _ctx_data() -> Dictionary:
	return { "step_timeout": 10.0, "context_max_shows": 3, "context_show": 5.0,
		"context": { "parry": "windup_near", "dash": "shot_incoming" },
		"steps": [
			{ "id": "parry", "action": "parry", "text": "{key} — парирование", "done": ["parry"] },
			{ "id": "jump", "action": "jump", "text": "{key} — прыжок", "done": ["jump"] } ] }

## Times the first step out twice (jump done in between).
func _miss_parry_twice(r: TutorialRules) -> void:
	r.tick(10.5, false)
	r.on_act("jump")
	r.tick(10.5, false)

func test_pending_context_lesson_survives_two_timeouts() -> void:
	# Arrange
	var r := TutorialRules.make(_ctx_data())
	# Act
	_miss_parry_twice(r)
	# Assert: not lost, waiting for its situation
	assert_str(r.state_of("parry")).is_equal(TutorialRules.PENDING_CONTEXT)
	assert_bool(r.finished()).is_false()

func test_pending_lesson_shows_on_its_trigger_once_a_room() -> void:
	var r := TutorialRules.make(_ctx_data())
	_miss_parry_twice(r)
	assert_bool(r.context("shot_incoming", 1)).is_false()
	assert_bool(r.context("windup_near", 1)).is_true()
	assert_str(String(r.current().id)).is_equal("parry")
	r.tick(5.1, false)
	assert_bool(r.current().is_empty()).is_true()
	assert_bool(r.context("windup_near", 1)).is_false()
	assert_bool(r.context("windup_near", 2)).is_true()

func test_pending_lesson_goes_quiet_after_three_shows_but_is_kept() -> void:
	var r := TutorialRules.make(_ctx_data())
	_miss_parry_twice(r)
	for room in 3:
		assert_bool(r.context("windup_near", room)).is_true()
		r.tick(5.1, false)
	assert_bool(r.context("windup_near", 9)).is_false()
	assert_bool(r.finished()).is_true()
	assert_str(r.state_of("parry")).is_equal(TutorialRules.PENDING_CONTEXT)

func test_pending_lesson_done_in_context_is_mastered() -> void:
	var r := TutorialRules.make(_ctx_data())
	_miss_parry_twice(r)
	r.context("windup_near", 1)
	assert_bool(r.on_act("parry")).is_true()
	assert_str(r.state_of("parry")).is_equal("mastered")
	assert_bool(r.finished()).is_true()

func test_moves_lists_not_mastered_first() -> void:
	var rows := TutorialRules.moves(_ctx_data().steps, ["parry"])
	assert_str(String(rows[0].id)).is_equal("jump")
	assert_bool(bool(rows[0].done)).is_false()
	assert_str(String(rows[1].id)).is_equal("parry")
	assert_bool(bool(rows[1].done)).is_true()
