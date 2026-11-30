## Data check of assets/data/dolya_threads.json (dolya-late-threads.md AC 12).
extends GdUnitTestSuite

func test_table_has_six_valid_threads() -> void:
	var t := DolyaThreads.table()
	var ths := DolyaThreads.threads(t)
	assert_int(ths.size()).is_equal(6)
	var bosses: Array = []
	var locs := Tune.table("locations")
	for id: String in locs:
		if locs[id] is Dictionary:
			bosses.append(String(locs[id].get("boss", "")))
	var bank: Dictionary = MetaState.defaults().res
	var death_ids: Array = []
	for l: Variant in Tune.table("dialogue").get("thread_lines", []):
		if l is Dictionary:
			death_ids.append(String((l as Dictionary).get("id", "")))
	var seen := {}
	for th: Dictionary in ths:
		var id := String(th.id)
		assert_bool(id.begins_with("pt_")).override_failure_message(id).is_true()
		assert_bool(seen.has(id)).override_failure_message("dup " + id).is_false()
		seen[id] = true
		assert_bool(death_ids.has(id)).is_false()
		var p: Dictionary = (t.places as Dictionary).get(String(th.place), {})
		assert_bool(p.is_empty()).override_failure_message("place of " + id).is_false()
		assert_bool(bosses.has(String(p.boss))).override_failure_message("boss of " + id).is_true()
		assert_bool(bank.has(String(p.res))).override_failure_message("res of " + id).is_true()
		var sets: Array = [th.lines]
		for v: Dictionary in th.get("variants", []):
			sets.append(v.lines)
		for lines: Array in sets:
			var heroes := 0
			for i in lines.size():
				var l: Dictionary = lines[i]
				assert_int(String(l.ru).length()).override_failure_message(String(l.text)).is_less_equal(120)
				if String(l.who) == "hero":
					heroes += 1
					assert_int(i).override_failure_message("hero last in " + id).is_equal(lines.size() - 1)
				else:
					assert_str(String(l.who)).is_equal("dolya")
			assert_int(heroes).is_less_equal(1)

func test_menu_rows_cover_both_places_once_seen() -> void:
	var m := MetaState.new()
	m.bosses = { "gorynych": 3, "koschei": 1 }
	m.story.places = { "bridge": true, "kingdom": true }
	assert_int(DolyaThreads.rows(m, DolyaThreads.table()).size()).is_equal(6)
