## GrudgeRules (redesign-plan Н-8 / СВ-5): the knot a death leaves, how it ages
## and clears, which pack the guard takes, the hint and the summary lines.
extends GdUnitTestSuite

func _cfg() -> Dictionary:
	return { "embers_share": 0.5, "hint_after": 3, "skip_roles": ["ceiling_drop"], "title": "%s, что тебя сгубил",
		"rules": { "ram": "отскочи" }, "rule_default": "помни",
		"revenge_lines": ["a", "b"], "hint_line": "%s|%s|%s",
		"summary": { "answered": "снята", "kept": "ждёт", "lost": "пропал", "burned": "сгорел",
			"fresh_guarded": "%d|%s", "fresh_free": "%d" } }

func _enemies() -> Dictionary:
	return { "crawler": { "name": "Трясинник", "role": "ram" }, "sosulnik": { "name": "Сосульник", "role": "ceiling_drop" } }

func _run(killer: String) -> Dictionary:
	return { "tier": 1, "killer_id": killer, "death_sec": 2 }

func test_make_death_by_kind_guards_half_the_lost_embers() -> void:
	var g := GrudgeRules.make("dead", _run("crawler"), 21, _enemies(), _cfg())
	assert_str(String(g.kind)).is_equal("crawler")
	assert_str(String(g.name)).is_equal("Трясинник")
	assert_int(int(g.embers)).is_equal(roundi(21 * 0.5))
	assert_int(int(g.loc)).is_equal(1)
	assert_int(int(g.section)).is_equal(2)
	assert_int(int(g.age)).is_equal(0)

func test_make_not_on_win_or_home() -> void:
	assert_dict(GrudgeRules.make("home", _run("crawler"), 20, _enemies(), _cfg())).is_empty()
	assert_dict(GrudgeRules.make("win", _run("crawler"), 20, _enemies(), _cfg())).is_empty()

func test_make_trap_or_skipped_role_leaves_unguarded_knot() -> void:
	assert_str(String(GrudgeRules.make("dead", _run("trap"), 10, _enemies(), _cfg()).kind)).is_equal("")
	assert_str(String(GrudgeRules.make("dead", _run("sosulnik"), 10, _enemies(), _cfg()).kind)).is_equal("")

func test_make_nothing_when_no_guard_and_no_embers() -> void:
	assert_dict(GrudgeRules.make("dead", _run("trap"), 0, _enemies(), _cfg())).is_empty()

func test_make_guard_kept_even_with_no_embers() -> void:
	assert_str(String(GrudgeRules.make("dead", _run("crawler"), 0, _enemies(), _cfg()).kind)).is_equal("crawler")

func test_settle_answered_clears() -> void:
	var gs := GrudgeRules.settle({ "kind": "crawler", "age": 1 }, "answered", {})
	assert_dict(gs.grudge).is_empty()
	assert_str(String(gs.event)).is_equal("answered")

func test_settle_burned_clears() -> void:
	assert_dict(GrudgeRules.settle({ "kind": "crawler", "age": 0 }, "burned", {}).grudge).is_empty()

func test_settle_unanswered_ages() -> void:
	var gs := GrudgeRules.settle({ "kind": "crawler", "age": 2 }, "placed", {})
	assert_int(int(gs.grudge.age)).is_equal(3)
	assert_str(String(gs.event)).is_equal("kept")

func test_settle_new_death_replaces_old() -> void:
	var gs := GrudgeRules.settle({ "kind": "crawler", "age": 2 }, "", { "kind": "wolf", "age": 0 })
	assert_str(String(gs.grudge.kind)).is_equal("wolf")
	assert_str(String(gs.event)).is_equal("lost")
	assert_bool(bool(gs.fresh)).is_true()

func test_settle_answered_then_new_death() -> void:
	var gs := GrudgeRules.settle({ "kind": "crawler" }, "answered", { "kind": "wolf", "age": 0 })
	assert_str(String(gs.event)).is_equal("answered")
	assert_str(String(gs.grudge.kind)).is_equal("wolf")

func test_settle_nothing() -> void:
	var gs := GrudgeRules.settle({}, "", {})
	assert_dict(gs.grudge).is_empty()
	assert_str(String(gs.event)).is_equal("")

func test_pick_pack_nearest_section_lowest_id_on_tie() -> void:
	var c := [{ "id": 0, "sec": 0 }, { "id": 1, "sec": 1 }, { "id": 2, "sec": 1 }, { "id": 3, "sec": 3 }]
	assert_int(GrudgeRules.pick_pack(c, 1)).is_equal(1)
	assert_int(GrudgeRules.pick_pack(c, 2)).is_equal(1)
	assert_int(GrudgeRules.pick_pack(c, GrudgeRules.LAIR)).is_equal(3)

func test_pick_pack_empty() -> void:
	assert_int(GrudgeRules.pick_pack([], 1)).is_equal(-1)

func test_title_and_rule() -> void:
	assert_str(GrudgeRules.title({ "name": "Трясинник" }, _cfg())).is_equal("Трясинник, что тебя сгубил")
	assert_str(GrudgeRules.rule("ram", _cfg())).is_equal("отскочи")
	assert_str(GrudgeRules.rule("zzz", _cfg())).is_equal("помни")

func test_hint_due_at_hint_after() -> void:
	assert_bool(GrudgeRules.hint_due({ "kind": "crawler", "age": 2 }, _cfg())).is_false()
	assert_bool(GrudgeRules.hint_due({ "kind": "crawler", "age": 3 }, _cfg())).is_true()
	assert_bool(GrudgeRules.hint_due({ "kind": "", "age": 5 }, _cfg())).is_false()

func test_hint_line() -> void:
	assert_str(GrudgeRules.hint_line({ "name": "Т" }, "Топь", "ram", _cfg())).is_equal("Т|Топь|отскочи")

func test_here() -> void:
	assert_bool(GrudgeRules.here({ "loc": 2 }, 2)).is_true()
	assert_bool(GrudgeRules.here({ "loc": 2 }, 1)).is_false()
	assert_bool(GrudgeRules.here({}, 1)).is_false()

func test_revenge_line_by_roll() -> void:
	assert_str(GrudgeRules.revenge_line(_cfg(), 0.0)).is_equal("a")
	assert_str(GrudgeRules.revenge_line(_cfg(), 0.99)).is_equal("b")

func test_summary_lines_fresh_guarded() -> void:
	var l := GrudgeRules.summary_lines({ "event": "", "fresh": true, "grudge": { "kind": "crawler", "name": "Т", "embers": 7 } }, _cfg())
	assert_array(Array(l)).is_equal(["7|Т"])

func test_summary_lines_answered() -> void:
	var l := GrudgeRules.summary_lines({ "event": "answered", "fresh": false, "grudge": {} }, _cfg())
	assert_array(Array(l)).is_equal(["снята"])

func test_meta_state_keeps_grudge_through_dict() -> void:
	var m := MetaState.new()
	m.grudge = { "kind": "crawler", "loc": 1, "section": 2, "embers": 5, "age": 1 }
	var back := MetaState.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	assert_str(String(back.grudge.kind)).is_equal("crawler")
	assert_int(int(back.grudge.embers)).is_equal(5)

func test_old_save_has_no_grudge() -> void:
	assert_dict(MetaState.from_dict({}).grudge).is_empty()

func test_run_state_keeps_grudge_fields() -> void:
	var r := RunState.new()
	r.death_sec = 3
	r.grudge_ev = "placed"
	var back := RunState.from_dict(r.to_dict())
	assert_int(back.death_sec).is_equal(3)
	assert_str(back.grudge_ev).is_equal("placed")

func test_grudge_json_has_every_key() -> void:
	var t := Tune.table("grudge")
	for k in ["embers_share", "hint_after", "guard_hp", "reach", "skip_roles", "title", "rules", "revenge_lines", "burn_line", "hint_line", "summary"]:
		assert_bool(t.has(k)).override_failure_message("grudge.json lacks " + k).is_true()

func test_spread_x_guard_left_knot_right() -> void:
	assert_vector(GrudgeRules.spread_x(500.0, 300.0, 0.0, 2000.0)).is_equal(Vector2(380.0, 680.0))

func test_spread_x_slides_inside_the_span() -> void:
	assert_vector(GrudgeRules.spread_x(100.0, 300.0, 50.0, 2000.0)).is_equal(Vector2(50.0, 350.0))

func test_spread_x_narrow_span_uses_its_ends() -> void:
	assert_vector(GrudgeRules.spread_x(100.0, 300.0, 50.0, 200.0)).is_equal(Vector2(50.0, 200.0))
