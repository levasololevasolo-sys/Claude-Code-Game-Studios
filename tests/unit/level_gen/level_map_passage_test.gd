## Passages (owner 2026-12-02: «впереди по факту не новая комната, а сплошной
## коридор»): link / corridor rooms glued into one straight strip open, are seen
## and are framed as one room (LevelMap.passage_groups).
extends GdUnitTestSuite

const KINDS: Array = ["link", "corr", "junction", "shaft"]

func _room(i: int, kind: String, x: int, y: int, w: int, h: int) -> Dictionary:
	return { "i": i, "kind": kind, "x": x, "y": y, "w": w, "h": h, "band": 0 }

## hall(0) -R0- link(1) -R0- link(2) -R0- corr(3) -R0- hall(4); link(5) under
## link(2) (B0/T0); secret(6) right of hall(4).
func _fixture() -> Dictionary:
	return {
		"rooms": [_room(0, "hall", 0, 0, 2, 2), _room(1, "link", 2, 1, 1, 1), _room(2, "link", 3, 1, 1, 1),
			_room(3, "corr", 4, 1, 2, 1), _room(4, "hall", 6, 0, 2, 2), _room(5, "link", 3, 2, 1, 1),
			_room(6, "secret", 8, 1, 1, 1)],
		"edges": [[0, 1, "main", "R1", "L0"], [1, 2, "link", "R0", "L0"], [2, 3, "link", "R0", "L0"],
			[3, 4, "main", "R0", "L1"], [2, 5, "link", "B0", "T0"], [4, 6, "branch", "R1", "L0"]],
	}

func test_side_by_side_corridor_rooms_make_one_passage() -> void:
	var g := LevelMap.passage_groups(_fixture(), KINDS)
	assert_int(int(g[1])).is_equal(1)
	assert_int(int(g[2])).is_equal(1)
	assert_int(int(g[3])).is_equal(1)
	assert_int(int(g[0])).is_equal(0)
	assert_int(int(g[4])).is_equal(4)

func test_a_passage_never_bends_into_an_l() -> void:
	# link 5 under link 2 would make the strip an L: it stays a room of its own.
	var g := LevelMap.passage_groups(_fixture(), KINDS)
	assert_int(int(g[5])).is_equal(5)

func test_secret_and_named_rooms_are_never_glued() -> void:
	var g := LevelMap.passage_groups(_fixture(), KINDS)
	assert_int(int(g[6])).is_equal(6)

func test_entering_a_passage_opens_all_of_it() -> void:
	var m := LevelMap.new(_fixture(), KINDS)
	m.visit(0)
	assert_str(m.state(1)).is_equal("seen")
	assert_str(m.state(3)).is_equal("seen")
	m.visit(1)
	assert_str(m.state(2)).is_equal("visited")
	assert_str(m.state(3)).is_equal("visited")
	assert_str(m.state(4)).is_equal("seen")
	assert_that(m.group_rect(2)).is_equal(Rect2(2, 1, 4, 1))

func test_no_kinds_keeps_every_room_apart() -> void:
	var g := LevelMap.passage_groups(_fixture(), [])
	for i in g.size():
		assert_int(int(g[i])).is_equal(i)

## Every passage of real levels of all five locations is one straight
## rectangle (no stone of another room inside the camera frame).
func test_real_passages_are_straight_strips_in_every_location() -> void:
	var tune: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	var locs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/locations.json"))
	var glued := 0
	for tier in range(1, 6):
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		for s in 3:
			var lv := LevelGen.build(LevelGen.level_seed(500 + s, tier), tier, lib, LevelGen.tuning_for(tune))
			var m := LevelMap.new(lv, KINDS)
			for i in (lv.rooms as Array).size():
				var mem := m.members(i)
				if mem.size() < 2 or m.group_of(i) != i:
					continue
				glued += mem.size()
				var area := 0.0
				for mi: int in mem:
					area += float((lv.rooms[mi] as Dictionary).w) * float((lv.rooms[mi] as Dictionary).h)
				assert_float(m.group_rect(i).get_area()).is_equal_approx(area, 0.001)
	assert_int(glued).is_greater(0)
