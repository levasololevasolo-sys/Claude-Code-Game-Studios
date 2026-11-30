## LR-26: a room with a floor run of 3+ cells always gets one living thing,
## even when the per-run chance picks none.
extends GdUnitTestSuite

func test_room_with_a_floor_gets_at_least_one_critter() -> void:
	# Arrange: a one-module room, a 14-cell floor, critter chance 0
	var lr: LevelRoom = auto_free(LevelRoom.new())
	lr.cols = 16
	lr.rows = 9
	lr.mw = 16
	lr.mh = 9
	var g := PackedStringArray()
	for y in 9:
		g.append("#" + ".".repeat(14) + "#" if y < 8 else "#".repeat(16))
	lr.grid = g
	var dec: LevelDecor = auto_free(LevelDecor.new())
	dec.lr = lr
	dec.room = { "i": 0, "x": 0, "y": 0, "w": 1, "h": 1, "band": 0 }
	var cr: Critters = auto_free(Critters.new())
	cr.decor = dec
	cr.spec = { "dress": "swamp", "critter_chance": 0.0 }
	# Act
	cr.place()
	# Assert
	assert_int(cr.items.size()).is_equal(1)
