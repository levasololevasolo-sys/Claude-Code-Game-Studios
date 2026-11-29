## UX-2 (ux-designer ТЗ): the first run's HUD opens element by element.
extends GdUnitTestSuite

func _c() -> Dictionary:
	return HudReveal.cfg({ "hud": { "res_always_from_run": 3, "timer_from_room": 2, "omen_from_run": 1, "empty_slots_from_run": 1, "shield_always_from_run": 1, "sub_lesson": "sub" } })

func test_unstaged_shows_everything() -> void:
	var c := _c()
	assert_bool(HudReveal.embers(false, 0, false)).is_true()
	assert_bool(HudReveal.res_always(false, 0, c)).is_true()
	assert_bool(HudReveal.shield(false, 0, 0.0, c)).is_true()
	assert_bool(HudReveal.sub_slot(false, false, {}, c)).is_true()
	assert_bool(HudReveal.timer(false, 0, c)).is_true()
	assert_bool(HudReveal.omen(false, 0, c)).is_true()
	assert_bool(HudReveal.empty_slots(false, 0, c)).is_true()

func test_first_run_hides_until_contact() -> void:
	var c := _c()
	assert_bool(HudReveal.embers(true, 0, false)).is_false()
	assert_bool(HudReveal.embers(true, 1, false)).is_true()
	assert_bool(HudReveal.embers(true, 0, true)).is_true()
	assert_bool(HudReveal.shield(true, 0, 0.0, c)).is_false()
	assert_bool(HudReveal.shield(true, 0, 5.0, c)).is_true()
	assert_bool(HudReveal.timer(true, 1, c)).is_false()
	assert_bool(HudReveal.timer(true, 2, c)).is_true()
	assert_bool(HudReveal.omen(true, 0, c)).is_false()
	assert_bool(HudReveal.omen(true, 1, c)).is_true()
	assert_bool(HudReveal.empty_slots(true, 0, c)).is_false()

func test_location_resource_at_zero_only_from_run_three() -> void:
	var c := _c()
	assert_bool(HudReveal.res_always(true, 2, c)).is_false()
	assert_bool(HudReveal.res_always(true, 3, c)).is_true()

func test_sub_slot_after_lesson_or_with_a_sub() -> void:
	var c := _c()
	assert_bool(HudReveal.sub_slot(true, false, {}, c)).is_false()
	assert_bool(HudReveal.sub_slot(true, false, { "lesson_sub": true }, c)).is_true()
	assert_bool(HudReveal.sub_slot(true, true, {}, c)).is_true()

func test_pop_scale_is_one_outside_the_pop_and_with_reduced_motion() -> void:
	assert_float(HudReveal.pop_scale(0.0, 0.3)).is_equal(1.0)
	assert_float(HudReveal.pop_scale(0.15, 0.3)).is_greater(1.2)
	assert_float(HudReveal.pop_scale(0.3, 0.3)).is_equal(1.0)
	assert_float(HudReveal.pop_scale(0.15, 0.3, true)).is_equal(1.0)

func test_run_hud_has_no_bank_note_and_hides_embers() -> void:
	var e := RunHud.entries(0, {}, -1, "", false)
	assert_int(e.size()).is_equal(0)
	e = RunHud.entries(2, {}, -1, "")
	assert_str(String(e[0].get("note", ""))).is_empty()

func test_data_table_has_hud_block() -> void:
	var c := HudReveal.cfg(UnlockFlow.table())
	assert_int(int(c.res_always_from_run)).is_equal(3)
	assert_str(String(c.timer_hint)).is_not_empty()
