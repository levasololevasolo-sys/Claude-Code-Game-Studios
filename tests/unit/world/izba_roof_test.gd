## Owner bug 2026-12-08: on an izba's roof the hero ran on a flat invisible
## line over the painted slopes (on air). The roof is now the facade's painted
## roof line (izba_art.json `roof`, IzbaHouse.roof_points), the flat `r`
## planks are gone there (IzbaHouse.walk_in_roof_cells), and the way up is by
## the window ledges (IzbaHouse.climb_rects). Checked over 40 levels.
extends GdUnitTestSuite

const SEEDS: Array[int] = [1, 3, 7, 11, 42, 99, 2024, 7007]

func _level(tier: int, s: int) -> Dictionary:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	return LevelGen.build(LevelGen.level_seed(s, tier), tier, LevelGen.library(String(loc.get("lib", "swamp"))), t, {})

func _jump_h() -> float:
	return pow(Tune.f("jump_speed"), 2.0) / (2.0 * Tune.f("gravity"))

func test_roof_points_lay_the_line_on_the_drawn_facade() -> void:
	var pts := IzbaHouse.roof_points([[0.0, 0.5], [0.5, 0.0], [1.0, 0.5]], Rect2(100, 200, 400, 300))
	assert_array(Array(pts)).is_equal([Vector2(100, 350), Vector2(300, 200), Vector2(500, 350)])

func test_every_painted_roof_has_its_line() -> void:
	var d := IzbaHouse.load_data()
	for k: String in (d.get("look", {}) as Dictionary).get("loc_art", {}).values():
		var line: Array = (d.get(k, {}) as Dictionary).get("roof", [])
		assert_int(line.size()).override_failure_message("%s has no roof line" % k).is_greater_equal(3)

func test_no_flat_plank_over_a_painted_roof() -> void:
	var cases := 0
	var min_rows := int((IzbaHouse.load_data().get("look", {}) as Dictionary).get("min_rows", 3))
	for tier in range(1, 6):
		for s in SEEDS:
			var l := _level(tier, s)
			var roofed := IzbaHouse.walk_in_roof_cells(l.grid, min_rows)
			if roofed.is_empty():
				continue
			var lr: LevelRoom = auto_free(LevelRoom.new())
			lr.build_level(l)
			for c: Vector2i in roofed:
				cases += 1
				for p: Vector3 in lr.layout.plats:
					var hit := absf(p.y - c.y * lr.cell) < 0.5 and c.x * lr.cell >= p.x and c.x * lr.cell < p.x + p.z
					assert_bool(hit).override_failure_message("tier %d seed %d: a flat plank on roof cell %s" % [tier, s, str(c)]).is_false()
	assert_int(cases).is_greater(0)

func test_roofs_are_walkable_and_reached_by_the_windows() -> void:
	var houses := 0
	var max_deg := Tune.f("floor_max_deg")
	var jh := _jump_h() * 0.9
	for tier in range(1, 6):
		for s in SEEDS.slice(0, 4):
			var lr: LevelRoom = auto_free(LevelRoom.new())
			lr.build_level(_level(tier, s))
			add_child(lr)
			await get_tree().process_frame
			for n: Node in lr.get_children():
				var h := n as IzbaHouse
				if h == null or not h.has_facade():
					continue
				houses += 1
				var line := h.roof_line
				var what := "tier %d seed %d house %s" % [tier, s, str(h.house)]
				assert_int(line.size()).override_failure_message(what + ": no roof").is_greater_equal(3)
				var ground := float(h.house.end.y) * h.cell
				# every roof run, up to the ridge and down, is floor for the hero
				for i in line.size() - 1:
					var v := line[i + 1] - line[i]
					var deg := rad_to_deg(atan2(absf(v.y), absf(v.x)))
					if absf(v.x) > h.cell:  # a short step (a dormer's face) is not walked
						assert_float(deg).override_failure_message("%s: roof run %d is %.0f deg" % [what, i, deg]).is_less_equal(max_deg)
				# the way up without the eaves: ground -> ledges -> the roof
				var art: Dictionary = h.data.get(h._facade_key, {})
				var spans: Array = []  # [x0, x1, y] of every ledge, y its lowest point
				for r: Rect2 in IzbaHouse.climb_rects(art.get("windows", []), h.facade_rect(), h.data.get("look", {})):
					spans.append([r.position.x, r.end.x, r.position.y])
				for ln: Variant in art.get("ledges", []):
					var pts := IzbaHouse.roof_points(ln as Array, h.facade_rect())
					var ys := Array(pts).map(func(q: Vector2) -> float: return q.y)
					spans.append([pts[0].x, pts[pts.size() - 1].x, ys.max()])
				assert_int(spans.size()).override_failure_message(what + ": no ledges").is_greater_equal(2)
				assert_bool(_reaches_roof(spans, line, ground, jh)).override_failure_message(what + ": no way up by the ledges").is_true()
			remove_child(lr)
	assert_int(houses).is_greater(0)

## True when a chain of jumps (each at most `jh` up, ledges within REACH px
## of each other) leads from the ground at `ground` over ledges `spans` onto
## roof `line` (the eave ends alone do not count).
const REACH: float = 120.0
static func _reaches_roof(spans: Array, line: PackedVector2Array, ground: float, jh: float) -> bool:
	var seen := {}
	var q: Array = []
	for i in spans.size():
		if ground - float(spans[i][2]) <= jh:
			seen[i] = true
			q.append(i)
	while not q.is_empty():
		var a: Array = spans[q.pop_back()]
		for k in 9:  # the roof over the ledge and a step to each side
			var rx := clampf(float(a[0]) - REACH + (float(a[1]) - float(a[0]) + 2.0 * REACH) * k / 8.0, line[0].x + 40.0, line[line.size() - 1].x - 40.0)
			var ry := _line_y(line, rx)
			if float(a[2]) - ry > 20.0 and float(a[2]) - ry <= jh:
				return true
		for j in spans.size():
			var b: Array = spans[j]
			if seen.has(j):
				continue
			var gap := maxf(float(b[0]) - float(a[1]), float(a[0]) - float(b[1]))
			if gap <= REACH and float(a[2]) - float(b[2]) <= jh:
				seen[j] = true
				q.append(j)
	return false

static func _line_y(line: PackedVector2Array, x: float) -> float:
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		if x >= a.x and x <= b.x and b.x > a.x:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return line[0].y if x < line[0].x else line[line.size() - 1].y
