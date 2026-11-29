## Story review fixes, code side (review canon / logic / engagement): cue
## captions, lines not burned (teacher news, NPCs not in the yard, skipped
## visits), ambient cycling, the Горыныч choice, secret boss lines outranking
## the base bank, stage lines once per fight, omens 15 / 19, the виток events
## for the Пророк, the summary line after its scene, and «Деды» on clear 20.
extends GdUnitTestSuite

func _meta(wins: int, navi: int = -1) -> MetaState:
	var m := MetaState.new()
	m.wins = wins
	var n := wins if navi < 0 else navi
	m.extra["navi"] = { "max": n, "pick": n }
	return m

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

# ---------------- cue captions ----------------

func test_cue_step_shows_its_text_as_a_caption() -> void:
	var s: StoryScene = auto_free(StoryScene.new())
	s.meta = _meta(6)
	s.black = true
	s.steps = [{ "cue": "Огонь гаснет. В тёмной воде звёзды.", "t": 3.0 }]
	add_child(s)
	await _frames(4)
	assert_object(s.caption).is_not_null()
	assert_str(s.caption.text).is_equal("Огонь гаснет. В тёмной воде звёзды.")
	assert_bool(s.caption.is_inside_tree()).is_true()
	assert_float(s.caption.time).is_greater_equal(3.0)

func test_cue_caption_duration_keeps_t_and_stretches_long_text() -> void:
	assert_float(StoryCaption.duration("Ночь.", 4.0, 2.2, 22.0)).is_equal(4.0)
	assert_float(StoryCaption.duration("Ночь.", 1.0, 2.2, 22.0)).is_equal(2.2)
	assert_float(StoryCaption.duration("x".repeat(110), 1.0, 2.2, 22.0)).is_equal(5.0)

# ---------------- lines not burned ----------------

func test_present_leaves_out_npcs_not_yet_in_the_yard() -> void:
	var cfg := Tune.table("base")
	var m := _meta(0)
	var order := Base.present(cfg, m)
	assert_array(order).not_contains(["prorok", "ofenya", "morena"])
	assert_array(order).contains(["dolya", "potap"])
	m.bosses = { "kikimora": 1 }
	assert_array(Base.present(cfg, m)).contains(["prorok", "ofenya"])

func test_prorok_meet_is_not_burned_before_his_station_opens() -> void:
	var m := _meta(0)
	m.runs = 1
	var r := DialogueRules.make(Tune.table("dialogue"))
	var picked := r.pick_visit(Base.present(Tune.table("base"), m), m)
	r.apply_visit(picked, m)
	assert_bool(picked.has("prorok")).is_false()
	assert_bool(m.story.said.has("prorok_meet")).is_false()

func test_teacher_with_news_is_left_out_of_the_pick() -> void:
	var cfg := Tune.table("base")
	var m := _meta(0)
	var order := Base.talk_order(cfg, m, ["dolya"])
	assert_array(order).not_contains(["dolya"])
	assert_array(order).contains(["potap"])
	var r := DialogueRules.make(Tune.table("dialogue"))
	var picked := r.pick_visit(order, m)
	r.apply_visit(picked, m)
	assert_bool(picked.has("dolya")).is_false()

func test_skipped_visit_keeps_the_win_event_for_the_next_visit() -> void:
	var m := _meta(0)
	var dlg := Tune.table("dialogue")
	DialogueRules.record_run(m, "win", { "tier": 3 }, {}, dlg)
	# «Сразу в бой»: no base visit, the next run ends in a death
	DialogueRules.record_run(m, "dead", { "tier": 1, "killer_id": "" }, {}, dlg)
	var evs: Array = (m.story.fresh as Array).map(func(e: Dictionary) -> String: return String(e.event))
	assert_array(evs).contains(["win", "death"])
	var win: Array = (m.story.fresh as Array).filter(func(e: Dictionary) -> bool: return e.event == "win")
	assert_int(int(win[0].n)).is_equal(1)

func test_merge_fresh_keeps_the_newest_cap_events() -> void:
	var out := DialogueRules.merge_fresh([{ "event": "a" }, { "event": "b" }], [{ "event": "c" }], 2)
	assert_array(out.map(func(e: Dictionary) -> String: return String(e.event))).is_equal(["b", "c"])

func test_ambient_lines_cycle_without_repeats() -> void:
	var lines := []
	for id: String in ["a1", "a2", "a3"]:
		lines.append({ "id": id, "npc": "tester", "ru": id, "when": { "event": "ambient" } })
	var r := DialogueRules.make({ "lines": lines, "ambient_memory": 60 })
	var m := _meta(0)
	var heard: Array = []
	for v in 7:
		var p := r.pick_visit(["tester"], m)
		heard.append(String(p.tester.id))
		r.apply_visit(p, m)
	assert_array(heard).is_equal(["a1", "a2", "a3", "a1", "a2", "a3", "a1"])

# ---------------- the Горыныч choice ----------------

func test_gor_choice_is_offered_once_after_the_fourth_win() -> void:
	var m := _meta(3)
	var bank := StoryRules.boss_bank()
	assert_dict(StoryRules.gor_choice_offer(m, bank, 3)).is_empty()
	m.wins = 4
	m.story.flags["won_4"] = true
	var o := StoryRules.gor_choice_offer(m, bank, 3)
	assert_str(String(o.id)).is_equal("gor_choice")
	assert_int((o.options as Array).size()).is_equal(2)
	assert_bool(StoryRules.choose(m, "gor_choice", String(o.options[0].key))).is_true()
	assert_bool(m.story.flags.has("gorynych_freed")).is_true()
	assert_dict(StoryRules.gor_choice_offer(m, bank, 3)).is_empty()

func test_gor_choice_kill_sets_gorynych_killed() -> void:
	var m := _meta(4)
	m.story.flags["won_4"] = true
	var o := StoryRules.gor_choice_offer(m, StoryRules.boss_bank(), 2)
	StoryRules.choose(m, "gor_choice", String(o.options[1].key))
	assert_bool(m.story.flags.has("gorynych_killed")).is_true()

func test_gor_choice_without_a_bank_line_uses_the_neutral_words() -> void:
	var m := _meta(4)
	m.story.flags["won_4"] = true
	var o := StoryRules.gor_choice_offer(m, [], 1)
	assert_str(String(o.ru)).is_equal(StoryRules.GOR_CHOICE_FALLBACK)
	assert_int((o.options as Array).size()).is_equal(2)

# ---------------- boss lines ----------------

func test_navi_secret_once_line_outranks_a_more_specific_base_line() -> void:
	var bank := [
		{ "id": "base", "boss": "k", "moment": "defeat", "ru": "base", "once": false, "when": { "kills_min": 7, "flags_all": ["f"] } },
		{ "id": "secret", "boss": "k", "moment": "defeat", "ru": "secret", "once": true, "when": { "navi_min": 9 } },
	]
	var m := _meta(10, 9)
	m.story.flags["f"] = true
	var ctx := StoryRules.boss_ctx(m, "k", 8)
	assert_str(String(StoryRules.boss_line(bank, "k", "defeat", ctx).id)).is_equal("secret")
	m.story.said["secret"] = true
	assert_str(String(StoryRules.boss_line(bank, "k", "defeat", ctx).id)).is_equal("base")

func test_boss_line_priority_field_ranks_first() -> void:
	var bank := [
		{ "id": "wide", "boss": "k", "moment": "intro", "ru": "a", "when": { "kills_min": 1, "deaths_min": 1 } },
		{ "id": "hi", "boss": "k", "moment": "intro", "ru": "b", "priority": 5, "when": {} },
	]
	assert_str(String(StoryRules.boss_line(bank, "k", "intro", StoryRules.boss_ctx(_meta(0), "k", 2)).id)).is_equal("hi")

func test_koschei_mother_secret_plays_on_vitok_16_after_the_finale() -> void:
	var m := _meta(17, 16)
	m.bosses = { "koschei": 9 }
	m.story.flags["finale_seen"] = true
	var l := StoryRules.boss_line(StoryRules.boss_bank(), "koschei", "defeat", StoryRules.boss_ctx(m, "koschei", 8))
	assert_str(String(l.id)).starts_with("nv_kos_defeat")

func test_stage_line_bank_drops_lines_said_this_fight() -> void:
	var bank := [
		{ "id": "a", "boss": "k", "moment": "navi_stage", "ru": "a" },
		{ "id": "b", "boss": "k", "moment": "navi_stage", "ru": "b", "stage": "s2" },
	]
	assert_int(LairBoss.stage_bank(bank, "s1", []).size()).is_equal(1)
	assert_int(LairBoss.stage_bank(bank, "s2", ["a"]).size()).is_equal(1)
	assert_str(String(LairBoss.stage_bank(bank, "s2", ["a"])[0].id)).is_equal("b")

# ---------------- omens ----------------

func test_omen_of_vitok_15_is_zloba_with_the_first_land_sign() -> void:
	var t := Navi.table()
	var boss := NaviRunLaws.omen_boss(15, t, "kikimora")
	assert_str(boss).is_equal("kikimora")
	assert_str(NaviRunLaws.omen_key(15, t, boss)).is_equal("zloba")
	assert_str(NaviRunLaws.omen_line("zloba", 15, t, Tune.table("navi_lines"))).is_equal(NaviStory.omen_line("zloba"))
	assert_str(NaviStory.omen_line("zloba")).is_not_empty()

func test_omen_of_vitok_19_is_the_needle_not_the_vitok_11_one() -> void:
	var t := Navi.table()
	var boss := NaviRunLaws.omen_boss(19, t, "kikimora")
	assert_str(boss).is_equal("koschei")
	var key := NaviRunLaws.omen_key(19, t, boss)
	assert_str(key).is_equal("koschei_2")
	var line := NaviRunLaws.omen_line(key, 19, t, Tune.table("navi_lines"))
	assert_str(line).is_equal(NaviStory.omen_line("koschei_2"))
	assert_str(line).is_not_equal(NaviStory.omen_line("koschei"))

func test_omen_roll_rotates_among_the_law_bosses() -> void:
	var t := Navi.table()
	assert_str(NaviRunLaws.omen_boss(3, t, "kikimora", 0)).is_equal("kikimora")
	assert_str(NaviRunLaws.omen_boss(3, t, "kikimora", 1)).is_equal("likho")
	assert_str(NaviRunLaws.omen_boss(3, t, "kikimora", 2)).is_equal("yaga")
	assert_str(NaviRunLaws.omen_boss(7, t, "kikimora", 1)).is_equal("gorynych")

# ---------------- виток events ----------------

func test_navi_new_event_fires_only_when_a_vitok_opens() -> void:
	var m := _meta(5)
	NaviStory.note_new(m, 5, 5)
	assert_array(m.story.fresh).is_empty()
	NaviStory.note_new(m, 5, 6)
	var e: Dictionary = m.story.fresh[0]
	assert_str(String(e.event)).is_equal("navi_new")
	assert_int(int(e.n)).is_equal(6)
	var line := { "id": "x", "npc": "prorok", "when": { "event": "navi_new", "n_min": 6, "n_max": 6 } }
	assert_int(DialogueRules.match_event(line, DialogueRules.events_of(m), m)).is_greater_equal(0)

func test_navi_pick_event_on_descent() -> void:
	var m := _meta(10)
	NaviStory.note_pick(m, 10, 10)
	assert_array(m.story.fresh).is_empty()
	NaviStory.note_pick(m, 10, 8)
	var e: Dictionary = m.story.fresh[0]
	assert_str(String(e.event)).is_equal("navi_pick")
	assert_int(int(e.n)).is_equal(8)
	assert_int(int(e.from)).is_equal(10)
	assert_bool(e.has("up")).is_false()

# ---------------- summary line ----------------

func _win_summary(before: int, after: int, wins: int, story: Dictionary) -> Dictionary:
	return { "outcome": "win", "navi_before": before, "navi_after": after, "navi_max_before": before,
		"navi_max_after": after, "bank_after": { "wins": wins, "story": story } }

func test_summary_line_waits_for_the_scene_of_its_vitok() -> void:
	var sc := NaviStory.summary_scene(6, Tune.table("navi_lines"), Tune.table("navi_scenes"))
	assert_str(sc).is_equal("nv_s06_ne_seichas")
	# the win that opens виток 6 shows nothing of 6 (its scene comes at the base)
	assert_str(NaviStory.summary_for(_win_summary(5, 6, 6, { "flags": {}, "navi_scenes": {} }))).is_equal("Виток 5. " + NaviStory.summary_line(5))
	# conquering 6 before its scene played: nothing
	assert_str(NaviStory.summary_for(_win_summary(6, 7, 7, { "flags": {}, "navi_scenes": {} }))).is_equal("")
	assert_str(NaviStory.summary_for(_win_summary(6, 7, 7, { "flags": {}, "navi_scenes": { sc: true } }))).is_equal("Виток 6. " + NaviStory.summary_line(6))

func test_summary_line_not_shown_when_no_new_vitok_opened() -> void:
	var s := _win_summary(4, 5, 12, { "flags": {}, "navi_scenes": {} })
	s.navi_max_before = 10
	s.navi_max_after = 10
	assert_str(NaviStory.summary_for(s)).is_equal("")

func test_summary_after_the_true_end_closes_then_rotates_from_the_first_line() -> void:
	var epi: Array = Tune.table("navi_lines").get("epilogue_lines", [])
	var st := { "flags": { "nv_true_end": true }, "true_end_wins": 23, "navi_scenes": {} }
	assert_str(NaviStory.summary_for(_win_summary(19, 20, 23, st))).is_equal("Виток 20. " + NaviStory.summary_line(20))
	assert_str(NaviStory.summary_for(_win_summary(20, 20, 24, st))).is_equal(String(epi[0].ru))
	assert_str(NaviStory.summary_for(_win_summary(20, 20, 25, st))).is_equal(String(epi[1].ru))

# ---------------- «Деды» on clear 20 ----------------

func test_dedy_plays_on_the_twentieth_clear_exactly() -> void:
	var t := Tune.table("navi_scenes")
	var sc: Dictionary = NaviStory.scenes(t).nv_true_dedy
	var m := _meta(18, 19)
	for f: String in ["finale_seen", "nv_b19_seen", "nv_v15_ready"]:
		m.story.flags[f] = true
	assert_bool(NaviStory.scene_ready("nv_true_dedy", sc, "win", m)).is_false()  # 19th clear
	m.wins = 19
	assert_bool(NaviStory.scene_ready("nv_true_dedy", sc, "win", m)).is_true()  # 20th clear
	NaviStory.mark_seen("nv_true_dedy", sc, m)
	assert_int(int(m.story.true_end_wins)).is_equal(20)
	DialogueRules.record_run(m, "win", { "tier": 5 }, {}, Tune.table("dialogue"))
	assert_int(m.wins).is_equal(20)
	assert_bool(m.story.flags.has("won_20")).is_true()

# ---------------- station names ----------------

func test_named_row_renames_after_its_flag() -> void:
	var row := { "id": "dolya", "name": "Пряха Доля", "name_after": { "nv_s13_seen": "Пряха Недоля" } }
	var m := _meta(10)
	assert_str(String(Base.named_row(row, m).name)).is_equal("Пряха Доля")
	m.story.flags["nv_s13_seen"] = true
	assert_str(String(Base.named_row(row, m).name)).is_equal("Пряха Недоля")
	assert_str(String(row.name)).is_equal("Пряха Доля")

func test_gor_choice_buttons_come_from_the_line_options() -> void:
	var m := _meta(4)
	m.story.flags["won_4"] = true
	var o := StoryRules.gor_choice_offer(m, StoryRules.boss_bank(), 2)
	var keys: Array = (o.options as Array).map(func(d: Dictionary) -> String: return String(d.key))
	assert_array(keys).is_equal(["free", "kill"])
	assert_str(String(o.options[0].label)).is_not_empty()

# ---------------- the hero's name ----------------

func test_hero_is_zhdan_as_soon_as_he_is_named() -> void:
	assert_str(StoryScene.hero_speaker("Нитка", {})).is_equal("Нитка")
	assert_str(StoryScene.hero_speaker("Нитка", { "hero_named": true })).is_equal("Ждан")
	assert_str(StoryScene.hero_speaker("Страж", { "hero_named": true })).is_equal("Страж")
	assert_str(StoryScene.hero_speaker("", {})).is_equal("Нитка")

func test_first_win_names_the_hero_before_his_answer() -> void:
	var steps: Array = (Tune.table("scenes").first_win as Dictionary).steps
	var named := -1
	var answer := -1
	for i in steps.size():
		if "hero_named" in (steps[i] as Dictionary).get("sets", []):
			named = i
		if (steps[i] as Dictionary).has("hero") and answer < 0 and named >= 0:
			answer = i
	assert_int(named).is_greater_equal(0)
	assert_int(answer).is_greater(named)
