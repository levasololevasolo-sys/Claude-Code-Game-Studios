## ТЗ N-6 (narrative-director, «Грамоты» и «Нити»): the page is «Находки»;
## 15 finds answer a thread and show Пряха's line when both are open; no find
## repeats a sentence of a thread.
extends GdUnitTestSuite

func _sentences(t: String) -> Array[String]:
	var out: Array[String] = []
	for s in t.replace("!", ".").replace("?", ".").split("."):
		var c := s.strip_edges().to_lower()
		if c.length() > 8:
			out.append(c)
	return out

func test_tab_is_named_finds() -> void:
	assert_str(String(CodexScreen.TAB_NAME.letters)).is_equal("Находки")

func test_fifteen_finds_answer_existing_threads_three_per_place() -> void:
	var dlg := Tune.table("dialogue")
	var ids := {}
	for l: Dictionary in dlg.thread_lines:
		ids[String(l.id)] = String(l.location)
	var per := {}
	var used := {}
	for f: Dictionary in dlg.lore_lines:
		if not f.has("answers"):
			continue
		var tid := String(f.answers)
		assert_bool(ids.has(tid)).override_failure_message(tid).is_true()
		assert_str(String(ids.get(tid, ""))).is_equal(String(f.location))
		assert_bool(used.has(tid)).is_false()
		used[tid] = true
		assert_str(String((f.answer as Dictionary).ru)).is_not_empty()
		per[f.location] = int(per.get(f.location, 0)) + 1
	assert_int(used.size()).is_equal(15)
	for loc: String in per:
		assert_int(int(per[loc])).is_equal(3)

func test_no_find_repeats_a_thread_sentence() -> void:
	var dlg := Tune.table("dialogue")
	var th := {}
	for l: Dictionary in dlg.thread_lines:
		for line: Variant in l.ru:
			for s in _sentences(String(line)):
				th[s] = String(l.id)
	for f: Dictionary in dlg.lore_lines:
		var texts: Array[String] = [String(f.ru)]
		if f.has("answer"):
			texts.append(String(f.answer.ru))
		for t in texts:
			for s in _sentences(t):
				assert_bool(th.has(s)).override_failure_message("%s repeats %s: %s" % [f.id, th.get(s, ""), s]).is_false()

func test_answer_shows_only_with_find_and_thread() -> void:
	var dlg := Tune.table("dialogue")
	var m := MetaState.new()
	var cradle: Dictionary = (dlg.lore_lines as Array).filter(func(l: Dictionary) -> bool: return l.id == "lore_swamp_cradle")[0]
	assert_str(StoryRules.lore_answer(m.story, cradle, dlg.thread_lines)).is_equal("")
	StoryRules.note_lore(m, "lore_swamp_cradle")
	assert_str(StoryRules.lore_answer(m.story, cradle, dlg.thread_lines)).is_equal("")
	m.story.threads["swamp"] = 2
	assert_str(StoryRules.lore_answer(m.story, cradle, dlg.thread_lines)).contains("Кикимора")
	var page := CodexScreen.page("letters", m)
	var e: Array = page.filter(func(x: Dictionary) -> bool: return x.known)
	assert_int(e.size()).is_equal(1)
	assert_str(String(e[0].text)).contains("Пряха: «")
	assert_str(String(e[0].title)).starts_with("Находка")
