## Калинов мост library and its hazards (LD-1, GD-06): the template set, the
## jump model with R (crumbling span = platform), f (fire = void) and j (vent =
## air), the crumbling span and vent clocks, the fire's damage and safe ledge,
## and levels of tier 4 built from the library.
extends GdUnitTestSuite

const PATH: String = "res://assets/data/room_templates_bridge.json"

func _raw() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(PATH))

func _tune() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))

## A 2x1 corridor (L0, R0) whose floor between two piers is a 6-cell pit of
## fire `f`; `span` is laid across the pit's top row (or air when ".").
func _pit_room(span: String) -> PackedStringArray:
	var rows := PackedStringArray()
	rows.append("#".repeat(32))
	for y in range(1, 4):
		rows.append("#" + ".".repeat(30) + "#")
	rows.append("D" + ".".repeat(30) + "D")
	rows.append("D" + ".".repeat(30) + "D")
	rows.append("D.." + "#".repeat(10) + span.repeat(6) + "#".repeat(10) + "..D")
	rows.append("D.." + "#".repeat(10) + "ffffff" + "#".repeat(10) + "..D")
	rows.append("#".repeat(32))
	return rows

func test_library_has_the_ld1_kinds_and_counts() -> void:
	var want := { "entry": 2, "corr": 3, "bridge": 5, "shaft": 2, "arena": 3, "hall": 3, "climb": 1, "nook": 1,
		"secret": 2, "gauntlet": 2, "fork": 2, "altar": 1, "junction": 1, "lairgate": 1, "seal": 3 }
	var got := {}
	for tp: Dictionary in _raw().templates:
		got[tp.kind] = int(got.get(tp.kind, 0)) + 1
	for k: String in want:
		# the LD cave rooms stay; the open rooms of LR-50 (room_kit) come on top
		assert_int(int(got.get(k, 0))).override_failure_message("kind %s" % k).is_greater_equal(int(want[k]))
	for k: String in ["yard", "transition"]:
		assert_int(int(got.get(k, 0))).override_failure_message("kind %s" % k).is_greater_equal(1)

## LR-50: rooms under the open sky (surface strip), three altar variants (LR-55).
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
	assert_int(sky).is_greater_equal(4)
	assert_int(altars).is_greater_equal(3)

func test_half_the_templates_hold_a_crumbling_span_or_a_vent() -> void:
	var n := 0
	var tpls: Array = _raw().templates
	for tp: Dictionary in tpls:
		var g := "".join(PackedStringArray(tp.grid))
		if g.contains("R") or g.contains("j"):
			n += 1
	assert_int(n * 2).is_greater_equal(tpls.size())

func test_safe_nodes_and_every_room_are_free_of_bog() -> void:
	for tp: Dictionary in _raw().templates:
		var g := "".join(PackedStringArray(tp.grid))
		assert_bool(g.contains("~") or g.contains("B")).override_failure_message(String(tp.id)).is_false()
		if String(tp.kind) in ["entry", "fork", "altar", "lairgate", "junction"]:
			for ch in ["R", "f", "j"]:
				assert_bool(g.contains(ch)).override_failure_message("%s holds %s" % [tp.id, ch]).is_false()

func test_hero_shield_is_one_unique_hall_from_tier_4() -> void:
	var found: Array = []
	for tp: Dictionary in _raw().templates:
		if "".join(PackedStringArray(tp.grid)).contains("U"):
			found.append(tp)
	assert_int(found.size()).is_equal(1)
	assert_str(String(found[0].kind)).is_equal("hall")
	assert_int(int(found[0].tier_min)).is_equal(4)
	assert_bool(bool(found[0].unique)).is_true()

func test_reach_crosses_a_fire_pit_on_a_crumbling_span() -> void:
	var m := ReachModel.new(_pit_room("R"), 2, 1)
	var r := m.reach(["L0", "R0"])
	assert_array(r.L0).contains(["R0"])
	assert_array(r.R0).contains(["L0"])

func test_reach_fails_over_a_fire_pit_without_a_span() -> void:
	var m := ReachModel.new(_pit_room("."), 2, 1)
	var r := m.reach(["L0", "R0"])
	assert_array(r.L0).not_contains(["R0"])

func test_reach_treats_fire_as_void_and_a_vent_as_air() -> void:
	var g := _pit_room("R")
	var m := ReachModel.new(g, 2, 1)
	# the fire cell itself can not be stood in; the span above it can
	assert_bool(m.standable(7, 14)).is_false()
	assert_bool(m.standable(5, 14)).is_true()
	# a vent marker on a pier is a standing cell like air
	var row := g[5]
	g[5] = row.substr(0, 4) + "j" + row.substr(5)
	var mj := ReachModel.new(g, 2, 1)
	assert_bool(mj.standable(5, 4)).is_true()
	assert_array(mj.reach(["L0", "R0"]).L0).contains(["R0"])

func test_json_reach_matches_the_jump_model_for_every_template() -> void:
	var raw := _raw()
	for tp: Dictionary in raw.templates:
		var socks: Array = []
		for s: Dictionary in tp.sockets:
			socks.append("%s%d" % [s.side, int(s.module)])
		var m := ReachModel.new(PackedStringArray(tp.grid), int(tp.w), int(tp.h))
		var got := m.reach(socks)
		for k: String in tp.reach:
			var a: Array = (tp.reach[k] as Array).duplicate()
			var b: Array = (got[k] as Array).duplicate()
			a.sort()
			b.sort()
			assert_array(b).override_failure_message("%s %s: model %s json %s" % [tp.id, k, b, a]).is_equal(a)

func test_crumbling_span_cracks_falls_and_returns_on_time() -> void:
	var sp: CrumbleSpan = auto_free(CrumbleSpan.new())
	sp.cfg = CrumbleSpan.timings(_tune().level)
	assert_str(sp.step(0.1, false)).is_equal("whole")
	assert_str(sp.step(0.0, true)).is_equal("crack")
	assert_str(sp.step(0.69, false)).is_equal("crack")
	assert_bool(sp.solid()).is_true()
	assert_str(sp.step(0.02, false)).is_equal("fall")
	assert_str(sp.step(0.3, false)).is_equal("gone")
	assert_bool(sp.solid()).is_false()
	assert_str(sp.step(5.9, false)).is_equal("gone")
	assert_str(sp.step(0.2, false)).is_equal("whole")

func test_vent_cycle_has_a_telegraph_before_the_fire() -> void:
	var lv: Dictionary = _tune().level
	var c := float(lv.vent_cycle)
	var warn := float(lv.vent_warn)
	var burn := float(lv.vent_burn)
	assert_float(c).is_equal(3.0)
	assert_float(warn).is_equal(0.9)  # 0.6 -> 0.9: bot 7c, the tell was too short on L4
	assert_str(FireVent.phase_at(0.1, c, warn, burn)).is_equal("idle")
	assert_str(FireVent.phase_at(c - burn - warn + 0.01, c, warn, burn)).is_equal("warn")
	assert_str(FireVent.phase_at(c - burn + 0.01, c, warn, burn)).is_equal("burn")
	assert_str(FireVent.phase_at(c + 0.1, c, warn, burn)).is_equal("idle")

func test_fire_costs_10_percent_and_never_marks_a_span_safe() -> void:
	assert_float(SmorodinaFire.touch_damage(120.0, _tune().level)).is_equal_approx(12.0, 0.001)
	var grid := { Vector2i(0, 0): "#", Vector2i(1, 0): "R", Vector2i(2, 0): "#", Vector2i(3, 0): "f" }
	var at := func(c: Vector2i) -> String: return String(grid.get(c, "."))
	assert_bool(SmorodinaFire.safe_floor(at, Vector2i(0, 0))).is_true()
	assert_bool(SmorodinaFire.safe_floor(at, Vector2i(1, 0))).is_false()
	assert_bool(SmorodinaFire.safe_floor(at, Vector2i(2, 0))).is_false()

func test_runs_are_cut_into_crumbling_pieces() -> void:
	var p := LateHazards.pieces(7, 3)
	assert_int(p.size()).is_equal(3)
	var total := 0
	for v: Vector2i in p:
		total += v.y
		assert_int(v.y).is_less_equal(3)
	assert_int(total).is_equal(7)

func test_tier_4_levels_build_without_fallback_or_bog() -> void:
	var lib := LevelGen.prepare(_raw())
	var t := LevelGen.tuning_for(_tune())
	for s in [7007, 9001, 42, 555, 1234]:
		var lv := LevelGen.build(LevelGen.level_seed(s, 4), 4, lib, t, {})
		assert_bool(bool(lv.fallback)).override_failure_message("seed %d" % s).is_false()
		assert_int((lv.rooms as Array).size()).is_between(30, 60)
		var heroes := 0
		for r: Dictionary in lv.rooms:
			if String(r.id).begins_with("br_hall_hero"):
				heroes += 1
		assert_int(heroes).is_less_equal(1)
		for line: String in lv.grid:
			assert_bool(line.contains("~") or line.contains("B")).is_false()
