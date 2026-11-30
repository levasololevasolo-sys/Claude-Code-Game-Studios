## Кощеево царство library and «Свет сковывает» (LD-2, GD-06): the template
## set, the svetets rules, grates Q in the jump model (open lit, shut dark),
## the path to the lair open only with the svetets on it lit, and the light
## pieces' pure rules.
extends GdUnitTestSuite

const PATH: String = "res://assets/data/room_templates_koschei.json"
const SEEDS: Array[int] = [7007, 9001, 42, 555, 1234]

func _raw() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(PATH))

func _tune() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))

func _tpl(id: String) -> Dictionary:
	for tp: Dictionary in _raw().templates:
		if String(tp.id) == id:
			return tp
	return {}

func _level(s: int) -> Dictionary:
	var lib := LevelGen.prepare(_raw())
	return LevelGen.build(LevelGen.level_seed(s, 5), 5, lib, LevelGen.tuning_for(_tune()), {})

func test_library_has_the_ld2_kinds_and_the_oak_trail() -> void:
	var want := { "entry": 2, "corr": 4, "bridge": 1, "shaft": 2, "arena": 3, "hall": 3, "climb": 1, "nook": 1,
		"secret": 2, "gauntlet": 2, "fork": 2, "altar": 1, "junction": 1, "lairgate": 1, "seal": 2, "secret_trail": 3 }
	var got := {}
	for tp: Dictionary in _raw().templates:
		got[tp.kind] = int(got.get(tp.kind, 0)) + 1
	for k: String in want:
		# the LD cave rooms stay; the open rooms of LR-51 (room_kit) come on top
		assert_int(int(got.get(k, 0))).override_failure_message("kind %s" % k).is_greater_equal(int(want[k]))
	for k: String in ["yard", "transition"]:
		assert_int(int(got.get(k, 0))).override_failure_message("kind %s" % k).is_greater_equal(1)

## LR-51: rooms under the open sky (surface strip), three altar variants (LR-55).
func test_library_has_open_rooms_and_three_altars() -> void:
	# Arrange
	var sky := 0
	var altars := 0
	# Act
	for tp: Dictionary in _raw().templates:
		if bool(tp.get("sky", false)):
			sky += 1
		if String(tp.kind) == "altar":
			altars += 1
	# Assert
	assert_int(sky).is_greater_equal(5)
	assert_int(altars).is_greater_equal(3)

func test_every_gauntlet_and_two_arenas_hold_a_svetets() -> void:
	var arenas := 0
	for tp: Dictionary in _raw().templates:
		var g := "".join(PackedStringArray(tp.grid))
		if String(tp.kind) == "gauntlet":
			assert_bool(g.contains("Y")).override_failure_message(String(tp.id)).is_true()
		if String(tp.kind) == "arena" and g.contains("Y"):
			arenas += 1
		assert_bool(g.contains("~") or g.contains("B")).override_failure_message(String(tp.id)).is_false()
	assert_int(arenas).is_greater_equal(2)

func test_grate_is_open_lit_and_shut_dark_in_the_jump_model() -> void:
	var tp := _tpl("ko_corr_02")
	var lit := ReachModel.new(PackedStringArray(tp.grid), 2, 1, true).reach(["L0", "R0"])
	var dark := ReachModel.new(PackedStringArray(tp.grid), 2, 1, false).reach(["L0", "R0"])
	assert_array(lit.L0).contains(["R0"])
	assert_array(dark.L0).not_contains(["R0"])
	assert_array(tp.reach_dark.L0).is_empty()

func test_lair_door_is_behind_a_grate() -> void:
	var tp := _tpl("ko_lairgate_01")
	var lc := Vector2i(-1, -1)
	var g := PackedStringArray(tp.grid)
	for y in g.size():
		var x := g[y].find("L")
		if x >= 0:
			lc = Vector2i(x, y)
	assert_bool(ReachModel.new(g, 2, 2, true).reaches_cell("T0", lc)).is_true()
	assert_bool(ReachModel.new(g, 2, 2, false).reaches_cell("T0", lc)).is_false()
	assert_array(tp.dark_cut).contains(["L"])

func test_path_to_the_lair_is_open_iff_its_svetets_are_lit() -> void:
	var lib := LevelGen.prepare(_raw())
	for s in SEEDS:
		var lv := _level(s)
		assert_bool(bool(lv.fallback)).is_false()
		# every svetets lit: open
		assert_bool(LightGates.lair_open(lv, lib, LightGates.all_lit(lv))).override_failure_message("seed %d lit" % s).is_true()
		# none lit: shut
		assert_bool(LightGates.lair_open(lv, lib, {})).override_failure_message("seed %d dark" % s).is_false()
		# only the gated rooms lit is enough (the rest of the path has no grates)
		var gated := {}
		for ri in LightGates.gated_rooms(lv, lib):
			gated[ri] = true
		assert_bool(LightGates.lair_open(lv, lib, gated)).is_true()
		# all lit but the lair gate's own svetets: shut
		var but := LightGates.all_lit(lv)
		but.erase(int(lv.lairgate))
		assert_bool(LightGates.lair_open(lv, lib, but)).is_false()

func test_grate_opens_only_inside_a_lit_light() -> void:
	var r := Rect2(400, 200, 40, 160)
	assert_bool(LightGrate.open_in(r, [Vector3(300, 330, 260)])).is_true()
	assert_bool(LightGrate.open_in(r, [Vector3(100, 330, 260)])).is_false()
	assert_bool(LightGrate.open_in(r, [])).is_false()

func test_istukan_freezes_in_svetets_light() -> void:
	assert_bool(KoscheiLights.frozen(Vector2(500, 300), [Vector3(400, 300, 260)])).is_true()
	assert_bool(KoscheiLights.frozen(Vector2(800, 300), [Vector3(400, 300, 260)])).is_false()

func test_grate_runs_are_vertical_columns() -> void:
	var g := PackedStringArray(["#Q#Q", "#Q#.", "#Q#Q", "####"])
	var runs := KoscheiLights.grate_runs(g)
	assert_int(runs.size()).is_equal(3)
	assert_bool(runs.has(Vector3i(1, 0, 2))).is_true()
	assert_bool(runs.has(Vector3i(3, 0, 0))).is_true()
	assert_bool(runs.has(Vector3i(3, 2, 2))).is_true()

func test_pendulum_repeats_every_period() -> void:
	var lv: Dictionary = _tune().level
	var per := float(lv.pendulum_period)
	assert_float(per).is_equal(2.4)
	var a := ChainPendulum.bob_at(0.3, per, 0.9, 160.0)
	var b := ChainPendulum.bob_at(0.3 + per, per, 0.9, 160.0)
	assert_float(a.distance_to(b)).is_less(0.01)
	assert_float(ChainPendulum.bob_at(0.0, per, 0.9, 160.0).x).is_equal_approx(0.0, 0.001)

func test_svetets_burns_its_time_then_goes_out() -> void:
	var b: Brazier = auto_free(Brazier.new())
	b.burn_time = 12.0
	b.lit = true
	b.burn_t = 12.0
	b._process(11.9)
	assert_bool(b.lit).is_true()
	b._process(0.2)
	assert_bool(b.lit).is_false()
	assert_float(float(_tune().level.svetets_time)).is_equal(12.0)
	assert_float(float(_tune().level.svetets_r)).is_equal(260.0)

func test_json_reach_and_reach_dark_match_the_jump_model() -> void:
	for tp: Dictionary in _raw().templates:
		var socks: Array = []
		for s: Dictionary in tp.sockets:
			socks.append("%s%d" % [s.side, int(s.module)])
		for dark in [false, true]:
			var table: Dictionary = tp.get("reach_dark", tp.reach) if dark else tp.reach
			var got := ReachModel.new(PackedStringArray(tp.grid), int(tp.w), int(tp.h), not dark).reach(socks)
			for k: String in table:
				var a: Array = (table[k] as Array).duplicate()
				var b: Array = (got[k] as Array).duplicate()
				a.sort()
				b.sort()
				assert_array(b).override_failure_message("%s %s dark %s: model %s json %s" % [tp.id, k, dark, b, a]).is_equal(a)
