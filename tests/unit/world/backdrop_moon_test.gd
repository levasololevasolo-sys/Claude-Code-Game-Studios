## Surface sky of the backdrop (thread «Дорисовать фоны локаций до уровня
## эталона», level-review-2026-11-30 LR-30): one moon layer per location, a
## layer's own grade over the look's, and open-topped "sky" rooms counting as
## surface for the horizon.
extends GdUnitTestSuite

const STYLES: Array[String] = ["ruins", "forest", "frost", "bridge", "koschei"]

func after_test() -> void:
	VisualLook.use("")

func test_moon_layer_x_puts_the_moon_at_its_screen_share_at_the_start() -> void:
	# Arrange: scroll 0.02, camera centre 4000 px into the level.
	var s := 0.02
	var cam := 4000.0
	# Act
	var lx := Backdrop.moon_layer_x(0.75, cam, s)
	# Assert: drawn x = layer x + (cam − 960)·(1 − s); 3/4 of the 1280 px view.
	var drawn := lx + (cam - Backdrop.HALF_VIEW.x) * (1.0 - s)
	assert_float(drawn - cam).is_equal_approx((0.75 - 0.5) * Backdrop.VIEW_W, 0.001)

func test_moon_drifts_slowly_over_a_long_level() -> void:
	var s := 0.02
	var lx := Backdrop.moon_layer_x(0.7, 960.0, s)
	# 20000 px further the moon has moved less than half a view to the left.
	var cam := 20960.0
	var rel := lx + (cam - Backdrop.HALF_VIEW.x) * (1.0 - s) - cam
	assert_float(rel).is_greater(-0.5 * Backdrop.VIEW_W)

func test_every_location_has_one_moon_layer_with_its_image() -> void:
	var vis: Dictionary = Tune.table("visuals")
	for st in STYLES:
		var moons := (vis[st].layers as Array).filter(func(l: Dictionary) -> bool: return String(l.get("kind", "")) == "moon")
		assert_int(moons.size()).override_failure_message(st + ": one moon layer").is_equal(1)
		assert_bool(ResourceLoader.exists(String(moons[0].tex))).override_failure_message(st + ": moon image").is_true()

func test_layer_grade_lays_the_layer_over_the_look() -> void:
	# Arrange
	VisualLook.use("moon")
	var spec := { "grade_moon": { "bright": 2.4, "tint": [1.5, 1.5, 0.9] } }
	# Act
	var g := Backdrop.layer_grade(spec)
	# Assert: the layer's own keys win, the look's others stay.
	assert_float(float(g.bright)).is_equal(2.4)
	assert_array(g.tint).is_equal([1.5, 1.5, 0.9])
	assert_float(float(g.sat)).is_equal(1.2)

func test_layer_grade_ignores_the_look_row_when_no_look() -> void:
	VisualLook.use("")
	var g := Backdrop.layer_grade({ "grade_moon": { "bright": 2.4 } })
	assert_float(float(g.get("bright", 1.0))).is_not_equal(2.4)

func test_surface_grounds_counts_an_open_sky_room_below_band_zero() -> void:
	# Arrange: an open-topped room the generator flagged "sky" in band 1.
	var level := { "rooms": [
		{ "x": 0, "y": 0, "w": 1, "h": 1, "band": 0, "i": 0 },
		{ "x": 1, "y": 1, "w": 1, "h": 1, "band": 1, "i": 1, "sky": true, "sky_rows": 4 },
		{ "x": 2, "y": 1, "w": 1, "h": 1, "band": 1, "i": 2 },
	] }
	# Act
	var g := LevelBackdrop.surface_grounds(level, [], 16, 9, 40.0)
	# Assert: band 0 and the sky room, not the closed band 1 room.
	assert_int(g.size()).is_equal(2)
	assert_float(float(g[1].x0)).is_equal(640.0)

## Time of day: the moon layer shows the moon, the sun or nothing.

func test_sky_body_spec_moon_keeps_the_layer() -> void:
	# Arrange
	var spec := {"kind": "moon", "tex": "m.webp", "x": 0.7, "size": 150}
	# Act
	var out := Backdrop.sky_body_spec(spec, "moon", {"tex": "s.webp"})
	# Assert
	assert_dict(out).is_equal(spec)

func test_sky_body_spec_none_is_empty() -> void:
	assert_dict(Backdrop.sky_body_spec({"tex": "m.webp"}, "none", {"tex": "s.webp"})).is_empty()

func test_sky_body_spec_sun_takes_defaults_moon_place_and_own_overrides() -> void:
	# Arrange
	var spec := {"kind": "moon", "tex": "m.webp", "x": 0.3, "y": -400, "scale": 0.02, "size": 150, "glow": "#aaaaff", "sun": {"size": 90}}
	var sun := {"_note": "n", "tex": "s.webp", "size": 110, "glow": "#fff0c0"}
	# Act
	var out := Backdrop.sky_body_spec(spec, "sun", sun)
	# Assert
	assert_str(String(out.tex)).is_equal("s.webp")
	assert_str(String(out.glow)).is_equal("#fff0c0")
	assert_float(float(out.x)).is_equal(0.3)
	assert_float(float(out.scale)).is_equal(0.02)
	assert_float(float(out.y)).is_equal(-400.0)
	assert_int(int(out.size)).is_equal(90)
	assert_bool(out.has("_note")).is_false()
