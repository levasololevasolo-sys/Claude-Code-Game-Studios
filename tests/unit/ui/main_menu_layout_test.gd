## Main menu layout (build check 2026-12-02, b77e462b): the control hint at the
## bottom lay over «Выйти» when the list was long. MainMenu.layout_y keeps the
## hint under the last button and on screen.
extends GdUnitTestSuite

const HINT_H: float = 30.0

func test_short_list_keeps_its_usual_top() -> void:
	var ys := MainMenu.layout_y(300.0, HINT_H)
	assert_float(ys.x).is_equal(MainMenu.BOX_TOP)
	assert_float(ys.y).is_equal(MainMenu.BOX_TOP + 300.0 + MainMenu.HINT_GAP)

func test_hint_never_overlaps_the_last_button() -> void:
	for h in [300.0, 496.0, 560.0, 620.0, 700.0]:
		var ys := MainMenu.layout_y(h, HINT_H)
		assert_bool(ys.y >= ys.x + h + MainMenu.HINT_GAP - 0.01).is_true()

func test_long_list_moves_up_and_the_hint_stays_on_screen() -> void:
	# the full main page: Продолжить + its line, Нить дня, Новая игра, Загрузить, Настройки, Выйти
	var ys := MainMenu.layout_y(560.0, HINT_H)
	assert_float(ys.x).is_less(MainMenu.BOX_TOP)
	assert_float(ys.y + HINT_H).is_less_equal(MainMenu.HINT_BOTTOM)

func test_list_never_climbs_over_the_subtitle() -> void:
	var ys := MainMenu.layout_y(900.0, HINT_H)
	assert_float(ys.x).is_equal(MainMenu.BOX_TOP_MIN)
	var titled := MainMenu.layout_y(900.0, HINT_H, MainMenu.BOX_TOP_TITLED)
	assert_float(titled.x).is_equal(MainMenu.BOX_TOP_TITLED)
