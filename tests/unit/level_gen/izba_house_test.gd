## LR-9 izba: houses found in the level grid, the facade fit and its fade.
extends GdUnitTestSuite

const GRID: Array[String] = [
	"..........",
	"...rrrr...",
	"..rrrrrr..",
	".dhhhhhhd.",
	".dh==hhhd.",
	"##########",
]

func test_regions_finds_house_and_roof() -> void:
	# Arrange
	var g := PackedStringArray(GRID)
	# Act
	var regs := IzbaHouse.regions(g)
	# Assert
	assert_int(regs.size()).is_equal(1)
	assert_object(regs[0].house).is_equal(Rect2i(1, 3, 8, 2))
	assert_object(regs[0].roof).is_equal(Rect2i(2, 1, 6, 2))

func test_regions_two_houses_apart() -> void:
	var g := PackedStringArray(["dhd...dhhd", "##########"])
	var regs := IzbaHouse.regions(g)
	assert_int(regs.size()).is_equal(2)
	assert_object(regs[1].roof).is_equal(Rect2i())

func test_fit_rect_keeps_bottom_and_width() -> void:
	# a wide box: the art keeps at most 1.25 of skew, grows up from the floor
	var r := IzbaHouse.fit_rect(Vector2(900, 600), Rect2(0, 0, 900, 300))
	assert_float(r.size.x).is_equal(900.0)
	assert_float(r.end.y).is_equal(300.0)
	assert_float(r.size.y).is_equal_approx(480.0, 0.01)

func test_step_alpha_fades_in_fade_time() -> void:
	# 0.3 s inside takes the facade from 1 to inside_alpha, and back out
	var a := 1.0
	for i in 3:
		a = IzbaHouse.step_alpha(a, true, 0.1, 0.3, 0.12)
	assert_float(a).is_equal_approx(0.12, 0.001)
	a = IzbaHouse.step_alpha(a, false, 0.15, 0.3, 0.12)
	assert_float(a).is_equal_approx(0.56, 0.001)

func test_every_library_house_has_a_facade_art() -> void:
	var d := IzbaHouse.load_data()
	var look: Dictionary = d.get("look", {})
	for loc: String in ["swamp", "forest", "frost", "bridge", "koschei"]:
		for t: Dictionary in LevelGen.library(loc).get("templates", []):
			var regs := IzbaHouse.regions(t.grid)
			if regs.is_empty():
				continue
			var key := String((look.loc_art as Dictionary).get(String(t.id).get_slice("_", 0), ""))
			assert_bool(d.has(key) and ResourceLoader.exists(String(d[key].tex))).override_failure_message(
				"%s: no facade art" % t.id).is_true()

func test_is_inside_counts_feet_on_the_house_floor() -> void:
	# Arrange: the hero's feet stand on the floor row right under the h box
	var h: IzbaHouse = auto_free(IzbaHouse.new())
	h.house = Rect2i(1, 3, 8, 2)
	h.cell = 40.0
	# Act / Assert
	assert_bool(h.is_inside(Vector2(200, 200))).is_true()
	assert_bool(h.is_inside(Vector2(20, 200))).is_false()
