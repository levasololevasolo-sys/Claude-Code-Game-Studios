## ТЗ N-2 (narrative-director, «Снять потолок нитей»): a thread per pair
## «place × killer» past the 3-per-place cap, counted in story.threads_k.
extends GdUnitTestSuite

func _open_ids(m: MetaState) -> Array:
	var out: Array = []
	for l: Dictionary in Tune.table("dialogue").thread_lines:
		if StoryRules.thread_open(m.story, l):
			out.append(String(l.id))
	return out

func test_three_kikimora_deaths_then_a_trap_in_the_swamp() -> void:
	# Arrange
	var m := MetaState.new()
	var data := Tune.table("dialogue")
	# Act
	for i in 3:
		DialogueRules.record_run(m, "dead", { "tier": 1, "killer_id": "kikimora" }, {}, data)
	var after3 := _open_ids(m)
	DialogueRules.record_run(m, "dead", { "tier": 1, "killer_id": "trap" }, {}, data)
	var after4 := _open_ids(m)
	# Assert
	for id: String in ["swamp_1", "swamp_2", "swamp_3", "swamp_kikimora_1"]:
		assert_bool(id in after3).override_failure_message("%s closed" % id).is_true()
	assert_bool("swamp_trap_1" in after3).is_false()
	assert_bool("swamp_trap_1" in after4).is_true()
	assert_int(int(m.story.threads_k["swamp:kikimora"])).is_equal(3)

func test_note_killer_thread_returns_the_ids_opened() -> void:
	var m := MetaState.new()
	var lines := [{ "id": "a", "location": "swamp", "killer": "x", "n": 1 }, { "id": "b", "location": "swamp", "killer": "x", "n": 2 }]
	assert_array(StoryRules.note_killer_thread(m, "swamp", "x", lines)).is_equal(["a"])
	assert_array(StoryRules.note_killer_thread(m, "swamp", "x", lines)).is_equal(["b"])
	assert_array(StoryRules.note_killer_thread(m, "swamp", "x", lines)).is_empty()
	assert_array(StoryRules.note_killer_thread(m, "", "x", lines)).is_empty()

func test_at_least_thirty_new_threads_three_lines_each() -> void:
	var killer := 0
	for l: Dictionary in Tune.table("dialogue").thread_lines:
		assert_int((l.ru as Array).size()).is_equal(3)
		if l.has("killer"):
			killer += 1
	assert_int(killer).is_greater_equal(30)

func test_every_boss_has_two_threads_and_kingdom_roster_one() -> void:
	var lines: Array = Tune.table("dialogue").thread_lines
	var count := func(k: String) -> int:
		return lines.filter(func(l: Dictionary) -> bool: return String(l.get("killer", "")) == k).size()
	for b: String in ["kikimora", "likho", "morena", "gorynych", "koschei"]:
		assert_int(count.call(b)).is_equal(2)
	for k: String in ["trap", "crawler", "wolf", "ringer", "karachun", "bone_warrior", "kostnik", "bone_archer", "vran", "kladovik"]:
		assert_int(count.call(k)).override_failure_message(k).is_greater_equal(1)

func test_old_save_gets_threads_k() -> void:
	var d := MetaState.new().to_dict()
	(d.story as Dictionary).erase("threads_k")
	assert_bool(MetaState.from_dict(d).story.threads_k is Dictionary).is_true()

func test_codex_threads_page_lists_killer_threads() -> void:
	var m := MetaState.new()
	var data := Tune.table("dialogue")
	DialogueRules.record_run(m, "dead", { "tier": 1, "killer_id": "kikimora" }, {}, data)
	var page := CodexScreen.page("threads", m)
	assert_int(page.size()).is_greater_equal(45)
	assert_int(CodexScreen.counts(page).x).is_equal(2)  # swamp_1 + swamp_kikimora_1
