## Сюжет слоями в игре (design/narrative/story-layers.md §1, §6, §8): the navi
## scene steps (if-skips, choice flags, the prompt waits), the scene queue (one
## per call, file order, flag chains), the merged line banks, the omens and the
## data of navi_lines / navi_scenes / navi_boss_lines.
extends GdUnitTestSuite

const FILES: Array[String] = ["navi_lines", "navi_scenes", "navi_boss_lines"]

func _meta(wins: int, navi: int = -1) -> MetaState:
	var m := MetaState.new()
	m.wins = wins
	var n := wins if navi < 0 else navi
	m.extra["navi"] = { "max": n, "pick": n }
	return m

func _scene(steps: Array, m: MetaState) -> StoryScene:
	var s := StoryScene.new()
	s.meta = m
	s.steps = steps
	return s

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Waits up to max_frames for cond (a slow CI runner needs more frames than a
## fixed wait gives); true when it held.
func _until(cond: Callable, max_frames: int = 300) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()

# ---------------- step logic ----------------

func test_step_ok_without_if_always_plays() -> void:
	assert_bool(StoryScene.step_ok({ "who": "potap", "ru": "x" }, {})).is_true()

func test_step_ok_flags_all_and_none_gate_the_step() -> void:
	var st := { "if": { "flags_all": ["a"], "flags_none": ["b"] }, "who": "potap", "ru": "x" }
	assert_bool(StoryScene.step_ok(st, {})).is_false()
	assert_bool(StoryScene.step_ok(st, { "a": true })).is_true()
	assert_bool(StoryScene.step_ok(st, { "a": true, "b": true })).is_false()

func test_step_kind_names_every_kind() -> void:
	assert_str(StoryScene.step_kind({ "cue": "x", "t": 1.0 })).is_equal("cue")
	assert_str(StoryScene.step_kind({ "prompt": "Посмотреть вниз" })).is_equal("prompt")
	assert_str(StoryScene.step_kind({ "choice": [] })).is_equal("choice")
	assert_str(StoryScene.step_kind({ "card": "x", "t": 1.0 })).is_equal("card")
	assert_str(StoryScene.step_kind({ "wait": 1.0 })).is_equal("wait")
	assert_str(StoryScene.step_kind({ "hero": "k" })).is_equal("hero")
	assert_str(StoryScene.step_kind({ "who": "hero", "ru": "x" })).is_equal("line")

func test_apply_choice_sets_only_the_picked_options_flags() -> void:
	var m := _meta(14)
	var st := { "choice": [{ "label": "A", "ru": "a", "sets": ["fa"] }, { "label": "B", "ru": "b", "sets": ["fb"] }] }
	var o := StoryScene.apply_choice(st, 1, m)
	assert_str(String(o.ru)).is_equal("b")
	assert_bool(m.story.flags.has("fb")).is_true()
	assert_bool(m.story.flags.has("fa")).is_false()
	assert_dict(StoryScene.apply_choice(st, 5, m)).is_empty()

func test_scene_skips_steps_whose_if_fails() -> void:
	# Arrange: three waits, the first and the last gated on flags
	var m := _meta(6)
	m.story.flags["have"] = true
	var s := _scene([
		{ "if": { "flags_all": ["missing"] }, "wait": 0.01 },
		{ "wait": 0.01 },
		{ "if": { "flags_none": ["have"] }, "wait": 0.01 },
		{ "if": { "flags_all": ["have"] }, "cue": "staging", "t": 0.02 },
	], m)
	var played: Array = []
	s.step_started.connect(func(i: int, _st: Dictionary) -> void: played.append(i))
	var done := [false]
	s.finished.connect(func() -> void: done[0] = true)
	# Act
	add_child(s)
	# the cue caption stays at least tuning navi_cue_min s (it is read now)
	for i in 4000:
		if done[0]:
			break
		await get_tree().process_frame
	# Assert
	assert_bool(done[0]).is_true()
	assert_array(played).is_equal([1, 3])

func test_prompt_step_waits_for_the_press() -> void:
	# Arrange
	var s := _scene([{ "prompt": "Посмотреть вниз" }], _meta(15))
	var done := [false]
	s.finished.connect(func() -> void: done[0] = true)
	add_child(s)
	await _until(func() -> bool: return s.current is StoryPrompt)
	await _frames(30)
	# Assert: still waiting, the prompt is shown with its label
	assert_bool(done[0]).is_false()
	assert_object(s.current).is_instanceof(StoryPrompt)
	assert_str((s.current as StoryPrompt).label).is_equal("Посмотреть вниз")
	# Act: the press
	(s.current as StoryPrompt).press()
	await _until(func() -> bool: return done[0])
	assert_bool(done[0]).is_true()

func test_choice_step_sets_flags_and_the_hero_says_the_pick() -> void:
	# Arrange
	var m := _meta(14)
	var s := _scene([{ "choice": [{ "label": "Записать", "ru": "Пиши.", "sets": ["nv_koschei_named"] },
		{ "label": "Не писать", "ru": "Не пиши.", "sets": ["nv_koschei_left"] }] }], m)
	var done := [false]
	s.finished.connect(func() -> void: done[0] = true)
	add_child(s)
	await _until(func() -> bool: return s.current is DialogueBox)
	var box := s.current as DialogueBox
	assert_object(box).is_not_null()
	assert_array(Array(box.options)).is_equal(["Записать", "Не писать"])
	# Act: pick the second button
	box.selected = 1
	box.confirm()
	await _until(func() -> bool: return s.current is DialogueBox and s.current != box)
	var said := s.current as DialogueBox
	# Assert
	assert_object(said).is_not_null()
	assert_str(said.text).is_equal("Не пиши.")
	assert_int(s.last_choice).is_equal(1)
	assert_bool(m.story.flags.has("nv_koschei_left")).is_true()
	assert_bool(m.story.flags.has("nv_koschei_named")).is_false()
	said.close()
	await _until(func() -> bool: return done[0])
	assert_bool(done[0]).is_true()
	get_tree().paused = false

func test_navi_scene_uses_navi_names_and_hold() -> void:
	var s: StoryScene = auto_free(StoryScene.navi(null, _meta(6), "nv_s06_ne_seichas"))
	assert_bool(s.hold).is_true()
	assert_bool(s.black).is_false()
	assert_str(String(s.names.get("dolya_sister", ""))).is_equal("Доля")
	assert_str(String(s.names.get("old_man", ""))).is_equal("Старик")  # scenes.json fallback
	assert_int(s.steps.size()).is_greater(5)
	var w: StoryScene = auto_free(StoryScene.navi(null, _meta(15), "nv_true_dedy"))
	assert_bool(w.black).is_true()

func test_old_first_win_scene_keeps_its_shape() -> void:
	var s: StoryScene = auto_free(StoryScene.first_win(null, MetaState.new()))
	assert_bool(s.hold).is_false()
	assert_str(s.scene_id).is_equal("")
	assert_array(s.sets).contains(["first_win_seen"])

# ---------------- triggers ----------------

func test_next_scene_plays_one_in_file_order() -> void:
	var t := { "scenes": { "a": { "trigger": { "wins_min": 6 } }, "b": { "trigger": { "wins_min": 6 } } } }
	var m := _meta(7)
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("a")
	NaviStory.mark_seen("a", t.scenes.a, m)
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("b")
	NaviStory.mark_seen("b", t.scenes.b, m)
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("")

func test_real_queue_chains_by_flags_and_waits_for_the_finale() -> void:
	var t := Tune.table("navi_scenes")
	var m := _meta(8)
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("nv_s06_ne_seichas")
	NaviStory.mark_seen("nv_s06_ne_seichas", NaviStory.scenes(t).nv_s06_ne_seichas, m)
	assert_bool(m.story.flags.has("nv_s06_seen")).is_true()
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("nv_s07_litsa")
	NaviStory.mark_seen("nv_s07_litsa", NaviStory.scenes(t).nv_s07_litsa, m)
	# the scene 8 waits for the finale, and the later ones wait for it
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("")
	m.story.flags["finale_seen"] = true
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("nv_s08_slushateli")

func test_no_scene_before_win_6() -> void:
	assert_str(NaviStory.next_scene(Tune.table("navi_scenes"), "base_visit", _meta(5))).is_equal("")

func _dedy_flags(m: MetaState) -> MetaState:
	for f: String in ["finale_seen", "nv_b19_seen", "nv_v15_ready"]:
		m.story.flags[f] = true
	return m

func test_true_ending_plays_on_the_20th_clear_counting_the_win_in_progress() -> void:
	# meta.wins is 19 while the 20th win is scored (record_run adds it later)
	var t := Tune.table("navi_scenes")
	var m := _dedy_flags(_meta(19, 19))
	assert_str(NaviStory.next_scene(t, "win", m)).is_equal("nv_true_dedy")
	assert_str(NaviStory.next_scene(t, "win", _dedy_flags(_meta(18, 19)))).is_equal("")
	assert_str(NaviStory.next_scene(t, "win", _dedy_flags(_meta(19, 18)))).is_equal("")
	m.story.flags["nv_true_end"] = true
	assert_str(NaviStory.next_scene(t, "win", m)).is_equal("")

func test_win_moment_counts_the_current_win_but_base_visit_does_not() -> void:
	var t := { "scenes": { "w": { "trigger": { "on": "win", "win_n": 3 } }, "b": { "trigger": { "win_n": 3 } } } }
	assert_str(NaviStory.next_scene(t, "win", _meta(2))).is_equal("w")
	assert_str(NaviStory.next_scene(t, "base_visit", _meta(2))).is_equal("")
	assert_str(NaviStory.next_scene(t, "base_visit", _meta(3))).is_equal("b")

func test_lair_scene_needs_its_boss() -> void:
	var t := Tune.table("navi_scenes")
	var m := _meta(12, 11)
	m.story.flags["finale_seen"] = true
	# «Сундук» waits for «Слово за слово» (review2 logic #18)
	assert_str(NaviStory.next_scene(t, "lair", m, "koschei")).is_equal("")
	m.story.flags["nv_b11_seen"] = true
	assert_str(NaviStory.next_scene(t, "lair", m, "koschei")).is_equal("nv_b12_sunduk")
	assert_str(NaviStory.next_scene(t, "lair", m, "likho")).is_equal("")
	# «Дальше» stands first in the file (review2 logic B11): it follows the finale at once
	assert_str(NaviStory.next_scene(t, "base_visit", m)).is_equal("nv_s05_dalshe")

func test_navi_for_returns_null_without_a_ready_scene() -> void:
	assert_object(StoryScene.navi_for(null, _meta(0), "base_visit")).is_null()
	var s: StoryScene = auto_free(StoryScene.navi_for(null, _meta(6), "base_visit"))
	assert_str(s.scene_id).is_equal("nv_s06_ne_seichas")

# ---------------- banks, omens, summary ----------------

func test_hero_bank_holds_both_files() -> void:
	var bank := StoryRules.hero_bank()
	var ids := bank.map(func(l: Dictionary) -> String: return String(l.id))
	assert_array(ids).contains(["hero_nv_child"])
	assert_int(bank.size()).is_equal((Tune.table("dialogue").hero_lines as Array).size() + NaviStory.hero_lines().size())
	assert_str(String(StoryRules.hero_line(bank, "nv_dolya_child", {}).get("id", ""))).is_equal("hero_nv_child")

func test_boss_bank_holds_both_files_and_finds_navi_stage() -> void:
	var bank := StoryRules.boss_bank()
	assert_int(bank.size()).is_equal((Tune.table("dialogue").boss_lines as Array).size() + NaviStory.boss_lines().size())
	var m := _meta(19, 19)
	var l := StoryRules.boss_line(bank, "koschei", "navi_stage", StoryRules.boss_ctx(m, "koschei", 0))
	assert_str(String(l.get("id", ""))).is_equal("nv_kos_stage_15")
	m.extra["navi"] = { "max": 20, "pick": 20 }
	m.story.flags["nv_true_end"] = true
	m.story.flags["nv_koschei_named"] = true
	l = StoryRules.boss_line(bank, "koschei", "navi_stage", StoryRules.boss_ctx(m, "koschei", 0))
	assert_str(String(l.get("id", ""))).is_equal("nv_kos_stage_20")

func test_omen_line_by_boss_and_never_a_base_line() -> void:
	assert_str(NaviStory.omen_line("likho")).contains("глаз")
	assert_str(NaviStory.omen_line("nobody")).is_equal("")
	for l: Dictionary in DialogueRules.make(Tune.table("dialogue")).lines:
		assert_str(String(l.npc)).is_not_equal("omen")

func test_summary_line_per_turn() -> void:
	assert_str(NaviStory.summary_line(1)).is_equal("Навь запомнила твой шаг.")
	assert_str(NaviStory.summary_line(0)).is_equal("")
	var scr: RunSummaryScreen = auto_free(RunSummaryScreen.new())
	# the win that conquered виток 4 (no scene of its own) and opened 5
	scr.summary = { "outcome": "win", "navi_before": 4, "navi_after": 5, "navi_max_before": 4, "navi_max_after": 5 }
	assert_str(scr.navi_line()).is_equal("Виток 4. " + NaviStory.summary_line(4))
	scr.summary = { "outcome": "dead", "navi_after": 3 }
	assert_str(scr.navi_line()).is_equal("")

func test_epilogue_line_rotates_after_the_true_end() -> void:
	var epi: Array = Tune.table("navi_lines").epilogue_lines
	var fl := { "nv_true_end": true }
	assert_str(NaviStory.epilogue_line(20, fl)).is_equal("")
	assert_str(NaviStory.epilogue_line(21, {})).is_equal("")
	assert_str(NaviStory.epilogue_line(21, fl)).is_equal(String(epi[0].ru))
	assert_str(NaviStory.epilogue_line(21 + epi.size(), fl)).is_equal(String(epi[0].ru))
	assert_str(NaviStory.epilogue_line(22, fl)).is_equal(String(epi[1].ru))

func test_summary_shows_the_epilogue_instead_of_the_turn_line() -> void:
	var scr: RunSummaryScreen = auto_free(RunSummaryScreen.new())
	scr.summary = { "outcome": "win", "navi_before": 19, "navi_after": 20, "bank_after": { "wins": 22, "story": { "flags": { "nv_true_end": true } } } }
	assert_str(scr.navi_line()).is_equal(NaviStory.epilogue_line(21, { "nv_true_end": true }))
	scr.summary.bank_after.wins = 21
	assert_str(scr.navi_line()).is_equal(NaviStory.summary_line(20))
	scr.summary.bank_after.wins = 20
	assert_str(scr.navi_line()).is_equal("Виток 19. " + NaviStory.summary_line(19))

func test_ofenya_leaves_the_base_after_the_true_end_with_his_girl() -> void:
	var cfg := Tune.table("base")
	var row: Dictionary = (cfg.stations as Array).filter(func(r: Dictionary) -> bool: return r.id == "ofenya")[0]
	var m := _meta(22)
	m.bosses = { "kikimora": 1 }
	m.story.flags["nv_true_end"] = true
	assert_bool(Base.station_open(row, m)).is_true()
	assert_array(Base.present(cfg, m)).contains(["ofenya"])
	m.story.flags["nv_girl_found"] = true
	assert_bool(Base.station_open(row, m)).is_false()
	assert_array(Base.present(cfg, m)).not_contains(["ofenya"])
	assert_array(Base.present(cfg, m)).contains(["dolya", "potap"])
	var picked := DialogueRules.make(Tune.table("dialogue")).pick_visit(Base.present(cfg, m), m)
	assert_bool(picked.has("ofenya")).is_false()

func test_when_keys_of_the_layers_check_the_save() -> void:
	var m := _meta(6, 4)
	m.extra["navi"] = { "max": 7, "pick": 4 }
	m.hosts.append("a")
	m.hosts.append("b")
	assert_bool(NaviStory.when_ok({ "navi_min": 4, "navi_max": 4, "navi_reached_min": 7, "wins_min": 6, "wins_max": 6, "hosts_min": 2 }, m)).is_true()
	assert_bool(NaviStory.when_ok({ "navi_min": 5 }, m)).is_false()
	assert_bool(NaviStory.when_ok({ "navi_reached_min": 8 }, m)).is_false()
	assert_bool(NaviStory.when_ok({ "wins_max": 5 }, m)).is_false()
	assert_bool(NaviStory.when_ok({ "hosts_min": 3 }, m)).is_false()

# ---------------- data ----------------

func _ids(arr: Array) -> Array:
	return arr.map(func(l: Dictionary) -> String: return String(l.get("id", "")))

func test_navi_line_ids_unique_and_not_in_dialogue() -> void:
	var dlg := Tune.table("dialogue")
	var base: Dictionary = {}
	for k: String in ["lines", "hero_lines", "boss_lines"]:
		for id: String in _ids(dlg.get(k, [])):
			base[id] = true
	var seen: Dictionary = {}
	for id: String in _ids(NaviStory.lines()) + _ids(NaviStory.hero_lines()) + _ids(NaviStory.boss_lines()):
		assert_bool(seen.has(id)).override_failure_message("duplicate id " + id).is_false()
		assert_bool(base.has(id)).override_failure_message("id clashes with dialogue.json: " + id).is_false()
		seen[id] = true

func test_every_when_key_is_known() -> void:
	for l: Dictionary in NaviStory.lines() + NaviStory.boss_lines():
		for k: String in (l.get("when", {}) as Dictionary):
			assert_bool(k in DialogueRules.WHEN_KEYS).override_failure_message("%s: when %s" % [l.id, k]).is_true()

func test_every_after_id_exists() -> void:
	var dlg := Tune.table("dialogue")
	var known: Dictionary = {}
	# boss once-lines are kept in story.said too: a base answer may wait for its boss line
	for id: String in _ids(dlg.lines) + _ids(dlg.hero_lines) + _ids(NaviStory.lines()) + _ids(NaviStory.hero_lines()) + _ids(dlg.boss_lines) + _ids(NaviStory.boss_lines()):
		known[id] = true
	for l: Dictionary in NaviStory.lines():
		for a: String in l.get("after", []):
			assert_bool(known.has(a)).override_failure_message("%s after %s" % [l.id, a]).is_true()
	for h: Dictionary in NaviStory.hero_lines():
		for a: String in String(h.after).split("|"):
			assert_bool(known.has(a)).override_failure_message("%s after %s" % [h.id, a]).is_true()

func test_every_scene_speaker_and_step_kind_is_known() -> void:
	var t := Tune.table("navi_scenes")
	var names: Dictionary = (Tune.table("scenes").names as Dictionary).merged(t.names)
	var keys := ["who", "ru", "hero", "card", "sub", "t", "wait", "cue", "prompt", "choice", "if", "head"]  # head: r4 ТЗ-WR-01, a chorus step names its head
	for id: String in NaviStory.scenes(t):
		for st: Dictionary in NaviStory.scenes(t)[id].steps:
			if st.has("who"):
				assert_bool(names.has(String(st.who))).override_failure_message("%s: speaker %s" % [id, st.who]).is_true()
			for k: String in st:
				assert_bool(k in keys).override_failure_message("%s: step key %s" % [id, k]).is_true()
			if st.has("choice"):
				assert_int((st.choice as Array).size()).is_equal(2)

func test_navi_files_parse_and_lines_fit_the_box() -> void:
	for f: String in FILES:
		var txt := FileAccess.get_file_as_string("res://assets/data/%s.json" % f)
		var d: Variant = JSON.parse_string(txt)
		assert_bool(d is Dictionary).override_failure_message(f + " does not parse").is_true()
		if not d is Dictionary:
			continue
		var texts: Array = []
		for k: String in ["lines", "hero_lines", "summary_lines", "epilogue_lines", "boss_lines"]:
			for l: Dictionary in (d as Dictionary).get(k, []):
				texts.append(String(l.get("ru", "")))
		for sc: Dictionary in ((d as Dictionary).get("scenes", {}) as Dictionary).values():
			for st: Dictionary in sc.get("steps", []):
				texts.append(String(st.get("ru", "")))
				texts.append(String(st.get("sub", "")))
				for o: Dictionary in st.get("choice", []):
					texts.append(String(o.get("ru", "")))
		for s: String in texts:
			assert_int(s.length()).override_failure_message("%s: %d chars: %s" % [f, s.length(), s]).is_less_equal(120)
