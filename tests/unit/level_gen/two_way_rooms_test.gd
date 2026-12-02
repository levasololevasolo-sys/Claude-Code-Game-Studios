## Two-way rooms (owner 2026-11-30: «все комнаты должны быть проходимы, чтобы я
## мог спокойно возвращаться назад»). Every door of a room template reaches every
## other door in its reach table (tools/level-proto/two_way.py lays the planks),
## and the generated connector rooms can be climbed back up through a top hole.
extends GdUnitTestSuite

const LOCS: Array[String] = ["swamp", "forest", "frost", "bridge", "koschei"]

func _live_socks(reach: Dictionary) -> Array:
	# A socket that reaches nothing and that nothing reaches is never linked.
	var out: Array = []
	for s: String in reach:
		var used := not (reach[s] as Array).is_empty()
		for o: String in reach:
			if s in (reach[o] as Array):
				used = true
		if used:
			out.append(s)
	return out

func test_every_template_door_reaches_every_other_door() -> void:
	for loc in LOCS:
		var lib := LevelGen.library(loc)
		for t: Dictionary in lib.get("templates", []):
			if String(t.get("kind", "")) == "seal":
				continue
			var reach: Dictionary = t.get("reach", {})
			var socks := _live_socks(reach)
			for a: String in socks:
				for b: String in socks:
					if a == b:
						continue
					assert_bool(b in (reach[a] as Array)).override_failure_message(
						"%s: %s does not reach %s" % [t.id, a, b]).is_true()

func test_link_with_top_hole_has_planks_up() -> void:
	# Arrange / Act
	var t := LevelGen.link_template(["B0", "T0"])
	var g: PackedStringArray = t.grid
	# Assert: a plank under the hole (row 2) and one 3 rows lower (row 5)
	assert_str(g[2].substr(6, 2)).is_equal("==")
	assert_str(g[5].substr(8, 4)).is_equal("====")
	# the other half of the hole stays open for a fall through
	assert_str(g[2].substr(8, 2)).is_equal("..")
	assert_bool("T0" in (t.reach.B0 as Array)).is_true()

func test_link_without_top_hole_has_no_planks() -> void:
	var t := LevelGen.link_template(["L0", "R0"])
	for row: String in t.grid:
		assert_bool(row.contains("=")).is_false()
