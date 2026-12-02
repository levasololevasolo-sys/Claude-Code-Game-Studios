## QA-05 static check: no Cyrillic literal reaches draw_string / a Label's text
## without Loc.t. Scans every res://src/**/*.gd with LocCheck.bare_literals;
## each hit fails as `<file>:<line> "<text>"`. WHITELIST keys are
## "<file>:<text>" with the reason the literal may stay.
extends GdUnitTestSuite

const WHITELIST: Dictionary = {
	# key "res://src/…gd:<literal>": reason
	"res://src/debug/dev_console.gd:команда (help)": "developer console (debug builds only), not player-facing",
}

func _gd_files(dir: String, out: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_gd_files(dir.path_join(d), out)

func test_rule_flags_bare_literals() -> void:
	var src := "\tdraw_string(f, p, \"Привет\", 0, -1, 16)\n" \
		+ "\tlbl.text = \"Пусто\"\n" \
		+ "\tlbl.text = Loc.t(\"Можно\")\n" \
		+ "\tdraw_string(f, p, Loc.t(\"Да\" if a else \"Нет\"), 0)\n" \
		+ "\tvar text := \"заяц\"\n" \
		+ "\t# lbl.text = \"комментарий\"\n" \
		+ "\tlbl.text = \"ok\"  # «Пусто»\n" \
		+ "\tb.tooltip_text = \"Подсказка\"\n" \
		+ "\tlbl.text = Loc.t(\"%s: \") % \"имя\"\n"
	var hits := LocCheck.bare_literals(src)
	var got: Array = hits.map(func(h: Dictionary) -> String: return "%d:%s" % [h.line, h.text])
	assert_array(got).contains_exactly(["1:Привет", "2:Пусто", "8:Подсказка", "9:имя"])

func test_no_bare_cyrillic_on_screen() -> void:
	var files := PackedStringArray()
	_gd_files("res://src", files)
	var fails: PackedStringArray = []
	for p in files:
		var src := FileAccess.get_file_as_string(p)
		if p.ends_with("/core/loc.gd"):
			continue
		for h: Dictionary in LocCheck.bare_literals(src):
			if WHITELIST.has("%s:%s" % [p, h.text]):
				continue
			fails.append("%s:%d \"%s\"" % [p, h.line, h.text])
	if not fails.is_empty():
		print("FAIL hardcoded text:\n  " + "\n  ".join(fails))
	assert_array(Array(fails)).is_empty()
