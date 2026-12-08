## Regression tests of the location bugs of 2026-12-08 (thread «Баги
## локаций»): the pure rules behind dress placement, labels, drops, backdrop
## seams, shafts, hp bars and gear on the hero's back. The level-wide sweep is
## the `decor` integration check (tests/integration/world/decor_check_driver.gd).
extends GdUnitTestSuite

# ---- dress on a floor run (bugs 1, 9, 18, 20)

func test_fit_on_run_slides_a_piece_off_the_run_end() -> void:
	# Arrange: a run of cells 10..14 (400..600 px), a 120 px piece centred at 590.
	var sz := Vector2(120, 80)
	# Act
	var r := LevelDecor.fit_on_run(sz, 590.0, 10, 15, 400.0, 40.0)
	# Assert: it ends inside the run, less the inset, foot on the floor.
	assert_float(r.end.x).is_less_equal(600.0 - 6.0 + 0.001)
	assert_float(r.position.x).is_greater_equal(400.0 + 6.0 - 0.001)
	assert_float(r.end.y).is_equal_approx(406.0, 0.001)

func test_fit_on_run_narrows_a_piece_wider_than_the_run() -> void:
	var r := LevelDecor.fit_on_run(Vector2(300, 150), 500.0, 10, 13, 400.0, 40.0)
	assert_float(r.size.x).is_less_equal(120.0 - 12.0 + 0.001)
	assert_float(r.size.y / r.size.x).is_equal_approx(150.0 / 300.0, 0.001)

func test_fit_on_run_hangs_a_ceiling_piece_under_the_rock() -> void:
	var r := LevelDecor.fit_on_run(Vector2(80, 60), 500.0, 10, 15, 200.0, 40.0, 6.0, 6.0, true)
	assert_float(r.position.y).is_equal_approx(194.0, 0.001)

func test_place_of_defaults_to_floor_and_reads_the_tag() -> void:
	assert_str(LevelDecor.place_of({})).is_equal("floor")
	assert_str(LevelDecor.place_of({ "place": "none" })).is_equal("none")

func test_dress_table_tags_the_floating_and_water_pieces_none() -> void:
	# The pieces of the bug screenshots that cannot stand on a floor.
	var want := { "forest/cave_09": "none", "forest/surface_03": "none", "swamp/cave_04": "none", "frost/surface_21": "none", "forest/cave_00": "ceiling" }
	for key: String in want:
		var loc := key.get_slice("/", 0)
		var kind := key.get_slice("/", 1).get_slice("_", 0)
		var file := "res://assets/art/dress/%s.webp" % key
		var row: Array = LevelDecor.pieces(loc, kind).filter(func(r: Dictionary) -> bool: return String(r.file) == file)
		assert_int(row.size()).override_failure_message(key).is_equal(1)
		assert_str(LevelDecor.place_of(row[0])).override_failure_message(key).is_equal(String(want[key]))

# ---- curios (bug 7)

func test_clear_floor_cells_skips_a_pit_against_a_wall() -> void:
	# Arrange: a room two modules wide (32 x 9); a one-cell pit at x 28
	# between rock at x 27 and 29, open flat floor further left.
	var g := PackedStringArray()
	for y in 9:
		g.append("#" + ".".repeat(30) + "#")
	g[7] = "#" + ".".repeat(26) + "#.###"
	g[8] = "#".repeat(32)
	var level := { "grid": g, "module_w": 16, "module_h": 9, "rooms": [{ "x": 0, "y": 0, "w": 2, "h": 1, "i": 0 }] }
	# Act
	var cells := RoomMutators.clear_floor_cells(level, 0, 2, 4)
	# Assert: the pit is a floor cell, yet no clear cell lies within 6 cells
	# of the rock round it; the open floor further left still has some.
	assert_bool(RoomMutators.floor_cells(level, 0).has(Vector2i(28, 7))).is_true()
	assert_array(cells).is_not_empty()
	for c: Vector2i in cells:
		assert_int(27 - c.x).is_greater(6)

# ---- world labels (bugs 4, 6)

func test_wrap_lines_breaks_a_long_line_at_spaces() -> void:
	var measure := func(t: String) -> float: return t.length() * 10.0
	var lines := WorldText.wrap_lines("Око не спит. Мимо не пройти, пока оно не уснёт.", 200.0, measure)
	assert_int(lines.size()).is_greater(1)
	for l: String in lines:
		assert_float(float(measure.call(l))).is_less_equal(200.0)
	assert_str(" ".join(lines)).is_equal("Око не спит. Мимо не пройти, пока оно не уснёт.")

func test_fit_box_keeps_a_label_off_the_wall() -> void:
	# A 300 px text centred 40 px from a wall at x 1000.
	var box := WorldText.fit_box(960.0, 440.0, 300.0, Vector2(400.0, 1000.0), 14.0, 160.0)
	assert_float(box.x + 150.0).is_less_equal(1000.0 - 14.0 + 0.001)

func test_fit_box_narrows_to_a_tight_gap() -> void:
	var box := WorldText.fit_box(500.0, 440.0, 440.0, Vector2(300.0, 700.0), 14.0, 160.0)
	assert_float(box.y).is_equal_approx(400.0 - 28.0, 0.001)

func test_fit_box_leaves_a_label_in_a_gap_too_narrow() -> void:
	var box := WorldText.fit_box(500.0, 440.0, 300.0, Vector2(450.0, 560.0), 14.0, 160.0)
	assert_vector(box).is_equal(Vector2(500.0, 440.0))

# ---- weapon drops (bugs 5, 13)

func test_drop_is_out_of_reach_from_the_floor_above() -> void:
	assert_bool(WeaponDrop.in_reach(Vector2(10, -200), 70.0)).is_false()
	assert_bool(WeaponDrop.in_reach(Vector2(10, -20), 70.0)).is_true()

func test_every_weapon_but_the_sickles_has_floor_art() -> void:
	for t: String in ["weapons", "subweapons"]:
		for id: String in Tune.table(t):
			var row: Variant = Tune.table(t)[id]
			if not row is Dictionary or String((row as Dictionary).get("body", "")) == "sickles":
				continue
			assert_object(WeaponDrop.loot_art(id)).override_failure_message(id + ": no floor art").is_not_null()

func test_loot_size_keeps_the_proportion_in_the_box() -> void:
	var s := WeaponDrop.loot_size(Vector2(160, 40), 92.0, 60.0)
	assert_float(s.x).is_equal_approx(92.0, 0.001)
	assert_float(s.y).is_equal_approx(23.0, 0.001)

# ---- backdrop (bugs 2, 8, 12, 19)

func test_right_fade_is_off_for_the_opaque_sky_only() -> void:
	assert_float(Backdrop.right_fade({ "kind": "sky" }, 0.1)).is_equal(0.0)
	assert_float(Backdrop.right_fade({ "kind": "trunks" }, 0.1)).is_equal(0.1)
	assert_float(Backdrop.right_fade({ "kind": "trunks", "fade_right": 0.2 }, 0.1)).is_equal(0.2)

func test_sky_scale_is_the_sky_layer_scroll() -> void:
	assert_float(Backdrop.sky_scale([{ "kind": "moon", "scale": 0.02 }, { "kind": "sky", "scale": 0.12 }])).is_equal(0.12)

func test_shaft_spans_join_rooms_stacked_in_a_shaft() -> void:
	var rooms := [
		{ "i": 0, "x": 2, "y": 1, "w": 1, "h": 1, "band": 1 },
		{ "i": 1, "x": 2, "y": 2, "w": 1, "h": 2, "band": 1 },
		{ "i": 2, "x": 2, "y": 4, "w": 1, "h": 1, "band": 2 },
		{ "i": 3, "x": 3, "y": 2, "w": 2, "h": 1, "band": 1 },
		{ "i": 4, "x": 2, "y": 0, "w": 1, "h": 1, "band": 0 },
	]
	var sp := LevelBackdrop.shaft_spans(rooms)
	assert_that(sp[0]).is_equal(Vector2i(1, 4))
	assert_that(sp[2]).is_equal(Vector2i(1, 4))
	assert_that(sp[3]).is_equal(Vector2i(2, 1))
	assert_bool(sp.has(4)).is_false()

func test_float_pieces_overlap_and_cover_the_shape() -> void:
	var p := LevelArt.float_pieces(400.0, 120.0)
	assert_float(p[0].x).is_equal(0.0)
	assert_float(p[-1].x + p[-1].y).is_equal_approx(400.0, 0.001)
	for i in range(1, p.size()):
		assert_float(p[i].x).is_less(p[i - 1].x + p[i - 1].y)

# ---- hp bars (bug 14), gear on the back (bug 22)

func test_bar_hides_on_a_dead_or_hidden_enemy() -> void:
	assert_bool(Enemy.bar_shown(0.0, 10.0, 0.5, true, false)).is_false()
	assert_bool(Enemy.bar_shown(5.0, 10.0, 0.5, false, true)).is_false()
	assert_bool(Enemy.bar_shown(5.0, 10.0, 0.5, false, false)).is_true()

func test_hip_y_rises_when_the_legs_tuck_up() -> void:
	# Idle: body from y 40 to 440; a tucked jump: from 40 to 340.
	var idle := HeroSprite.hip_y(Rect2(0, 40, 100, 400), HeroSprite.HIP_K)
	var jump := HeroSprite.hip_y(Rect2(0, 40, 100, 300), HeroSprite.HIP_K)
	assert_float(jump).is_less(idle - 50.0)
