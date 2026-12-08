## The pit under «Мост над чёрной водой» (sw_bridge_01) can be climbed out of when
## its drain socket is sealed (bot review 2026-11-28: in 85 of 150 swamp levels the
## hero who fell in could never leave — from bog water a jump is 2 cells, the wall
## ledges are 3 up). The cells under the first ledges are dry floor.
extends GdUnitTestSuite

func _tpl(id: String) -> Dictionary:
	var lib := LevelGen.library("swamp")
	for t: Dictionary in lib.get("templates", []):
		if String(t.get("id", "")) == id:
			return t
	return {}

func test_bridge_pit_dry_under_wall_ledges() -> void:
	# Arrange
	var t := _tpl("sw_bridge_01")
	assert_bool(t.is_empty()).is_false()
	var g: Array = t.grid
	var bottom := String(g[g.size() - 2])  # the water row above the floor
	# Act / Assert: the floor next to each wall, under the wall ledges, is not bog
	for x in [1, 2, 3, 4, bottom.length() - 5, bottom.length() - 4, bottom.length() - 3, bottom.length() - 2]:
		assert_str(bottom[x]).override_failure_message("cell %d of the pit row is '%s'" % [x, bottom[x]]).is_not_equal("~")

func test_bog_jump_lower_than_bridge_ledge_rise() -> void:
	# the reason for the dry cells: a jump from bog water does not reach the 3-cell ledge
	var lv: Dictionary = Tune.data.get("level", {})
	assert_int(int(lv.get("bog_jump_cells", 2))).is_less(3)
