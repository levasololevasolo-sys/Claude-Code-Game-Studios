## А-5 lite: backdrop tiles break their repeat; the foreground strip lays out by index.
extends GdUnitTestSuite

func test_tile_looks_never_repeat_within_two_tiles() -> void:
	for sd in 6:
		var looks := Backdrop.tile_looks(3, 30, sd, true)
		for k in range(1, looks.size()):
			assert_bool(looks[k] == looks[k - 1]).is_false()
			if k >= 2:
				assert_bool(looks[k] == looks[k - 2]).is_false()

func test_tile_looks_keep_variants_apart_in_a_row() -> void:
	var looks := Backdrop.tile_looks(3, 30, 4, true)
	for k in range(1, looks.size()):
		assert_int(looks[k].x).is_not_equal(looks[k - 1].x)

func test_tile_looks_with_two_variants_still_avoid_the_two_back_look() -> void:
	var looks := Backdrop.tile_looks(2, 30, 1, true)
	for k in range(2, looks.size()):
		assert_bool(looks[k] == looks[k - 2]).is_false()

func test_tile_looks_mirror_off_matches_variant_order() -> void:
	var looks := Backdrop.tile_looks(3, 12, 2, false)
	var order := Backdrop.variant_order(3, 12, 2)
	for k in looks.size():
		assert_int(looks[k].x).is_equal(order[k])
		assert_int(looks[k].y).is_equal(0)

func test_tile_looks_use_mirroring() -> void:
	var flips := 0
	for l: Vector2i in Backdrop.tile_looks(3, 30, 3, true):
		flips += l.y
	assert_int(flips).is_between(5, 25)

func test_tile_jitter_stays_in_bounds() -> void:
	for k in 40:
		assert_float(Backdrop.tile_jitter(k, 3, 34.0)).is_between(-34.0, 34.0)
	assert_float(Backdrop.tile_jitter(5, 3, 0.0)).is_equal(0.0)

func test_foreground_visible_range_covers_the_screen() -> void:
	var r := ForegroundBand.visible_range(1000.0, 1920.0, 50.0)
	assert_float(float(r.x) * 50.0).is_less_equal(1000.0 - 50.0)
	assert_float(float(r.y) * 50.0).is_greater_equal(2920.0)

func test_foreground_kind_is_from_the_list_and_stable() -> void:
	var kinds := ["reed", "tuft"]
	for i in 20:
		assert_array(kinds).contains([ForegroundBand.kind_at(i, kinds, 7)])
	assert_str(ForegroundBand.kind_at(3, kinds, 7)).is_equal(ForegroundBand.kind_at(3, kinds, 7))
	assert_str(ForegroundBand.kind_at(3, [], 7)).is_equal("tuft")

func test_foreground_hash_is_in_unit_range() -> void:
	for i in 50:
		assert_float(ForegroundBand.hash01(i - 25, 9, 2)).is_between(0.0, 0.99999)
