## Paid Нити Доли (design/gdd/dolya-late-threads.md §8, AC 1-11, 13-14): prices,
## gates, purchase, scene lines, menu rows, codex entries, save field, station kind.
extends GdUnitTestSuite

const T := {
	"station": "dolya",
	"menu_needs": { "boss": "gorynych", "kills": 1 },
	"cost_scale": 1.0,
	"places": {
		"bridge": { "boss": "gorynych", "name": "Калинов мост", "res": "cinder", "show_after_place": "bridge",
			"lock": "Змей Горыныч повержен %d из %d раз" },
		"kingdom": { "boss": "koschei", "name": "Кощеево царство", "res": "gold", "show_after_place": "kingdom",
			"lock": "Кощей Бессмертный повержен %d из %d раз" },
	},
	"threads": [
		{ "id": "pt_bridge_smorodina", "place": "bridge", "kills": 1, "title": "Смородина",
			"price": { "embers": 200, "res": { "cinder": 40 } },
			"lines": [{ "who": "dolya", "text": "PT_A", "ru": "а" }] },
		{ "id": "pt_bridge_post", "place": "bridge", "kills": 2, "title": "Пост",
			"price": { "embers": 300, "res": { "cinder": 60 } },
			"lines": [{ "who": "dolya", "text": "PT_B", "ru": "б" }] },
		{ "id": "pt_bridge_palm", "place": "bridge", "kills": 3, "title": "Ладонь",
			"price": { "embers": 400, "res": { "cinder": 80 } },
			"lines": [{ "who": "dolya", "text": "PT_C", "ru": "в" },
				{ "who": "hero", "text": "PT_BRIDGE_PALM_H", "ru": "Ладонь покажи. ...Ладно. Не надо." }] },
		{ "id": "pt_kingdom_apiary", "place": "kingdom", "kills": 3, "title": "Пасека",
			"price": { "embers": 400, "res": { "gold": 85 } },
			"lines": [{ "who": "dolya", "text": "PT_KINGDOM_APIARY_1", "ru": "1" }, { "who": "dolya", "text": "PT_KINGDOM_APIARY_2", "ru": "2" },
				{ "who": "dolya", "text": "PT_KINGDOM_APIARY_3", "ru": "3" }, { "who": "hero", "text": "PT_KINGDOM_APIARY_H", "ru": "h" }],
			"variants": [{ "flags_all": ["finale_seen"], "lines": [
				{ "who": "dolya", "text": "PT_KINGDOM_APIARY_1", "ru": "1" }, { "who": "dolya", "text": "PT_KINGDOM_APIARY_2B", "ru": "2b" },
				{ "who": "dolya", "text": "PT_KINGDOM_APIARY_3", "ru": "3" }, { "who": "hero", "text": "PT_KINGDOM_APIARY_HB", "ru": "hb" }] }] },
	],
}

func _meta(gorynych: int = 0, embers: int = 0, cinder: int = 0) -> MetaState:
	var m := MetaState.new()
	m.res = MetaState.defaults().res.duplicate()
	m.bosses = { "gorynych": gorynych }
	m.embers = embers
	m.res.cinder = cinder
	m.runs = 7
	m.story.places = { "bridge": true }
	return m

func _th(id: String) -> Dictionary:
	return DolyaThreads.find(id, T)

func test_new_save_has_no_paid_threads_and_no_menu() -> void:
	var m := MetaState.new()
	assert_dict(m.story.paid_threads).is_empty()
	assert_bool(DolyaThreads.menu_open(m, T)).is_false()

func test_first_gorynych_opens_menu_and_first_bridge_thread_only() -> void:
	var m := _meta(1)
	assert_bool(DolyaThreads.menu_open(m, T)).is_true()
	assert_str(DolyaThreads.state(m, _th("pt_bridge_smorodina"), T)).is_equal("open")
	assert_str(DolyaThreads.state(m, _th("pt_bridge_post"), T)).is_equal("locked")
	assert_str(DolyaThreads.state(m, _th("pt_bridge_palm"), T)).is_equal("locked")

func test_buy_pays_marks_and_leaves_death_threads_alone() -> void:
	var m := _meta(2, 500, 100)
	m.story.threads = { "bridge": 1 }
	m.story["threads_k"] = { "bridge": 2 }
	var before_threads: Dictionary = m.story.threads.duplicate(true)
	var before_k: Dictionary = m.story.threads_k.duplicate(true)
	assert_bool(DolyaThreads.buy(m, "pt_bridge_post", T)).is_true()
	assert_int(m.embers).is_equal(200)
	assert_int(int(m.res.cinder)).is_equal(40)
	assert_int(int(m.story.paid_threads.pt_bridge_post)).is_equal(m.runs)
	assert_bool(bool(m.story.flags.pt_bridge_post)).is_true()
	assert_dict(m.story.threads).is_equal(before_threads)
	assert_dict(m.story.threads_k).is_equal(before_k)

func test_short_bank_buys_nothing() -> void:
	var m := _meta(1, 199, 40)
	assert_bool(DolyaThreads.buy(m, "pt_bridge_smorodina", T)).is_false()
	assert_int(m.embers).is_equal(199)
	assert_int(int(m.res.cinder)).is_equal(40)
	var m2 := _meta(1, 200, 39)
	assert_bool(DolyaThreads.buy(m2, "pt_bridge_smorodina", T)).is_false()
	assert_int(m2.embers).is_equal(200)
	assert_int(int(m2.res.cinder)).is_equal(39)
	assert_dict(m2.story.paid_threads).is_empty()

func test_second_buy_of_a_bought_thread_is_refused() -> void:
	var m := _meta(1, 1000, 200)
	assert_bool(DolyaThreads.buy(m, "pt_bridge_smorodina", T)).is_true()
	assert_bool(DolyaThreads.buy(m, "pt_bridge_smorodina", T)).is_false()
	assert_int(m.embers).is_equal(800)
	assert_int(int(m.res.cinder)).is_equal(160)

func test_locked_thread_cannot_be_bought() -> void:
	var m := _meta(0, 1000, 200)
	assert_bool(DolyaThreads.buy(m, "pt_bridge_smorodina", T)).is_false()
	assert_int(m.embers).is_equal(1000)

func test_cost_scale_scales_both_currencies() -> void:
	var t := T.duplicate(true)
	t.cost_scale = 1.25
	assert_dict(DolyaThreads.price(DolyaThreads.find("pt_bridge_palm", t), t)).is_equal({ "embers": 500, "res": { "cinder": 100 } })

func test_apiary_lines_change_after_the_finale() -> void:
	var m := _meta()
	var lines := DolyaThreads.lines_of(m, _th("pt_kingdom_apiary"))
	assert_int(lines.size()).is_equal(4)
	assert_str(String(lines[3].text)).is_equal("PT_KINGDOM_APIARY_H")
	m.story.flags["finale_seen"] = true
	lines = DolyaThreads.lines_of(m, _th("pt_kingdom_apiary"))
	assert_int(lines.size()).is_equal(4)
	assert_str(String(lines[1].text)).is_equal("PT_KINGDOM_APIARY_2B")
	assert_str(String(lines[3].text)).is_equal("PT_KINGDOM_APIARY_HB")

func test_paid_threads_survive_the_save_and_bad_values_reset() -> void:
	assert_dict(MetaState.from_dict({ "story": { "said": {} } }).story.paid_threads).is_empty()
	assert_dict(MetaState.from_dict({ "story": { "paid_threads": 5 } }).story.paid_threads).is_empty()
	var m := MetaState.from_dict({ "story": { "paid_threads": { "pt_kingdom_gold": 20 } } })
	var back := MetaState.from_dict(m.to_dict())
	assert_int(int(back.story.paid_threads.pt_kingdom_gold)).is_equal(20)

func test_rows_show_open_and_locked_bridge_threads_only() -> void:
	var m := _meta(1, 1000, 100)
	var rows := DolyaThreads.rows(m, T)
	assert_int(rows.size()).is_equal(3)
	assert_bool(bool(rows[0].enabled)).is_true()
	assert_str(String(rows[0].text)).is_equal("Нить «Смородина»")
	assert_str(String(rows[1].text)).is_equal("???")
	assert_str(String(rows[1].sub)).is_equal("Калинов мост · Змей Горыныч повержен 1 из 2 раз")
	assert_array(rows[1].price).is_empty()

func test_short_open_row_is_disabled_with_a_note() -> void:
	var m := _meta(1, 100, 0)
	var row: Dictionary = DolyaThreads.rows(m, T)[0]
	assert_bool(bool(row.enabled)).is_false()
	assert_str(String(row.note)).starts_with("Не хватает: ")
	assert_bool((row.price as Array).is_empty()).is_false()

func test_codex_entry_of_a_bought_thread_has_the_hero_line() -> void:
	var m := _meta(3, 1000, 200)
	assert_bool(DolyaThreads.buy(m, "pt_bridge_palm", T)).is_true()
	var e: Array = DolyaThreads.codex_entries(m, T).filter(func(x: Dictionary) -> bool: return x.title == "Пряжа: Ладонь")
	assert_int(e.size()).is_equal(1)
	assert_bool(bool(e[0].known)).is_true()
	assert_str(String(e[0].text)).contains("— Ладонь покажи. ...Ладно. Не надо.")
	assert_str(String(e[0].text)).ends_with("Калинов мост · за дар Пряхе")

func test_station_kind_turns_to_threads_after_gorynych() -> void:
	# Before any run: talk, then «Нити» alone after Горыныч (no Кудель yet).
	var row := { "id": "dolya", "kind": "talk", "menu": "threads" }
	var first := _meta(0)
	first.runs = 0
	assert_str(Base.station_kind(row, first)).is_equal("talk")
	var gor := _meta(1)
	gor.runs = 0
	assert_str(Base.station_kind(row, gor)).is_equal("threads")
	assert_str(Base.station_kind({ "id": "potap", "kind": "armor" }, _meta(5))).is_equal("armor")

func test_station_kind_is_the_dolya_menu_after_a_run() -> void:
	# Кудель Пряхи (ТЗ-LO-01): from the second visit the Пряха has her menu
	# (Кудель, plus Нити after Горыныч); its «⟡» still follows the threads.
	var row := { "id": "dolya", "kind": "talk", "menu": "threads" }
	assert_str(Base.station_kind(row, _meta(0))).is_equal("dolya")
	assert_str(Base.station_kind(row, _meta(1))).is_equal("dolya")
	assert_bool(StationMarks.affordable("dolya", _meta(1, 1000, 100), Tune.table("base"), Tune.table("armor"))).is_true()

func test_station_mark_lights_only_for_an_affordable_open_thread() -> void:
	var base := Tune.table("base")
	var armor := Tune.table("armor")
	var m := _meta(1, 1000, 100)
	assert_bool(StationMarks.affordable("threads", m, base, armor)).is_true()
	m.story.paid_threads = { "pt_bridge_smorodina": 1 }
	assert_bool(StationMarks.affordable("threads", m, base, armor)).is_false()
	var poor := _meta(1, 10, 0)
	assert_bool(StationMarks.affordable("threads", poor, base, armor)).is_false()

func test_bank_line_shows_gold_only_with_a_kingdom_thread() -> void:
	var m := _meta(1, 300, 5)
	assert_str(Base.threads_bank(m, T)).is_equal("Угли 300   калёный камень 5")
	m.story.places["kingdom"] = true
	assert_str(Base.threads_bank(m, T)).is_equal("Угли 300   калёный камень 5   Кощеево злато 0")
