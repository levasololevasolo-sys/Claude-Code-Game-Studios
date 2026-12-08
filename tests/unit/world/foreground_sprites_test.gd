extends GdUnitTestSuite

## ForegroundBand painted pieces: which files a location gets and where each
## piece stands on the screen.

func test_sprites_for_keeps_only_existing_files_of_the_dress() -> void:
	# Arrange
	var sp := {"sprites": {"swamp": ["res://assets/art/backgrounds/sun.webp", "res://nope.webp"], "forest": ["res://assets/art/backgrounds/sun.webp"]}}
	# Act
	var out := ForegroundBand.sprites_for(sp, "swamp")
	# Assert
	assert_array(out).is_equal(["res://assets/art/backgrounds/sun.webp"])

func test_sprites_for_missing_dress_is_empty() -> void:
	assert_array(ForegroundBand.sprites_for({"sprites": {}}, "frost")).is_empty()
	assert_array(ForegroundBand.sprites_for({}, "frost")).is_empty()

func test_sprite_rect_stands_on_the_screen_bottom_sunk_by_share() -> void:
	# Arrange: no gaps, one fixed height
	var hr := [200.0, 200.0]
	# Act
	var rc := ForegroundBand.sprite_rect(3, 7, 300.0, 0.0, hr, 0.0, 0.25, 0.5)
	# Assert
	assert_float(rc.size.y).is_equal(200.0)
	assert_float(rc.size.x).is_equal(100.0)
	assert_float(rc.end.y).is_equal(ForegroundBand.VIEW.y + 50.0)

func test_sprite_rect_gap_share_one_leaves_every_slot_empty() -> void:
	for i in 50:
		assert_float(ForegroundBand.sprite_rect(i, 7, 300.0, 0.0, [150, 260], 1.0, 0.2, 1.0).size.x).is_equal(0.0)

func test_sprite_rect_moves_left_with_the_strip_offset() -> void:
	var a := ForegroundBand.sprite_rect(4, 9, 300.0, 0.0, [150, 260], 0.0, 0.2, 1.0)
	var b := ForegroundBand.sprite_rect(4, 9, 300.0, 120.0, [150, 260], 0.0, 0.2, 1.0)
	assert_float(a.position.x - b.position.x).is_equal_approx(120.0, 0.001)
