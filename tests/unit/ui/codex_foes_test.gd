## r4 ТЗ-WB-02: every kind in the Летопись «Нечисть» has an omen, a family and a
## folk belief; the omen opens at the first kill, the belief at habit_kills.
extends GdUnitTestSuite

const FIELDS := ["omen_ru", "omen_en", "folk_ru", "folk_en"]

func _json(f: String) -> Dictionary:
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/" + f))
	return p if p is Dictionary else {}

func _visible_kinds(enemies: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in enemies:
		if id.begins_with("_") or not enemies[id] is Dictionary or id in ["statue", "kostnik"]:
			continue
		out.append(id)
	return out

func test_every_visible_kind_has_four_lines() -> void:
	var foes := _json("codex_foes.json")
	var kinds := _visible_kinds(_json("enemies.json"))
	assert_int(kinds.size()).is_greater(30)
	for id: String in kinds:
		assert_bool(foes.has(id)).override_failure_message("codex_foes.json has no %s" % id).is_true()
		for f: String in FIELDS:
			assert_str(String((foes.get(id, {}) as Dictionary).get(f, ""))).override_failure_message("%s.%s is empty" % [id, f]).is_not_empty()

func test_no_line_is_longer_than_max_len() -> void:
	var foes := _json("codex_foes.json")
	var cap := int(foes.get("_max_len", 110))
	assert_int(cap).is_equal(110)
	for id: String in foes:
		if id.begins_with("_"):
			continue
		for f: String in FIELDS:
			var s := String((foes[id] as Dictionary).get(f, ""))
			assert_int(s.length()).override_failure_message("%s.%s is %d long" % [id, f, s.length()]).is_less_equal(cap)

func test_every_kind_has_a_family() -> void:
	var enemies := _json("enemies.json")
	for id: String in _visible_kinds(enemies):
		assert_str(LoreRule.family_of(id, enemies)).override_failure_message("%s has no family" % id).is_not_empty()

func test_step_one_shows_omen_and_family_only() -> void:
	var enemies := _json("enemies.json")
	var foes := _json("codex_foes.json")
	var cfg := { "habit_kills": 10, "remedies": { "aspen": { "name": "осиновый кол" } } }
	var t := CodexScreen.foe_text("crawler", 1, 2, foes, enemies, cfg, {})
	assert_str(t).contains(String(foes.crawler.omen_ru))
	assert_str(t).contains("Семья: Заложные утопленники")
	assert_str(t).not_contains(String(foes.crawler.folk_ru))
	assert_str(t).not_contains("средство")
	assert_str(t).contains("Повержено: 1")
	assert_str(t).contains("Сколько раз убивал тебя: 2")

func test_step_two_adds_the_folk_belief() -> void:
	var enemies := _json("enemies.json")
	var foes := _json("codex_foes.json")
	var cfg := { "habit_kills": 10, "remedies": { "aspen": { "name": "осиновый кол" } } }
	var t := CodexScreen.foe_text("crawler", 10, 0, foes, enemies, cfg, { "drowned": 2 })
	assert_str(t).contains(String(foes.crawler.folk_ru))
	assert_str(t).contains("средство: осиновый кол")

func test_reskin_uses_its_own_text() -> void:
	var enemies := _json("enemies.json")
	var foes := _json("codex_foes.json")
	var t := CodexScreen.foe_text("bagnik", 1, 0, foes, enemies, { "habit_kills": 10 }, {})
	assert_str(t).contains(String(foes.bagnik.omen_ru))
	assert_str(t).not_contains(String(foes.crawler.omen_ru))

func test_unknown_kind_reads_family_not_known() -> void:
	var t := CodexScreen.foe_text("nobody", 1, 0, {}, {}, { "habit_kills": 10 }, {})
	assert_str(t).contains("Семья: не разгадана")
