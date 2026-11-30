## NpcPortrait (lobby fix 2026-11-30): source choice, head-and-shoulders crop,
## head finding and the #FF00FF key of painted portraits. Pure logic only.
extends GdUnitTestSuite

const TEX: Vector2 = Vector2(512, 512)

func test_source_prefers_the_painted_portrait() -> void:
	assert_str(NpcPortrait.source(true, true)).is_equal("custom")
	assert_str(NpcPortrait.source(true, false)).is_equal("custom")
	assert_str(NpcPortrait.source(false, true)).is_equal("sprite")
	assert_str(NpcPortrait.source(false, false)).is_equal("")

func test_custom_path_uses_the_scene_name_id() -> void:
	assert_str(NpcPortrait.custom_path("bayun")).is_equal("res://assets/art/portraits/bayun.png")

func test_crop_starts_just_above_the_figure_not_at_the_empty_top() -> void:
	# Баюн's bust: figure in rows 237..512 (the bug: a full-height crop from row 0)
	var used := Rect2(29, 237, 467, 275)
	var r := NpcPortrait.crop_rect(used, 350.0, TEX, NpcPortrait.FRAME_ASPECT)
	assert_float(r.position.y).is_less(used.position.y)
	assert_float(r.position.y).is_greater(used.position.y - used.size.y * 0.1)
	assert_float(r.end.y).is_less_equal(TEX.y)

func test_crop_has_the_frame_aspect_and_is_centred_on_the_head() -> void:
	var r := NpcPortrait.crop_rect(Rect2(29, 237, 467, 275), 350.0, TEX, NpcPortrait.FRAME_ASPECT)
	assert_float(r.size.x / r.size.y).is_equal_approx(NpcPortrait.FRAME_ASPECT, 0.001)
	assert_float(r.get_center().x).is_equal_approx(350.0, 0.5)

func test_crop_stays_inside_the_texture_at_the_edges() -> void:
	var r := NpcPortrait.crop_rect(Rect2(300, 200, 212, 312), 500.0, TEX, NpcPortrait.FRAME_ASPECT)
	assert_float(r.end.x).is_less_equal(TEX.x)
	assert_float(r.position.x).is_greater_equal(0.0)
	var l := NpcPortrait.crop_rect(Rect2(0, 200, 212, 312), 10.0, TEX, NpcPortrait.FRAME_ASPECT)
	assert_float(l.position.x).is_equal(0.0)

func test_a_full_length_figure_shows_head_and_chest_not_everything() -> void:
	var r := NpcPortrait.crop_rect(Rect2(100, 10, 300, 502), 250.0, TEX, NpcPortrait.FRAME_ASPECT)
	assert_float(r.size.y).is_less_equal(TEX.y * NpcPortrait.MAX_H + 0.01)
	assert_float(r.position.y).is_less_equal(10.0)

func test_empty_used_rect_falls_back_to_the_whole_texture() -> void:
	var r := NpcPortrait.crop_rect(Rect2(), 256.0, TEX, NpcPortrait.FRAME_ASPECT)
	assert_float(r.size.y).is_greater(0.0)

func test_head_is_the_top_run_that_continues_into_the_body() -> void:
	# Сова: an owl on the staff (x 40..49) rises above her head (x 10..24);
	# only the head's run continues down into the body.
	var top := PackedInt32Array()
	var bottom := PackedInt32Array()
	top.resize(60)
	bottom.resize(60)
	for x in range(10, 25):
		top[x] = 8
		bottom[x] = 20
	for x in range(40, 50):
		top[x] = 10
		bottom[x] = 0
	for x in range(44, 46):
		bottom[x] = 20  # the staff
	var hx := NpcPortrait.head_x(top, bottom, 20)
	assert_float(hx).is_between(10.0, 24.0)

func test_head_x_with_nothing_covered_is_the_middle() -> void:
	var top := PackedInt32Array()
	top.resize(40)
	assert_float(NpcPortrait.head_x(top, top, 10)).is_equal(20.0)

func test_magenta_background_keys_to_transparent() -> void:
	var img := Image.create(3, 1, false, Image.FORMAT_RGBA8)
	img.set_pixel(0, 0, Color(1, 0, 1))
	img.set_pixel(1, 0, Color(0.95, 0.05, 0.97))
	img.set_pixel(2, 0, Color(0.6, 0.4, 0.2))
	NpcPortrait.key_magenta(img)
	assert_float(img.get_pixel(0, 0).a).is_equal(0.0)
	assert_float(img.get_pixel(1, 0).a).is_equal(0.0)
	assert_float(img.get_pixel(2, 0).a).is_equal(1.0)
	assert_float(img.get_pixel(2, 0).r).is_equal_approx(0.6, 0.01)

func test_crop_of_a_keyed_image_frames_the_figure() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1))
	img.fill_rect(Rect2i(20, 30, 24, 34), Color(0.5, 0.3, 0.2))
	NpcPortrait.key_magenta(img)
	var t := NpcPortrait.crop_of(img, NpcPortrait.FRAME_ASPECT)
	assert_object(t).is_not_null()
	assert_float(float(t.get_width()) / t.get_height()).is_equal_approx(NpcPortrait.FRAME_ASPECT, 0.05)

func test_bust_rect_keeps_the_full_height_and_the_centre() -> void:
	# a painted square bust (ORDER.md: face in the central 60 % of the width)
	var r := NpcPortrait.bust_rect(TEX, NpcPortrait.FRAME_ASPECT)
	assert_float(r.size.y).is_equal_approx(TEX.y, 0.001)
	assert_float(r.size.x / r.size.y).is_equal_approx(NpcPortrait.FRAME_ASPECT, 0.001)
	assert_float(r.get_center().x).is_equal_approx(TEX.x * 0.5, 0.001)
	# the central 60 % of the width stays in the crop
	assert_float(r.position.x).is_less_equal(TEX.x * 0.2)
	assert_float(r.end.x).is_greater_equal(TEX.x * 0.8)

func test_bust_rect_of_a_wide_image_fits_the_width() -> void:
	var r := NpcPortrait.bust_rect(Vector2(200, 512), NpcPortrait.FRAME_ASPECT)
	assert_float(r.size.x).is_equal_approx(200.0, 0.001)
	assert_float(r.size.y).is_less_equal(512.0)
