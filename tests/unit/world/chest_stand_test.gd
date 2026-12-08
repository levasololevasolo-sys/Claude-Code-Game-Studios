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
