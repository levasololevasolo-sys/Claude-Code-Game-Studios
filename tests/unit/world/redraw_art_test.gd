## Art redrawn in Midjourney (owner 2026-12-08, after the location bugs):
## the location chests, the «Чудо-кость» curio, the bomb, and the cave set
## dressing of the bridge and Koschei, which used to be a copy of their surface
## sets. Pipeline: tools/asset-pipeline/mj/. In-game shots: the
## `location-bugs` check (redraw-<lib>.png, cave-<lib>.png).
extends GdUnitTestSuite

const LOCS_OWN_CAVES: Array[String] = ["bridge", "koschei"]

func _md5_of(rows: Array) -> Dictionary:
	var out := {}
	for r: Dictionary in rows:
		var path := String(r.file)
		var bytes := FileAccess.get_file_as_bytes(path)
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_MD5)
		ctx.update(bytes)
		out[ctx.finish().hex_encode()] = path
	return out

func test_bridge_and_koschei_caves_are_not_copies_of_their_surface() -> void:
	for loc in LOCS_OWN_CAVES:
		# Arrange
		var surface := _md5_of(LevelDecor.pieces(loc, "surface"))
		var cave_rows: Array = LevelDecor.pieces(loc, "cave")
		# Act
		var cave := _md5_of(cave_rows)
		var shared := 0
		for h: String in cave:
			if surface.has(h):
				shared += 1
		# Assert
		assert_int(shared).override_failure_message("%s: %d cave pieces are surface copies" % [loc, shared]).is_equal(0)
		assert_int(cave_rows.size()).override_failure_message(loc).is_greater_equal(10)

func test_bridge_and_koschei_caves_have_ceiling_pieces() -> void:
	for loc in LOCS_OWN_CAVES:
		var hang := LevelDecor.pieces(loc, "cave").filter(func(r: Dictionary) -> bool: return LevelDecor.place_of(r) == "ceiling")
		assert_int(hang.size()).override_failure_message(loc).is_greater_equal(2)

func test_every_location_chest_has_its_five_frames() -> void:
	for lib in ["swamp", "forest", "frost", "bridge", "koschei"]:
		for g in [ChestLoot.PLAIN, ChestLoot.STURDY, ChestLoot.ORNATE]:
			var key := "%s_%s" % [lib, g]
			assert_int(Chest.frames_of(key).size()).override_failure_message(key).is_equal(5)
			assert_int(int(Chest.frames_box(key).get("closed_h", 0))).override_failure_message(key).is_equal(150)
	for key in ["challenge_guard", "challenge_trial"]:
		assert_int(Chest.frames_of(key).size()).override_failure_message(key).is_equal(5)

func test_chudo_kost_art_is_wider_than_tall() -> void:
	# The ribcage lies along the floor; the old art was four upright "worms".
	var tex := load(CurioProp.SPRITE_PATH % "chudo_kost") as Texture2D
	assert_object(tex).is_not_null()
	assert_float(float(tex.get_width()) / float(tex.get_height())).is_greater(1.7)
