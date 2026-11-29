## Narrative N-4 (needle end-to-end, dead branches): option Б koschei_fled —
## Кощей outliving the phase-2 chain koschei_fled_cycles times on a Навий виток
## sends Events.story_beat("koschei_fled") once, StoryRules keeps it once per
## run, and Пряха's dolya_koschei_fled answers it at the base; no line waits on
## the removed win_no_needle; the codex «Места» page reaches 5/5 once tier 5's
## place is noted (RunDirector.enter_room: StoryRules.place_of_tier).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _navi_was: int = 0
var _beats: Array[String] = []

func before_test() -> void:
	_navi_was = Navi.level
	_beats.clear()
	Events.story_beat.connect(_on_beat)

func after_test() -> void:
	Navi.level = _navi_was
	if Events.story_beat.is_connected(_on_beat):
		Events.story_beat.disconnect(_on_beat)

func _on_beat(event: String) -> void:
	_beats.append(event)

func _koschei(level: int) -> KoscheiBoss:
	Navi.level = level
	var e := LairBoss.make("koschei") as KoscheiBoss
	e.beaten_before = 0
	e.clears = 0
	e.stats = Tune.row("bosses", "koschei").duplicate(true)
	e.tier = 5
	e.room_w = 2200.0
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = 7
	e.position = Vector2(1300, Tune.f("ground_y"))
	e.phase = 2
	return auto_free(e)

## One phase-2 chain cycle the hero does not finish him in: the chest comes,
## the chain runs to the needle, the mortal window and the reset run out.
func _lapse(e: KoscheiBoss, hero: Vector2) -> void:
	e._tick_quest(DT, hero)
	assert_str(String(e.quest.stage)).is_equal("chest")
	for s: String in ["hare", "duck", "egg", "needle"]:
		e._quest_to(s)
	var n := 0
	while not e.quest.is_empty() and n < 60 * 30:
		e._tick_quest(DT, hero)
		n += 1
	assert_bool(e.quest.is_empty()).override_failure_message("the chain never started over").is_true()

func test_fled_due_needs_the_cycles_and_a_navi_turn() -> void:
	assert_bool(KoscheiBoss.fled_due(3, 3, 1, 1)).is_true()
	assert_bool(KoscheiBoss.fled_due(2, 3, 5, 1)).is_false()
	assert_bool(KoscheiBoss.fled_due(3, 3, 0, 1)).is_false()
	assert_bool(KoscheiBoss.fled_due(9, 0, 5, 1)).is_false()

func test_three_outlived_chains_on_a_navi_turn_send_koschei_fled_once() -> void:
	# Arrange
	var e := _koschei(4)
	var hero := Vector2(400, Tune.f("ground_y"))
	var need := int(Tune.f("koschei_fled_cycles"))
	assert_int(need).is_equal(3)
	# Act + Assert: nothing before the third lapse, one beat on it, none after
	for i in need - 1:
		_lapse(e, hero)
	assert_array(_beats).is_empty()
	_lapse(e, hero)
	assert_int(e.chain_lapses).is_equal(need)
	assert_array(_beats).is_equal(["koschei_fled"])
	_lapse(e, hero)
	assert_array(_beats).is_equal(["koschei_fled"])
	assert_array(e.attack_log).contains(["chain_lapse"])

func test_outlived_chains_before_any_navi_turn_send_nothing() -> void:
	var e := _koschei(0)
	var hero := Vector2(400, Tune.f("ground_y"))
	for i in 4:
		_lapse(e, hero)
	assert_int(e.chain_lapses).is_equal(4)
	assert_array(_beats).is_empty()

func test_note_koschei_fled_keeps_one_event_per_run() -> void:
	var m := MetaState.new()
	var ev: Array = []
	StoryRules.note_koschei_fled(m, ev)
	StoryRules.note_koschei_fled(m, ev)
	assert_int(ev.size()).is_equal(1)
	assert_str(String(ev[0].event)).is_equal("koschei_fled")
	assert_int(int(m.story.koschei_fled)).is_equal(1)

func test_koschei_fled_reaches_the_base_and_dolya_answers_it() -> void:
	# Arrange: a run with the beat ends (any outcome)
	var m := MetaState.new()
	m.runs = 9
	var ev: Array = []
	StoryRules.note_koschei_fled(m, ev)
	m.story.fresh = []
	var fresh := StoryRules.record_run(m, "dead", { "bosses": 4, "story_ev": ev, "tier": 5 })
	assert_array(fresh.map(func(x: Dictionary) -> String: return String(x.event))).contains(["koschei_fled"])
	# Act: the base visit's events against Пряха's line
	var line: Dictionary = {}
	for l: Dictionary in Tune.table("dialogue").get("lines", []):
		if String(l.id) == "dolya_koschei_fled":
			line = l
	# Assert
	assert_str(String(line.get("npc", ""))).is_equal("dolya")
	assert_str(String(line.get("ru", ""))).is_equal("Цепь прошла трижды, а игла ушла. Он помнит, где прятал. И ты запомни.")
	assert_int(DialogueRules.match_event(line, DialogueRules.events_of(m), m)).is_greater_equal(0)
	assert_str(String(line.text)).is_equal("DLG_DOLYA_KOSCHEI_FLED")

func test_a_win_records_no_win_no_needle_and_no_line_waits_on_it() -> void:
	var m := MetaState.new()
	m.wins = 1
	m.story.fresh = [{ "event": "win", "n": 1 }]
	var fresh := StoryRules.record_run(m, "win", { "bosses": 5, "needle": true, "tier": 5 })
	assert_array(fresh.map(func(x: Dictionary) -> String: return String(x.event))).not_contains(["win_no_needle"])
	for l: Dictionary in Tune.table("dialogue").get("lines", []):
		assert_str(String((l.get("when", {}) as Dictionary).get("event", ""))).override_failure_message(String(l.id)).is_not_equal("win_no_needle")
		assert_str(String(l.id)).is_not_equal("dolya_win5_no_needle")

func test_codex_places_reach_five_of_five_on_entering_tier_five() -> void:
	# Arrange: tiers 1-4 were entered
	var m := MetaState.new()
	var dlg := Tune.table("dialogue")
	for t in range(1, 5):
		StoryRules.note_place(m, StoryRules.place_of_tier(t, dlg))
	assert_int(CodexScreen.counts(CodexScreen.page("places", m)).x).is_equal(4)
	# Act: entering tier 5 notes its place (RunDirector.enter_room / _enter_level)
	assert_str(StoryRules.place_of_tier(5, dlg)).is_equal("kingdom")
	StoryRules.note_place(m, StoryRules.place_of_tier(5, dlg))
	# Assert
	var c := CodexScreen.counts(CodexScreen.page("places", m))
	assert_int(c.y).is_equal(5)
	assert_int(c.x).is_equal(5)

func test_koschei_lines_see_the_needle_of_the_fight() -> void:
	var e := _koschei(0)
	assert_bool(e.story_needle()).is_false()
	e._tick_quest(DT, Vector2(400, Tune.f("ground_y")))
	for s: String in ["hare", "duck", "egg", "needle"]:
		e._quest_to(s)
	assert_bool(e.story_needle()).is_true()
	var carried := _koschei(0)
	carried.egg_carried = true
	assert_bool(carried.story_needle()).is_true()

func test_no_needle_false_line_waits_on_a_moment_that_always_has_the_needle() -> void:
	# a Кощей defeat, a won run's tale and the first-win scene always come with
	# the needle broken: no line or step may wait for needle false there
	for l: Dictionary in Tune.table("dialogue").get("boss_lines", []):
		var w: Dictionary = l.get("when", {})
		if String(l.get("boss", "")) == "koschei" and String(l.get("moment", "")) == "defeat":
			assert_bool(w.has("needle") and not bool(w.needle)).override_failure_message(String(l.id)).is_false()
	for l: Dictionary in Tune.table("bayun").get("end", []):
		var w2: Dictionary = l.get("when", {})
		assert_bool(String(w2.get("outcome", "")) == "win" and w2.has("needle") and not bool(w2.needle)).override_failure_message(String(l.id)).is_false()
	for step: Dictionary in (Tune.table("scenes").get("koschei_first", {}) as Dictionary).get("steps", []):
		var c: Dictionary = step.get("if", {})
		assert_bool(c.has("needle") and not bool(c.needle)).is_false()
