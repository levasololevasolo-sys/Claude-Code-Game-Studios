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

func test_at_door_needs_the_hero_on_the_floor_by_the_drawn_door() -> void:
	# Arrange: house box x 1..8, rows 3..4 (cell 40), the door drawn at x 200
	var box := Rect2i(1, 3, 8, 2)
	# Act / Assert: feet on the floor under the door; a step aside; the roof
	assert_bool(IzbaHouse.at_door(box, 200.0, Vector2(210, 200), 40.0)).is_true()
	assert_bool(IzbaHouse.at_door(box, 200.0, Vector2(120, 200), 40.0)).is_false()
	assert_bool(IzbaHouse.at_door(box, 200.0, Vector2(200, 80), 40.0)).is_false()

func test_regions_lists_the_door_columns() -> void:
	var regs := IzbaHouse.regions(PackedStringArray(GRID))
	assert_array(regs[0].doors).is_equal([1, 8])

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

func test_fork_idols_differ_inside_a_level() -> void:
	# Arrange / Act: three forks of a level of seed 7
	var got := {}
	for fi in 3:
		got[ForkIdols.kind_for(fi, 7)] = true
	# Assert: three different idols
	assert_int(got.size()).is_equal(3)

## LR-9: a chest by the door moves aside so its «E — открыть» does not sit on
## «E — войти»; to its own side first, the other side when that one is blocked.
func test_chest_at_the_door_moves_clear_of_it() -> void:
	# Arrange: door at 780, house floor 560..1000, chests need 160 px
	var free_all := func(_x: float) -> bool: return true
	var left_blocked := func(x: float) -> bool: return x > 780.0
	# Act / Assert
	assert_float(IzbaHouse.clear_of_door(770.0, 780.0, 560.0, 1000.0, 160.0, free_all)).is_equal(620.0)
	assert_float(IzbaHouse.clear_of_door(790.0, 780.0, 560.0, 1000.0, 160.0, free_all)).is_equal(940.0)
	assert_float(IzbaHouse.clear_of_door(770.0, 780.0, 560.0, 1000.0, 160.0, left_blocked)).is_equal(940.0)
	# far enough already: stays
	assert_float(IzbaHouse.clear_of_door(600.0, 780.0, 560.0, 1000.0, 160.0, free_all)).is_equal(600.0)
	# nowhere to go inside the house: stays
	assert_float(IzbaHouse.clear_of_door(780.0, 780.0, 700.0, 860.0, 160.0, free_all)).is_equal(780.0)
