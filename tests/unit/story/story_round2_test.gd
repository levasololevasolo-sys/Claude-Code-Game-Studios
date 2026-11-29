## Story review round 2, code side (review2 logic / canon / engagement): the
## teacher's news no longer hides the NPC's line (logic B1), once-lines and
## their flags are recorded when heard (B2), the Пророк's виток lines lead his
## talk on the `navi_new` event (B3, #10), the fresh cap keeps the story events
## (B15), the Змей's choice has no default (B5), the omen names a boss of this
## run (B7), the hero's line can get the NPC's answer (#22), the summary line
## of a lagging scene waits instead of being lost (B12) and the cue caption
## reads slower and yields to the interact key (engagement B3).
extends GdUnitTestSuite

func _meta(wins: int, navi: int = -1) -> MetaState:
	var m := MetaState.new()
	m.wins = wins
	var n := wins if navi < 0 else navi
	m.extra["navi"] = { "max": n, "pick": n }
	return m

func _line(id: String, npc: String, pr: int, when: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var l := { "id": id, "npc": npc, "ru": id, "priority": pr, "once": true, "when": when, "after": [], "sets": [] }
	l.merge(extra, true)
	return l

# ---------------- B1: the news goes first, the line still plays ----------------

func test_teacher_with_news_keeps_its_first_death_line() -> void:
	# Arrange: the first visit after dying in run 1 (Пряха has the parry news)
	var m := _meta(0)
	m.runs = 1
	DialogueRules.record_run(m, "dead", { "tier": 1, "killer_id": "" }, {}, Tune.table("dialogue"))
	var rules := DialogueRules.make(Tune.table("dialogue"))
	# Act
	var plan := Base.visit_plan(rules, m, true)
	# Assert: Пряха's first-death line is picked AND the news leads her talk
	assert_str(String(plan.picked.dolya.id)).is_equal("dolya_first_death")
	var leads: Array = plan.leads.get("dolya", [])
	assert_int(leads.size()).is_equal(1)
	assert_str(String(leads[0].unlock)).is_equal("parry")

func test_talk_queue_news_then_line_once_then_line_again_for_talk_npcs() -> void:
	var news := { "id": "unlock_parry", "ru": "n", "unlock": "parry" }
	var line := { "id": "dolya_first_death", "ru": "l" }
	var q := Base.talk_queue([news], line, false, "talk")
	assert_array(q.map(func(l: Dictionary) -> String: return String(l.id))).is_equal(["unlock_parry", "dolya_first_death"])
	# a second use: no news again; a talk NPC repeats its line, a menu NPC goes to the menu
	assert_array(Base.talk_queue([news], line, true, "talk").map(func(l: Dictionary) -> String: return String(l.id))).is_equal(["dolya_first_death"])
	assert_array(Base.talk_queue([news], line, true, "shop")).is_empty()
	assert_array(Base.talk_queue([], {}, false, "talk")).is_empty()
	# a lead line (the Пророк's виток law) follows the picked line
	var law := { "id": "nv_prorok_w5", "ru": "w" }
	assert_array(Base.talk_queue([law], { "id": "nv_prorok_v5", "ru": "v" }, false, "talk").map(func(l: Dictionary) -> String: return String(l.id))).is_equal(["nv_prorok_v5", "nv_prorok_w5"])

func test_old_save_hears_the_law_line_on_the_prorok_first_meeting() -> void:
	# Arrange: an old save meets the Пророк the visit it opens виток 4
	var m := _meta(5, 4)
	m.story.fresh = [{ "event": "navi_new", "n": 4 }]
	var r := DialogueRules.make(Tune.table("dialogue"))
	# Act
	var p := r.pick_visit(["prorok"], m)
	var leads := r.pick_leads(["prorok"], m, p)
	# Assert: prorok_meet first, his law line right after it
	assert_str(String(p.prorok.id)).is_equal("prorok_meet")
	assert_array((leads.get("prorok", []) as Array).map(func(l: Dictionary) -> String: return String(l.id))).is_equal(["nv_prorok_w4"])

# ---------------- B2: recorded when heard ----------------

func test_visit_plan_records_nothing_until_the_line_is_heard() -> void:
	var m := _meta(0)
	var r := DialogueRules.make({ "lines": [_line("secret", "ofenya", 95, { "event": "runs" }, { "sets": ["nv_girl_found"] })] })
	var p := r.pick_visit(["ofenya"], m)
	r.apply_visit(p, m, false)
	assert_bool(m.story.said.has("secret")).is_false()
	assert_bool(m.story.flags.has("nv_girl_found")).is_false()
	assert_int(int(m.story.visits)).is_equal(1)
	# not heard: the line is picked again on the next visit
	assert_str(String(r.pick_visit(["ofenya"], m).ofenya.id)).is_equal("secret")
	# heard: said and its flag set
	r.apply_line(p.ofenya, m)
	assert_bool(m.story.said.has("secret")).is_true()
	assert_bool(m.story.flags.has("nv_girl_found")).is_true()

func test_apply_line_of_news_sets_told() -> void:
	var m := _meta(0)
	var r := DialogueRules.make({ "lines": [] })
	r.apply_line({ "id": "unlock_parry", "ru": "n", "unlock": "parry" }, m)
	assert_bool(m.story.flags.has("told_parry")).is_true()

# ---------------- B3 / #10: the Пророк's виток lines lead ----------------

func test_prorok_law_line_follows_navi_new_not_the_picked_vitok() -> void:
	# Arrange: виток 5 was opened on a skipped visit, the player stands on 6 now
	var m := _meta(5, 6)
	m.story.said["prorok_meet"] = true
	m.story.fresh = [{ "event": "navi_new", "n": 5 }, { "event": "navi_new", "n": 6 }]
	var r := DialogueRules.make(Tune.table("dialogue"))
	# Act
	var leads := r.pick_leads(["prorok"], m)
	var ids: Array = (leads.get("prorok", []) as Array).map(func(l: Dictionary) -> String: return String(l.id))
	# Assert: both law lines lead, in виток order
	assert_array(ids).is_equal(["nv_prorok_w5", "nv_prorok_w6"])

func test_lead_lines_leave_the_prorok_slot_for_his_other_lines() -> void:
	var m := _meta(2, 3)
	m.story.said["prorok_meet"] = true
	m.story.fresh = [{ "event": "win", "n": 2 }, { "event": "navi_new", "n": 3 }]
	var r := DialogueRules.make(Tune.table("dialogue"))
	var p := r.pick_visit(["prorok"], m)
	assert_str(String(p.prorok.id)).is_not_equal("nv_prorok_w3")
	assert_str(String(p.prorok.id)).is_equal("nv_prorok_v2")

# ---------------- B15: the fresh cap ----------------

func test_merge_fresh_drops_minor_events_before_story_events() -> void:
	var old := [{ "event": "win", "n": 2 }, { "event": "boss_beaten", "boss": "a" }, { "event": "navi_new", "n": 3 }]
	var out := DialogueRules.merge_fresh(old, [{ "event": "rune_first" }, { "event": "first_death" }], 3)
	assert_array(out.map(func(e: Dictionary) -> String: return String(e.event))).is_equal(["win", "navi_new", "first_death"])

func test_story_record_run_keeps_the_cap() -> void:
	var m := _meta(0)
	var ev: Array = []
	for i in 30:
		ev.append({ "event": "boss_beaten", "boss": "b%d" % i })
	m.story.fresh = ev
	StoryRules.record_run(m, "dead", { "story_ev": [{ "event": "god_first" }] })
	assert_int((m.story.fresh as Array).size()).is_less_equal(int(Tune.f("story_fresh_max")))

# ---------------- B5: the Змей's choice ----------------

func test_gor_choice_key_has_no_default() -> void:
	var opts := StoryRules.GOR_CHOICE_OPTIONS
	assert_str(StoryRules.gor_choice_key(opts, -1)).is_equal("")
	assert_str(StoryRules.gor_choice_key(opts, 1)).is_equal("kill")

func test_gor_choice_has_an_answer_for_both_keys() -> void:
	var m := _meta(4)
	m.story.flags["won_4"] = true
	for k: String in ["free", "kill"]:
		assert_dict(StoryRules.gor_choice_answer(m, StoryRules.boss_bank(), k, 3)).is_not_empty()

# ---------------- B7: the omen names a boss of this run ----------------

func test_omen_skips_the_boss_absent_from_this_run() -> void:
	var t := Navi.table()
	for roll in 12:
		var b := NaviRunLaws.omen_boss(3, t, "kikimora", roll, ["likho"])
		assert_str(b).is_not_equal("likho")
		assert_str(b).is_not_equal("")

func test_omen_absent_boss_follows_the_alternation() -> void:
	var row: Dictionary = Tune.table("locations").get("2", {})
	assert_array(NaviRunLaws.absent_bosses({ "2": row }, { "likho": 1 })).is_equal(["likho"])
	assert_array(NaviRunLaws.absent_bosses({ "2": row }, { "likho": 1, "yaga": 1 })).is_equal(["yaga"])

# ---------------- #22: the NPC answers the hero ----------------

func test_npc_reply_to_a_hero_line() -> void:
	var said := {}
	var r := Base.reply_to("hero_nv_buckle", said)
	assert_str(String(r.get("id", ""))).is_equal("nv_potap_buckle_reply")
	said["hero:nv_potap_buckle_reply"] = true
	assert_dict(Base.reply_to("hero_nv_buckle", said)).is_empty()
	# a hero line answering a hero line is not a reply (only DLG_ texts are)
	assert_dict(Base.reply_to("nv_dolya_child", {})).is_empty()

# ---------------- B12 / canon B3: summary lines ----------------

func test_dedy_clear_closes_with_the_line_of_the_vitok_conquered() -> void:
	var st := { "flags": { "nv_true_end": true }, "true_end_wins": 20, "navi_scenes": {} }
	var s := { "outcome": "win", "navi_before": 19, "navi_after": 20, "navi_max_before": 19,
		"navi_max_after": 20, "bank_after": { "wins": 20, "story": st } }
	assert_str(NaviStory.summary_for(s)).is_equal("Виток 19. " + NaviStory.summary_line(19))

func test_summary_of_a_lagging_scene_waits_for_a_later_win() -> void:
	# Arrange: виток 6 conquered before «Не сейчас» played
	var m := _meta(7, 7)
	var s := { "outcome": "win", "navi_before": 6, "navi_after": 7, "navi_max_before": 6, "navi_max_after": 7 }
	# Act / Assert: nothing now, kept for later
	assert_str(NaviStory.summary_settle(m, s)).is_equal("")
	assert_array(NaviStory.pending(m)).is_equal([6])
	# the scene played; the next win opens no виток: the waiting line shows once,
	# marked as a виток behind (review3 engagement B5)
	m.story["navi_scenes"] = { "nv_s06_ne_seichas": true }
	m.wins = 8
	var s2 := { "outcome": "win", "navi_before": 7, "navi_after": 7, "navi_max_before": 7, "navi_max_after": 7 }
	assert_str(NaviStory.summary_settle(m, s2)).is_equal("Позади виток 6. " + NaviStory.summary_line(6))
	assert_bool(m.story.has("sum_pending")).is_false()

# ---------------- engagement B3: captions ----------------

func test_caption_reads_at_fourteen_chars_a_second_and_three_seconds_least() -> void:
	assert_float(Tune.f("navi_cue_cps")).is_equal(14.0)
	assert_float(Tune.f("navi_cue_min")).is_equal(3.0)
	assert_float(StoryCaption.duration("Ночь.", 1.0, Tune.f("navi_cue_min"), Tune.f("navi_cue_cps"))).is_equal(3.0)

func test_caption_tap_advances_and_hold_keeps_it() -> void:
	var c: StoryCaption = auto_free(StoryCaption.make("Лица на перилах открывают глаза.", 3.0, true))
	# a press carried over from the last box does not count
	assert_bool(c.tick(0.1, true)).is_false()
	assert_bool(c.tick(0.1, false)).is_false()
	# review3 engagement B8: a tap in the first grace() s does not end it
	assert_float(c.grace()).is_equal(0.8)
	assert_bool(c.tick(0.1, true)).is_false()
	assert_bool(c.tick(0.05, false)).is_false()
	assert_bool(c.over).is_false()
	# tap after the grace: press and release ends it early
	assert_bool(c.tick(0.6, false)).is_false()
	assert_bool(c.tick(0.1, true)).is_false()
	assert_bool(c.tick(0.05, false)).is_true()
	# hold: past its time the caption stays while the key is down
	var h: StoryCaption = auto_free(StoryCaption.make("x", 1.0, true))
	h.tick(0.1, false)
	h.tick(0.3, false)
	h.tick(0.2, true)
	assert_bool(h.tick(2.0, true)).is_false()
	assert_bool(h.tick(0.05, false)).is_true()
	# untouched: it ends by time
	var u: StoryCaption = auto_free(StoryCaption.make("x", 1.0, true))
	assert_bool(u.tick(0.5, false)).is_false()
	assert_bool(u.tick(0.6, false)).is_true()
