## SD-03 / UX-4: the god card previews the god's slot runes, what they replace,
## its duos and its legend (GodChoiceScreen.preview, display only).
extends GdUnitTestSuite

func _table() -> Dictionary:
	return {
		"kupala_s": { "god": "kupala", "slot": "strike", "name": "Удар Купалы" },
		"kupala_d": { "god": "kupala", "slot": "dash", "name": "Рывок Купалы" },
		"kupala_f": { "god": "kupala", "slot": "flare", "name": "Вспышка Купалы" },
		"kupala_p": { "god": "kupala", "slot": "passive", "name": "Роса" },
		"perun_s": { "god": "perun", "slot": "strike", "name": "Удар Перуна" },
		"perun_d": { "god": "perun", "slot": "dash", "name": "Рывок Перуна" },
		"stribog_s": { "god": "stribog", "slot": "strike", "name": "Удар Стрибога" },
		"duo_kp": { "slot": "duo", "gods": ["kupala", "perun"], "name": "Гроза" },
		"duo_ks": { "slot": "duo", "gods": ["kupala", "stribog"], "name": "Суховей" },
		"leg_k": { "god": "kupala", "slot": "legend", "needs": 2, "name": "Купальская ночь" },
		"_forge": {}, "_rarity": {} }

func _gods() -> Dictionary:
	return { "kupala": { "name": "Купала" }, "perun": { "name": "Перун" } }

func test_preview_lists_four_slot_runes() -> void:
	var b := RunBuild.make(_table())
	var pv := GodChoiceScreen.preview(b, "kupala", _gods())
	var labels: Array = (pv.slots as Array).map(func(s: Dictionary) -> String: return String(s.label))
	assert_array(labels).contains_exactly(["Удар", "Рывок", "Вспышка", "Свойство"])
	assert_str(String(pv.slots[0].name)).is_equal("Удар Купалы")
	assert_str(String(pv.consequence)).is_equal("новый бог: новый слот статуса")

func test_preview_shows_replace_with_level() -> void:
	var b := RunBuild.make(_table())
	b.take("perun_s")
	b.levels["perun_s"] = 2
	var pv := GodChoiceScreen.preview(b, "kupala", _gods())
	assert_str(String(pv.slots[0].replace)).is_equal("Удар Перуна")
	assert_int(int(pv.slots[0].replace_level)).is_equal(2)
	assert_str(String(pv.slots[1].replace)).is_equal("")

func test_preview_marks_held_runes_and_consequence() -> void:
	var b := RunBuild.make(_table())
	b.take("kupala_d")
	b.take("kupala_p")
	var pv := GodChoiceScreen.preview(b, "kupala", _gods())
	assert_bool(bool(pv.slots[1].have)).is_true()
	assert_bool(bool(pv.slots[0].have)).is_false()
	assert_str(String(pv.consequence)).is_equal("усилит твои руны Купала (2)")

func test_preview_duo_icons_match_duos_for() -> void:
	var b := RunBuild.make(_table())
	b.take("kupala_s")
	b.take("perun_d")
	var pv := GodChoiceScreen.preview(b, "kupala", _gods())
	var want: Array = []
	for d in b.duos_for("kupala"):
		for g: Variant in b.row(d).gods:
			if String(g) != "kupala":
				want.append(String(g))
	assert_array(pv.duos as Array).contains_exactly(want)
	assert_array(pv.duos as Array).contains_exactly(["perun"])

func test_preview_legend_only_when_offerable() -> void:
	var b := RunBuild.make(_table())
	b.take("kupala_s")
	assert_str(String(GodChoiceScreen.preview(b, "kupala", _gods()).legend)).is_equal("")
	b.take("kupala_p")
	assert_str(String(GodChoiceScreen.preview(b, "kupala", _gods()).legend)).is_equal("Купальская ночь")
