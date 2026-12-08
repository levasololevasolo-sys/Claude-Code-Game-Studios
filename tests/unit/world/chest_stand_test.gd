## Owner bug 2026-12-08: chests hung over a ledge end and stood on an izba's
## porch in front of its door, where a house chest belongs inside the house.
## Chest.spawn_spot puts every chest of a level; Chest.stand_problem says why a
## spot is wrong. Every chest of 40 levels (5 locations x 8 seeds) must stand
## clear, the house chests bound to their izba.
extends GdUnitTestSuite

const SEEDS: Array[int] = [1, 3, 7, 11, 42, 99, 2024, 7007]

func _level(tier: int, s: int) -> Dictionary:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	return LevelGen.build(LevelGen.level_seed(s, tier), tier, LevelGen.library(String(loc.get("lib", "swamp"))), t, {})

## The level room of `l` in the tree (an izba loads its facade in _ready) with
## its houses: [lr, houses].
func _room(l: Dictionary) -> Array:
	var lr: LevelRoom = auto_free(LevelRoom.new())
	lr.build_level(l)
	add_child(lr)
	var hs := IzbaHouse.attach(lr)
	return [lr, hs]

func _half_w(tier: int) -> float:
	var ch: Chest = auto_free(Chest.new())
	ch.land = String((Tune.table("locations").get(str(tier), {}) as Dictionary).get("lib", "swamp"))
	ch.grade = ChestLoot.ORNATE
	return ch.half_w()

func test_every_chest_of_a_level_stands_clear() -> void:
	var n := 0
	var housed := 0
	for tier in range(1, 6):
		var hw := _half_w(tier)
		for s in SEEDS:
			var l := _level(tier, s)
			var rh := _room(l)
			var lr: LevelRoom = rh[0]
			await get_tree().process_frame
			for c: Dictionary in l.chests:
				# Act
				var spot := Chest.spawn_spot(c.c, lr, rh[1])
				# Assert
				var why := Chest.stand_problem(spot.pos, hw, lr, rh[1], spot.house)
				assert_str(why).override_failure_message("tier %d seed %d chest %s: %s" % [tier, s, str(c.c), why]).is_empty()
				n += 1
				if spot.house != null:
					housed += 1
			remove_child(lr)
	assert_int(n).is_greater(100)
	# the yard chests of the izbas are in the game, inside their houses
	assert_int(housed).is_greater(0)

func test_a_ledge_end_a_porch_and_an_unbound_house_spot_are_refused() -> void:
	# Arrange: a forest level with a walk-in izba
	var found := { "overhang": false, "not_in_house": false }
	for s in SEEDS:
		var l := _level(1, s)
		var rh := _room(l)
		var lr: LevelRoom = rh[0]
		await get_tree().process_frame
		for h: IzbaHouse in rh[1]:
			if not h.has_facade():
				continue
			var b := h.house
			var p := lr.cell_floor(Vector2i(b.position.x + b.size.x / 2, b.end.y - 1))
			p.y = Chest.floor_y(p, lr)
			# Act / Assert: in the house box, not bound to the house
			assert_str(Chest.stand_problem(p, 30.0, lr, rh[1], null)).is_equal("not_in_house")
			assert_str(Chest.stand_problem(p, 30.0, lr, rh[1], h)).is_not_equal("not_in_house")
			found.not_in_house = true
		# a ledge end: a floor cell with air beside it on the same row
		for y in range(1, lr.rows - 1):
			if found.overhang:
				break
			for x in range(1, lr.cols - 1):
				var c := Vector2i(x, y)
				if lr.solid(c) and not lr.floor_cell(c + Vector2i(0, -1)) and not lr.floor_cell(c + Vector2i(1, 0)) \
						and not lr.floor_cell(c + Vector2i(1, -1)) and not lr.floor_cell(c + Vector2i(1, 1)):
					var p := Vector2((x + 1) * lr.cell - 6.0, y * lr.cell)
					assert_str(Chest.stand_problem(p, 30.0, lr, [])).is_equal("overhang")
					found.overhang = true
					break
		remove_child(lr)
		if found.overhang and found.not_in_house:
			break
	assert_bool(found.overhang and found.not_in_house).is_true()

## Owner bug 2026-12-08 (2): in a cave the chest seemed to hang over the
## ground: its halo lit the floor's top under it. Every glow is cut at the
## floor line.
func test_a_chest_glow_stops_at_the_floor_line() -> void:
	# a halo centred over the chest, big enough to reach under the floor
	var pts := Chest.dome_points(Vector2(0, -26), 60.0)
	assert_int(pts.size()).is_greater(3)
	var lowest := -INF
	for q: Vector2 in pts:
		lowest = maxf(lowest, q.y)
	assert_float(lowest).is_equal(0.0)
	# a disc wholly under the floor draws nothing
	assert_int(Chest.dome_points(Vector2(0, 50), 20.0).size()).is_equal(0)

## Owner bug 2026-12-08 (2): a berry bush and a hint stump stood over a chest.
## No floor prop of the room features (hints, curios, an overgrown room's
## floor) lands within two cells of a chest, over 40 levels.
func test_no_floor_prop_stands_on_a_chest() -> void:
	var tbl := Tune.table(RoomMutators.TABLE)
	var props := 0
	for tier in range(1, 6):
		for s in SEEDS:
			var l := _level(tier, s)
			var lseed := int(l.get("seed", s))
			var spots: Array = []
			for h: Dictionary in RoomMutators.hints(l, tbl, lseed, {"hint_all": true}):
				spots.append(h.c)
			for cu: Dictionary in RoomMutators.curios(l, tbl, lseed):
				spots.append(cu.c)
			for c: Variant in spots:
				props += 1
				assert_bool(RoomMutators.near_chest(l, c as Vector2i)) \
					.override_failure_message("tier %d seed %d: a floor prop at %s by a chest" % [tier, s, str(c)]).is_false()
	assert_int(props).is_greater(20)
