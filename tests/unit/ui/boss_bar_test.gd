## UX-5: the text zones of a boss fight (BossBar.layout) never cross, the
## bubble says the line without the name prefix and quote marks.
extends GdUnitTestSuite

const SIZES: Array[Vector2] = [Vector2(1920, 1080), Vector2(1280, 720), Vector2(3840, 2160), Vector2(2560, 1080)]

func test_layout_zones_do_not_intersect_pairwise() -> void:
	for vs in SIZES:
		var lay := BossBar.layout(vs)
		var zones: Array[String] = ["hud", "banner", "bar", "name", "hint"]
		for a in zones.size():
			for b in range(a + 1, zones.size()):
				var ra: Rect2 = lay[zones[a]]
				var rb: Rect2 = lay[zones[b]]
				assert_bool(ra.intersects(rb)).override_failure_message("%s × %s at %s" % [zones[a], zones[b], vs]).is_false()

func test_painted_frame_stays_clear_of_the_text_zones() -> void:
	for vs in SIZES:
		var lay := BossBar.layout(vs)
		for z: String in ["hud", "banner", "name", "hint"]:
			assert_bool((lay.frame as Rect2).intersects(lay[z])).override_failure_message("frame × %s at %s" % [z, vs]).is_false()
		assert_bool(Rect2(Vector2.ZERO, vs).encloses(lay.frame)).is_true()

func test_both_painted_frames_fit_the_frame_zone() -> void:
	for vs in SIZES:
		var lay := BossBar.layout(vs)
		for art: String in ["boss", "mini"]:
			var r := HpBarArt.row(art)
			assert_bool(r.is_empty()).override_failure_message("no %s bar art" % art).is_false()
			var fr := HpBarArt.frame_rect(r, BossBar.fill_rect(lay, art))
			assert_bool((lay.frame as Rect2).grow(0.5).encloses(fr)).override_failure_message("%s frame %s outside %s at %s" % [art, fr, lay.frame, vs]).is_true()

func test_mini_boss_bar_is_shorter_and_centred() -> void:
	var lay := BossBar.layout(Vector2(1920, 1080))
	var m := BossBar.fill_rect(lay, "mini")
	assert_float(m.size.x).is_equal_approx(960.0 * BossBar.MINI_K, 0.01)
	assert_float(m.get_center().x).is_equal_approx(960.0, 0.01)
	assert_bool(BossBar.fill_rect(lay, "boss") == lay.bar).is_true()

func test_layout_matches_the_spec_at_1080p() -> void:
	var lay := BossBar.layout(Vector2(1920, 1080))
	assert_float((lay.banner as Rect2).position.y).is_equal(200.0)
	assert_float((lay.bar as Rect2).position.y).is_equal(1080.0 - 48.0 - 40.0)
	assert_float((lay.bar as Rect2).size.x).is_equal(960.0)
	assert_float((lay.bar as Rect2).get_center().x).is_equal(960.0)
	assert_float((lay.hud as Rect2).end.y).is_equal(190.0)

func test_layout_stays_inside_the_screen() -> void:
	for vs in SIZES:
		var screen := Rect2(Vector2.ZERO, vs)
		for z: String in ["hud", "banner", "bar", "frame", "name", "hint"]:
			assert_bool(screen.encloses(BossBar.layout(vs)[z])).is_true()

func test_bubble_text_drops_prefix_and_quotes() -> void:
	assert_str(BossBar.bubble_text("Кикимора: «Запутаю! Кудель моя крепкая!»")).is_equal("Запутаю! Кудель моя крепкая!")
	assert_str(BossBar.bubble_text("«Ступа моя, неси!»")).is_equal("Ступа моя, неси!")
	assert_str(BossBar.bubble_text("Опять ты, Ждан? Печь не остыла.")).is_equal("Опять ты, Ждан? Печь не остыла.")

func test_bubble_text_keeps_a_colon_inside_the_line() -> void:
	assert_str(BossBar.bubble_text("Слушай: уходи.")).is_equal("Слушай: уходи.")

func test_bubble_shows_at_most_max_time() -> void:
	assert_float(BossBar.bubble_a(1.0, 3.0, 2.5)).is_equal(1.0)
	assert_float(BossBar.bubble_a(2.5, 3.0, 2.5)).is_equal(0.0)
	assert_float(BossBar.bubble_a(1.0, 0.0, 2.5)).is_equal(0.0)

func test_bubble_rect_stays_in_the_hint_band() -> void:
	var lay := BossBar.layout(Vector2(1920, 1080))
	var band: Rect2 = lay.hint
	for head in [Vector2(10, 5), Vector2(1900, 1070), Vector2(960, 500)]:
		var r := BossBar.bubble_rect(head, Vector2(400, 70), band)
		assert_bool(band.encloses(r)).is_true()
