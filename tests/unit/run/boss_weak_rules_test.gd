## Слабость хозяина (redesign-plan С-14): card marks, the build multiplier and
## its 0.7-1.3 limit, the Привал line, and the shipped boss_weak.json.
extends GdUnitTestSuite

const TBL := { "weak_step": 0.1, "resist_step": 0.1, "clamp": [0.7, 1.3],
	"bosses": { "kiki": { "against": "Кикиморы", "tale": "боится солнца", "weak_tags": ["dazhbog", "wormwood"], "resist": ["kupala"] } } }

func test_marks_for_weak_resisted_and_neutral() -> void:
	assert_str(BossWeakRules.mark(["dazhbog"], "kiki", TBL)).is_equal("против Кикиморы")
	assert_str(BossWeakRules.mark(["kupala"], "kiki", TBL)).is_equal("не против Кикиморы")
	assert_str(BossWeakRules.mark(["perun"], "kiki", TBL)).is_equal("")
	assert_str(BossWeakRules.mark(["dazhbog"], "nobody", TBL)).is_equal("")

func test_rune_tags_take_god_or_duo_gods() -> void:
	assert_array(BossWeakRules.rune_tags({ "god": "perun" })).is_equal(["perun"])
	assert_array(BossWeakRules.rune_tags({ "gods": ["perun", "veles"] })).is_equal(["perun", "veles"])

func test_mult_counts_runes_and_sub_and_clamps() -> void:
	var two_weak := [{ "god": "dazhbog" }, { "god": "perun" }, { "gods": ["dazhbog", "veles"] }]
	assert_float(BossWeakRules.dmg_mult(two_weak, "wormwood", "kiki", TBL)).is_equal_approx(1.3, 0.0001)
	assert_float(BossWeakRules.dmg_mult([{ "god": "dazhbog" }], "", "kiki", TBL)).is_equal_approx(1.1, 0.0001)
	var many_resist: Array = []
	for k in 6:
		many_resist.append({ "god": "kupala" })
	assert_float(BossWeakRules.dmg_mult(many_resist, "", "kiki", TBL)).is_equal_approx(0.7, 0.0001)
	assert_float(BossWeakRules.dmg_mult(two_weak, "", "nobody", TBL)).is_equal(1.0)

func test_haven_line_names_the_tale() -> void:
	assert_str(BossWeakRules.haven_line("kiki", "Кикимору", TBL)).contains("боится солнца")
	assert_str(BossWeakRules.haven_line("nobody", "x", TBL)).is_equal("")

func test_every_location_boss_has_a_weakness_row() -> void:
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/boss_weak.json"))
	var locs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/locations.json"))
	for k: String in locs:
		if k.begins_with("_"):
			continue
		var row: Dictionary = locs[k]
		assert_dict(BossWeakRules.row(String(row.boss), t)).is_not_empty()
		if row.has("alt_boss"):
			assert_dict(BossWeakRules.row(String(row.alt_boss.boss), t)).is_not_empty()
