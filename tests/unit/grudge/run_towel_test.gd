## RunTowel (redesign-plan И-7): one motif per room, god rune, boss, the grudge
## outcome and the end of the run; the grid fits the cloth.
extends GdUnitTestSuite

func _ids(ms: Array[Dictionary]) -> Array:
	return ms.map(func(m: Dictionary) -> String: return String(m.m))

func test_motifs_order_and_counts() -> void:
	var ms := RunTowel.motifs({ "rooms_cleared": 2, "bosses": 1 }, ["perun"], "dead", {})
	assert_array(_ids(ms)).is_equal(["room", "room", "god", "boss", "death"])
	assert_str(String(ms[2].god)).is_equal("perun")

func test_motifs_grudge_answered_and_new_knot() -> void:
	var ms := RunTowel.motifs({}, [], "dead", { "event": "answered", "fresh": true })
	assert_array(_ids(ms)).is_equal(["grudge_off", "knot", "death"])

func test_motifs_burned_and_home() -> void:
	assert_array(_ids(RunTowel.motifs({}, [], "home", { "event": "burned" }))).is_equal(["burned", "home"])

func test_motifs_win() -> void:
	assert_array(_ids(RunTowel.motifs({}, [], "win", {}))).is_equal(["win"])

func test_layout_few_motifs_big_cells() -> void:
	var cfg := { "cell_max": 120, "cell_min": 34, "cols_max": 3 }
	var l := RunTowel.layout(3, Vector2(272, 772), cfg)
	assert_float(float(l.cell)).is_equal(120.0)

func test_layout_many_motifs_fit_the_cloth() -> void:
	var cfg := { "cell_max": 120, "cell_min": 34, "cols_max": 3 }
	var sz := Vector2(272, 772)
	var l := RunTowel.layout(40, sz, cfg)
	assert_float(float(l.cell) * int(l.rows)).is_less_equal(sz.y + 0.01)
	assert_float(float(l.cell) * int(l.cols)).is_less_equal(sz.x + 0.01)

func test_run_towel_json_names_every_motif() -> void:
	var names: Dictionary = Tune.table("run_towel").get("names", {})
	for id in ["room", "god", "boss", "grudge_off", "burned", "knot", "death", "home", "win"]:
		assert_bool(names.has(id)).override_failure_message("run_towel.json names lacks " + id).is_true()
