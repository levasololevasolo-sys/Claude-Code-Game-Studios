## Story review round 3 (review3 logic / canon / engagement), code and data
## side: a story head line comes before the teacher's news (canon B1), the
## visit's picks wait for its navi scene (logic N2), the summary lines queue
## instead of overwriting each other (N3, engagement B4/B5), an old save hears
## the Пророк's law of the виток it opens on (N6), the window-bound seeds are
## lead lines (#11), the Пророк's first law is the виток-1 lead (canon B16),
## Потап confesses after Баюн's tale (canon r1 #48) and Кощей's confessions
## play once (engagement B2).
extends GdUnitTestSuite

func _meta(wins: int, navi: int = -1) -> MetaState:
	var m := MetaState.new()
	m.wins = wins
	var n := wins if navi < 0 else navi
	m.extra["navi"] = { "max": n, "pick": n }
	return m

func _ids(q: Array) -> Array:
	return q.map(func(l: Dictionary) -> String: return String(l.id))

func _line(id: String) -> Dictionary:
	for l: Dictionary in (Tune.table("dialogue").get("lines", []) as Array) + NaviStory.lines():
		if String(l.get("id", "")) == id:
			return l
	return {}

func _boss_line(id: String) -> Dictionary:
	for l: Dictionary in NaviStory.boss_lines():
		if String(l.get("id", "")) == id:
			return l
	return {}

# ---------------- canon B1: the story line before the news ----------------

func test_first_death_line_comes_before_the_parry_news() -> void:
	var news := { "id": "unlock_parry", "ru": "n", "unlock": "parry" }
	var head := _line("dolya_first_death")
	assert_bool(Base.story_head(head)).is_true()
	assert_array(_ids(Base.talk_queue([news], head, false, "talk"))).is_equal(["dolya_first_death", "unlock_parry"])
	# an everyday line still lets the news go first
	var plain := { "id": "dolya_win_2", "ru": "l", "priority": 60, "when": { "event": "runs" } }
	assert_bool(Base.story_head(plain)).is_false()
	assert_array(_ids(Base.talk_queue([news], plain, false, "talk"))).is_equal(["unlock_parry", "dolya_win_2"])
	# a lead line follows both
	var law := { "id": "nv_prorok_w5", "ru": "w" }
	assert_array(_ids(Base.talk_queue([news, law], head, false, "talk"))).is_equal(["dolya_first_death", "unlock_parry", "nv_prorok_w5"])

func test_hero_first_question_answers_the_first_death_line() -> void:
	var l := StoryRules.hero_line(StoryRules.hero_bank(), "dolya_first_death", {})
	assert_str(String(l.get("id", ""))).is_equal("hero_first_visit")
	assert_dict(StoryRules.hero_line(StoryRules.hero_bank(), "unlock_parry", {})).is_empty()

# ---------------- logic N2: the picks wait for the scene ----------------

func test_plan_visit_picks_once() -> void:
	var b: Base = auto_free(Base.new())
	b.meta = _meta(0)
	b.meta.runs = 1
	DialogueRules.record_run(b.meta, "dead", { "tier": 1, "killer_id": "" }, {}, Tune.table("dialogue"))
	b.rules = DialogueRules.make(Tune.table("dialogue"))
	assert_bool(b.planned).is_false()
	b.plan_visit()
	assert_bool(b.planned).is_true()
	assert_str(String(b.picked.dolya.id)).is_equal("dolya_first_death")
	var visits := int(b.meta.story.visits)
	b.plan_visit()
	assert_int(int(b.meta.story.visits)).is_equal(visits)

func test_koschei_plea_is_stale_after_the_name_scene() -> void:
	var w: Dictionary = _line("nv_bayun_koschei_plea").when
	assert_array(w.flags_none).contains(["nv_s14_seen"])

# ---------------- logic N3 / engagement B4, B5: the summary queue ----------------

func _win(before: int, max_before: int, max_after: int) -> Dictionary:
	return { "outcome": "win", "navi_before": before, "navi_after": max_after, "navi_max_before": max_before, "navi_max_after": max_after }

func test_lagging_summaries_queue_and_none_is_lost() -> void:
	var m := _meta(8, 8)
	# виток 6 and 7 conquered before their scenes played
	assert_str(NaviStory.summary_settle(m, _win(6, 6, 7))).is_equal("")
	assert_str(NaviStory.summary_settle(m, _win(7, 7, 8))).is_equal("")
	assert_array(NaviStory.pending(m)).is_equal([6, 7])
	# both scenes played: one line per win, oldest first, marked late
	m.story["navi_scenes"] = { "nv_s06_ne_seichas": true, "nv_s07_litsa": true }
	assert_str(NaviStory.summary_settle(m, _win(8, 8, 9))).is_equal("Позади виток 6. " + NaviStory.summary_line(6))
	assert_array(NaviStory.pending(m)).is_equal([7, 8])
	assert_str(NaviStory.summary_settle(m, _win(9, 9, 10))).is_equal("Позади виток 7. " + NaviStory.summary_line(7))
	# a new line that is ready at once waits behind the queue instead of erasing it
	assert_array(NaviStory.pending(m)).is_equal([8, 9])

func test_on_time_summary_keeps_its_plain_number() -> void:
	var m := _meta(5, 5)
	assert_str(NaviStory.summary_settle(m, _win(4, 4, 5))).is_equal("Виток 4. " + NaviStory.summary_line(4))
	assert_bool(m.story.has("sum_pending")).is_false()

func test_old_one_slot_pending_is_read_as_a_queue() -> void:
	var m := _meta(8, 8)
	m.story["sum_pending"] = 6
	assert_array(NaviStory.pending(m)).is_equal([6])

func test_true_end_drops_the_queue() -> void:
	var m := _meta(20, 20)
	m.story["sum_pending"] = [17, 18]
	m.story.flags["nv_true_end"] = true
	m.story["true_end_wins"] = 20
	assert_str(NaviStory.summary_settle(m, _win(19, 19, 20))).is_equal("Виток 19. " + NaviStory.summary_line(19))
	assert_bool(m.story.has("sum_pending")).is_false()

func test_vitok_19_line_waits_for_dedy_and_closes_it() -> void:
	assert_str(NaviStory.summary_scene(19, Tune.table("navi_lines"), Tune.table("navi_scenes"))).is_equal("nv_true_dedy")
	assert_int(NaviStory.closing_vitok()).is_equal(19)
	# a «Деды» clear on виток 20 (a lagging player) closes without a wrong number
	var st := { "flags": { "nv_true_end": true }, "true_end_wins": 30, "navi_scenes": {} }
	var s := { "outcome": "win", "navi_before": 20, "navi_after": 20, "navi_max_before": 20, "navi_max_after": 20, "bank_after": { "wins": 30, "story": st } }
	assert_str(NaviStory.summary_for(s)).is_equal(NaviStory.summary_line(19))
	# the виток-20 line is the first post-game line
	assert_str(NaviStory.postgame_line(31, st.flags, 30)).is_equal(NaviStory.summary_line(20))
	assert_str(NaviStory.summary_line(20)).is_not_empty()

# ---------------- logic N6: an old save hears w3 ----------------

func test_old_save_gets_the_law_of_the_vitok_it_opens_on() -> void:
	var m := MetaState.new()
	m.wins = 5
	assert_int(Navi.reached(m)).is_equal(3)
	var ev: Array = (m.story.fresh as Array).filter(func(e: Dictionary) -> bool: return String(e.event) == "navi_new")
	assert_int(ev.size()).is_equal(1)
	if ev.size() == 1:
		assert_int(int(ev[0].n)).is_equal(3)
	var r := DialogueRules.make(Tune.table("dialogue"))
	var p := r.pick_visit(["prorok"], m)
	assert_array(_ids(r.pick_leads(["prorok"], m, p).get("prorok", []))).is_equal(["nv_prorok_w3"])
	# a new save: no event
	var n := MetaState.new()
	Navi.state(n)
	assert_array(n.story.get("fresh", [])).is_empty()

# ---------------- #11, canon B16: lead lines ----------------

func test_window_seeds_are_lead_lines_and_never_take_the_slot() -> void:
	for id: String in ["nv_sova_v1", "nv_sova_v3", "nv_potap_v1", "nv_potap_v3", "nv_dolya_v4", "nv_potap_s11",
			"nv_potap_b12", "nv_dolya_s12", "nv_ofenya_v12", "nv_prorok_w1"]:
		assert_bool(bool(_line(id).get("lead", false))).override_failure_message(id).is_true()
	# Потап's seed plays after his picked line on the first-win visit
	var m := _meta(1, 1)
	var r := DialogueRules.make(Tune.table("dialogue"))
	var p := r.pick_visit(["potap"], m)
	assert_str(String(p.get("potap", {}).get("id", ""))).is_not_equal("nv_potap_v1")
	assert_array(_ids(r.pick_leads(["potap"], m, p).get("potap", []))).contains(["nv_potap_v1"])

func test_prorok_first_law_leads_his_meeting() -> void:
	var m := _meta(1, 1)
	m.story.fresh = [{ "event": "win", "n": 1 }, { "event": "navi_new", "n": 1 }]
	var r := DialogueRules.make(Tune.table("dialogue"))
	var p := r.pick_visit(["prorok"], m)
	assert_str(String(p.prorok.id)).is_equal("prorok_meet")
	assert_array(_ids(r.pick_leads(["prorok"], m, p).get("prorok", []))).is_equal(["nv_prorok_w1"])
	assert_str(String(StoryRules.hero_line(StoryRules.hero_bank(), "nv_prorok_w1", {}).get("id", ""))).is_equal("hero_nv_prorok_w1")

# ---------------- canon r1 #48: the confession after the tale ----------------

func test_potap_confesses_after_the_tale_and_the_tale_starts_from_the_serpent_win() -> void:
	assert_array(_line("potap_confess").when.flags_all).contains(["won_1", "fall_told"])
	assert_array(_line("bayun_fall_1").when.flags_all).is_equal(["boss_freed_gorynych"])

# ---------------- engagement B1/B2: Кощей ----------------

func test_koschei_confessions_play_once_and_the_needle_plea_has_its_own_words() -> void:
	for id: String in ["nv_kos_stage_11", "nv_kos_stage_20", "nv_kos_stage_20b"]:
		assert_bool(bool(_boss_line(id).once)).override_failure_message(id).is_true()
	for id: String in ["nv_kos_stage_11a", "nv_kos_stage_20c", "nv_kos_stage_20d"]:
		assert_bool(bool(_boss_line(id).once)).override_failure_message(id).is_false()
	for id: String in ["nv_kos_stage_15", "nv_kos_stage_15b"]:
		assert_bool(String(_boss_line(id).ru).begins_with("Сломаешь иглу")).override_failure_message(id).is_false()

func test_dedy_prompt_does_not_read_as_skip() -> void:
	var steps: Array = NaviStory.scenes(Tune.table("navi_scenes")).nv_true_dedy.steps
	var prompts := steps.filter(func(st: Dictionary) -> bool: return st.has("prompt")).map(func(st: Dictionary) -> String: return String(st.prompt))
	assert_array(prompts).contains(["Пустить"])
	assert_array(prompts).not_contains(["Пропустить"])

# ---------------- review 4: lead cap, Потап's own fall line ----------------

func test_an_npc_says_at_most_one_lead_line_per_visit() -> void:
	# Arrange: a mid-game save where several Потап seeds are open at once
	for wins: int in [1, 3, 6, 12]:
		var m := _meta(wins)
		var r := DialogueRules.make(Tune.table("dialogue"))
		# Act
		var leads := r.pick_leads(["potap", "sova", "dolya", "bayun", "chur", "ofenya"], m, r.pick_visit(["potap", "sova", "dolya", "bayun", "chur", "ofenya"], m))
		# Assert
		for npc: String in leads:
			assert_int((leads[npc] as Array).size()).override_failure_message("%s at %d wins" % [npc, wins]).is_less_equal(1)

func test_potap_tells_the_fall_himself_when_the_cat_never_did() -> void:
	var l := _line("potap_fall_own")
	assert_array(l.get("sets", [])).contains(["fall_told"])
	assert_array(l.when.get("flags_none", [])).contains(["fall_told"])
	assert_int(int(l.when.get("wins_min", 0))).is_equal(4)
