## Smooth ground (owner 2026-11-30): a body the hero's size, at his run speed,
## with his floor settings (tuning floor_max_deg, floor_snap), walks up and
## down the slopes LevelRoom.find_ramps lays on a 1-cell and a 2-cell step.
extends GdUnitTestSuite

const C := 40.0

func _world(grid: Array) -> Node2D:
	var root: Node2D = auto_free(Node2D.new())
	add_child(root)
	var g := PackedStringArray(grid)
	var body := StaticBody2D.new()
	for y in g.size():
		for x in g[y].length():
			if g[y][x] == "#":
				var s := CollisionShape2D.new()
				var r := RectangleShape2D.new()
				r.size = Vector2(C, C)
				s.shape = r
				s.position = Vector2(x + 0.5, y + 0.5) * C
				body.add_child(s)
	var lv: Dictionary = Tune.data.level
	for rp: Dictionary in LevelRoom.find_ramps(g, {}, lv.ramp_len, int(lv.ramp_max_h)):
		var s := CollisionShape2D.new()
		var p := ConvexPolygonShape2D.new()
		var pts := PackedVector2Array()
		for q: Vector2 in rp.pts:
			pts.append(q * C)
		p.points = pts
		s.shape = p
		body.add_child(s)
	root.add_child(body)
	return root

func _hero(at: Vector2) -> CharacterBody2D:
	var h := CharacterBody2D.new()
	var s := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(Player.W, Player.H)
	s.shape = r
	s.position = Vector2(0, -Player.H / 2.0)
	h.add_child(s)
	h.floor_snap_length = Tune.f("floor_snap")
	h.floor_max_angle = deg_to_rad(Tune.f("floor_max_deg"))
	h.floor_constant_speed = true
	h.position = at
	return h

func _walk(h: CharacterBody2D, dir: float, frames: int) -> void:
	for i in frames:
		h.velocity.x = dir * Tune.f("run_speed")
		h.velocity.y = 0.0 if h.is_on_floor() else h.velocity.y + Tune.f("gravity") / 60.0
		h.move_and_slide()
		await get_tree().physics_frame

func test_hero_walks_up_and_down_one_and_two_cell_slopes() -> void:
	# Arrange: walls at both ends, low floor top at row 8; a 1-cell step at x 10, a 2-cell step at x 18
	var w := _world([
		"#............................#",
		"#............................#",
		"#............................#",
		"#............................#",
		"#............................#",
		"#.................############",
		"#.................############",
		"#.........####################",
		"##############################",
	])
	var h := _hero(Vector2(2 * C, 8 * C))
	w.add_child(h)
	# Act: run right for 3 s
	await _walk(h, 1.0, 180)
	# Assert: he stands on the highest floor (top of row 5), past x 20 cells
	assert_float(h.position.x).is_greater(20 * C)
	assert_float(h.position.y).is_equal_approx(5 * C, 2.0)
	# Act: run back left; he comes down to the low floor
	await _walk(h, -1.0, 200)
	assert_float(h.position.y).is_equal_approx(8 * C, 2.0)
	assert_float(h.position.x).is_less(9 * C)
