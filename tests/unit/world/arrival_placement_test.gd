## Owner bugs 2026-12-02: through a gate the hero came out inside the Водяной
## waiting on the trail's K mark; a chest hung in the air over a platform.
## World.clear_arrival moves enemies off the arrival (LevelRoom.stand_away in a
## level, World.arrival_x in a flat room); Chest.floor_y sets a chest on the floor.
extends GdUnitTestSuite

func _level(tier: int, s: int) -> Dictionary:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	return LevelGen.build(LevelGen.level_seed(s, tier), tier, LevelGen.library(String(loc.get("lib", "swamp"))), t, {})

func _room(l: Dictionary) -> LevelRoom:
	var lr: LevelRoom = auto_free(LevelRoom.new())
	lr.build_level(l)
	return lr

## Cells of socket `s` of room `r` (as LevelFlow._sock_cells).
func _sock_cells(lr: LevelRoom, r: Dictionary, s: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var k := int(s.substr(1))
	var rx := int(r.x) * lr.mw
	var ry := int(r.y) * lr.mh
	match s[0]:
		"L":
			for y in range(k * lr.mh + 4, k * lr.mh + 8):
				out.append(Vector2i(rx, ry + y))
		"R":
			for y in range(k * lr.mh + 4, k * lr.mh + 8):
				out.append(Vector2i(rx + int(r.w) * lr.mw - 1, ry + y))
		"T":
			for x in range(k * lr.mw + 6, k * lr.mw + 10):
				out.append(Vector2i(rx + x, ry))
		"B":
			for x in range(k * lr.mw + 6, k * lr.mw + 10):
				out.append(Vector2i(rx + x, ry + int(r.h) * lr.mh - 1))
	return out

## The hero's arrival past a gate (LevelFlow._pass_gate) and the spot the
## Хозяин of that trail waits on (RunDirector._spawn_mb: a K mark, else a
## pack) when it is in the trail's first room: [{at, mb, room}].
func _gate_cases(l: Dictionary, lr: LevelRoom) -> Array:
	var out: Array = []
	for f: Dictionary in l.forks:
		for tr: Dictionary in f.trails:
			var rooms: Array = tr.rooms
			if rooms.is_empty():
				continue
			var ri := int(rooms[0])
			var cell := Vector2i(-1, -1)
			for m: Dictionary in l.marks:
				if int(m.room) == ri and String(m.ch) == "K" and cell.x < 0:
					cell = m.c
			if cell.x < 0:
				for pk: Dictionary in l.packs:
					if int(pk.room) == ri and cell.x < 0:
						cell = pk.c
			if cell.x < 0:
				continue
			var cells := _sock_cells(lr, l.rooms[int(f.room)], String(tr.sock))
			var past := LevelFlow.past_socket(String(tr.sock), cells, int((Tune.data.get("level", {}) as Dictionary).get("gate_seal_cells", 3)))
			out.append({ "at": lr.cell_floor(lr.stand_near(past, ri)), "mb": lr.cell_floor(cell), "room": ri })
	return out

func test_arrival_x_steps_to_its_own_side() -> void:
	# Arrange / Act / Assert: hero at 500, enemy at 600 → 500 + 300 on the right
	assert_float(World.arrival_x(600.0, 500.0, 300.0, 40.0, 2000.0)).is_equal(800.0)
	assert_float(World.arrival_x(450.0, 500.0, 300.0, 40.0, 2000.0)).is_equal(200.0)

func test_arrival_x_takes_the_other_side_at_a_wall() -> void:
	# hero by the left wall, enemy on his left: no room there, it goes right
	assert_float(World.arrival_x(100.0, 160.0, 300.0, 40.0, 2000.0)).is_equal(460.0)

func test_arrival_x_takes_the_far_wall_in_a_tiny_room() -> void:
	assert_float(World.arrival_x(300.0, 200.0, 900.0, 40.0, 600.0)).is_equal(600.0)

func test_arrival_gap_is_wider_for_a_boss() -> void:
	var lv: Dictionary = Tune.data.get("level", {})
	assert_float(World.arrival_gap(true, lv)).is_greater(World.arrival_gap(false, lv))
	assert_float(World.arrival_gap(false, lv)).is_greater_equal(200.0)

func test_stand_away_moves_a_host_off_every_gate_arrival() -> void:
	# Arrange: 4 seeds of every location, each trail's first room with a host spot
	var need := World.arrival_gap(true, Tune.data.get("level", {}))
	var cases := 0
	var too_close := 0
	for tier in range(1, 6):
		for s in [1, 7, 42, 7007]:
			var l := _level(tier, s)
			var lr := _room(l)
			for c: Dictionary in _gate_cases(l, lr):
				cases += 1
				var at: Vector2 = c.at
				var mb: Vector2 = c.mb
				if mb.distance_to(at) < need:
					too_close += 1
				# Act
				var to := lr.cell_floor(lr.stand_away(at, int(c.room), need, mb))
				# Assert: that far, or the farthest stand spot of a small room
				var far := lr.cell_floor(lr.stand_away(at, int(c.room), INF, mb))
				assert_float(to.distance_to(at)).override_failure_message("tier %d seed %d room %d: host %.0f px from the arrival" % [tier, s, int(c.room), to.distance_to(at)]) \
					.is_greater_equal(minf(need, far.distance_to(at)) - 0.5)
				assert_int(lr.room_at(to - Vector2(0, 4))).is_equal(int(c.room))
	assert_int(cases).is_greater(0)
	# the bug is real: without the move some hosts wait on top of the arrival
	assert_int(too_close).is_greater(0)

func test_every_chest_of_a_level_lands_on_a_floor() -> void:
	# Arrange: 4 seeds of every location
	var raw_air := 0
	for tier in range(1, 6):
		for s in [1, 7, 42, 7007]:
			var l := _level(tier, s)
			var lr := _room(l)
			for c: Dictionary in l.chests:
				var p := lr.cell_floor(c.c)
				if not lr.floor_cell(lr.cell_of(p + Vector2(0, 4))):
					raw_air += 1
				# Act
				p.y = Chest.floor_y(p, lr)
				# Assert: a floor under the feet, open air over it
				var under := lr.cell_of(p + Vector2(0, 4))
				assert_bool(lr.floor_cell(under) and not lr.floor_cell(under + Vector2i(0, -1))) \
					.override_failure_message("tier %d seed %d chest %s in the air" % [tier, s, str(c.c)]).is_true()
	# the bug is real: some chest rows stand over air before Chest.floor_y
	assert_int(raw_air).is_greater(0)

func test_rooster_door_dx_is_measured_from_the_middle() -> void:
	assert_float(RoosterHut.door_dx_of(300.0, 0.5)).is_equal(0.0)
	assert_float(RoosterHut.door_dx_of(300.0, 0.4)).is_equal_approx(-30.0, 0.001)

func test_door_sign_moves_under_the_minimap() -> void:
	# Arrange: a plate over the corner map's left half
	var mm := Rect2(1536, 156, 320, 214)
	var r := Rect2(1400, 135, 433, 59)
	# Act
	var got := Door.clear_of(r, mm, Vector2(1920, 1080))
	# Assert: straight under it, same x, clear of it
	assert_float(got.position.x).is_equal(1400.0)
	assert_bool(got.intersects(mm)).is_false()
	assert_float(got.position.y).is_greater_equal(mm.end.y)

func test_door_sign_away_from_the_minimap_stays_put() -> void:
	var r := Rect2(600, 135, 433, 59)
	assert_that(Door.clear_of(r, Rect2(1536, 156, 320, 214), Vector2(1920, 1080))).is_equal(r)
	assert_that(Door.clear_of(r, Rect2(), Vector2(1920, 1080))).is_equal(r)

func test_minimap_corner_rect_follows_tuning() -> void:
	var r := Minimap.corner_rect({ "minimap_size": [320, 180] })
	assert_that(r).is_equal(Rect2(1536, 156, 320, 180))

func test_wall_beside_an_izba_is_its_side_wall() -> void:
	# the village yard: house box x 122..134, rows 18..21; S column at x 121
	var house := Rect2i(122, 18, 13, 4)
	assert_bool(BreakableWall.beside_house(Vector2i(121, 18), Vector2i(121, 21), house)).is_true()
	assert_bool(BreakableWall.beside_house(Vector2i(135, 18), Vector2i(135, 21), house)).is_true()
	assert_bool(BreakableWall.beside_house(Vector2i(119, 18), Vector2i(119, 21), house)).is_false()
	assert_bool(BreakableWall.beside_house(Vector2i(121, 23), Vector2i(121, 25), house)).is_false()

func test_log_rows_fill_the_wall_height() -> void:
	var rows := BreakableWall.log_rows(160.0, 40.0)
	var sum := 0.0
	for r in rows:
		sum += r
	assert_int(rows.size()).is_equal(4)
	assert_float(sum).is_equal_approx(160.0, 0.001)
