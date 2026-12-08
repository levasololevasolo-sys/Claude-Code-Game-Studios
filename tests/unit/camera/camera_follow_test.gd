## CameraFollow math (owner 2026-11-30: the camera follows the hero on both
## axes; room bounds never hold the hero at the frame edge).
extends GdUnitTestSuite

const VIEW := Vector2(1280, 720)
const CFG := { "rise": 120.0, "look_ahead": 140.0, "look_time": 0.4, "fall_lead": 160.0, "fall_speed": 600.0,
	"fall_lead_time": 0.25, "dead_x": 40.0, "dead_up": 80.0, "dead_down": 40.0, "rate_x": 6.0, "rate_y": 6.0,
	"rate_fall": 14.0, "lag_comp": 1.0, "pad_x": 260.0, "pad_top": 220.0, "pad_bottom": 150.0, "bound_slack": 120.0, "snap_dist": 400.0 }
const DT := 1.0 / 60.0

func _frac(c: Vector2, hero: Vector2) -> Vector2:
	return (hero - (c - VIEW / 2.0)) / VIEW

func test_ease_k_is_frame_rate_independent() -> void:
	var one := CameraFollow.ease_k(0.1, 6.0)
	var two := 1.0 - pow(1.0 - CameraFollow.ease_k(0.05, 6.0), 2.0)
	assert_float(one).is_equal_approx(two, 0.0001)
	assert_float(CameraFollow.ease_k(0.0, 6.0)).is_equal(0.0)

func test_dead_zone_holds_inside_and_drags_outside() -> void:
	var c := Vector2(100, 100)
	assert_that(CameraFollow.dead_zone(c, Vector2(130, 60), Vector2(40, 80), 40.0)).is_equal(c)
	assert_that(CameraFollow.dead_zone(c, Vector2(200, 100), Vector2(40, 80), 40.0)).is_equal(Vector2(160, 100))
	assert_that(CameraFollow.dead_zone(c, Vector2(100, 200), Vector2(40, 80), 40.0)).is_equal(Vector2(100, 160))
	assert_that(CameraFollow.dead_zone(c, Vector2(100, 0), Vector2(40, 80), 40.0)).is_equal(Vector2(100, 80))

func test_big_room_bounds_clamp_the_centre() -> void:
	var r := Rect2(1000, 500, 3000, 1600)
	assert_that(CameraFollow.clamp_to_bounds(Vector2(0, 0), r, VIEW)).is_equal(Vector2(1640, 860))
	assert_that(CameraFollow.clamp_to_bounds(Vector2(9000, 9000), r, VIEW)).is_equal(Vector2(3360, 1740))

func test_small_room_is_centred_on_that_axis() -> void:
	var short := Rect2(0, 1000, 2600, 400)
	assert_float(CameraFollow.clamp_to_bounds(Vector2(900, 0), short, VIEW).y).is_equal(1200.0)
	var shaft := Rect2(500, 0, 600, 3000)
	assert_float(CameraFollow.clamp_to_bounds(Vector2(0, 900), shaft, VIEW).x).is_equal(800.0)
	assert_that(CameraFollow.clamp_to_bounds(Vector2(5, 6), Rect2(), VIEW)).is_equal(Vector2(5, 6))

func test_frame_guard_beats_a_stale_centre() -> void:
	var hero := Vector2(0, 1000)
	var c := CameraFollow.keep_in_frame(Vector2(0, 0), hero, VIEW, Vector2(260, 220), 150.0)
	assert_float(_frac(c, hero).y).is_equal_approx(1.0 - 150.0 / 720.0, 0.0001)
	c = CameraFollow.keep_in_frame(Vector2(0, 2000), hero, VIEW, Vector2(260, 220), 150.0)
	assert_float(_frac(c, hero).y).is_equal_approx(220.0 / 720.0, 0.0001)
	c = CameraFollow.keep_in_frame(Vector2(-3000, 1000), hero, VIEW, Vector2(260, 220), 150.0)
	assert_float(_frac(c, hero).x).is_equal_approx(1.0 - 260.0 / 1280.0, 0.0001)

func test_first_step_snaps_hero_below_centre() -> void:
	var f := CameraFollow.new(CFG)
	var c := f.step(Vector2(500, 800), Vector2.ZERO, 1, VIEW, DT)
	assert_that(c).is_equal(Vector2(640, 680))

func test_falling_hero_never_leaves_the_bottom_band() -> void:
	var f := CameraFollow.new(CFG)
	var hero := Vector2(0, 0)
	f.step(hero, Vector2.ZERO, 1, VIEW, DT)
	for i in 240:  # 4 s at max_fall 1100 px/s
		hero.y += 1100.0 * DT
		var c := f.step(hero, Vector2(0, 1100), 1, VIEW, DT)
		assert_float(_frac(c, hero).y).is_less_equal(1.0 - 150.0 / 720.0 + 0.0001)
	# The fall lead puts the hero above centre + rise while falling fast.
	assert_float(_frac(f.center, hero).y).is_less(0.6)

func test_room_bounds_do_not_hold_the_hero_at_the_edge() -> void:
	var f := CameraFollow.new(CFG)
	f.bounds = Rect2(0, 0, 2000, 720)  # a stale room: the hero has left it downward
	var hero := Vector2(1000, 600)
	f.step(hero, Vector2.ZERO, 1, VIEW, DT)
	for i in 60:
		hero.y += 20.0
		f.step(hero, Vector2(0, 1200), 1, VIEW, DT)
	assert_float(_frac(f.center, hero).y).is_less_equal(1.0 - 150.0 / 720.0 + 0.0001)

func test_running_leads_in_the_facing_direction() -> void:
	var f := CameraFollow.new(CFG)
	var hero := Vector2(0, 500)
	f.step(hero, Vector2.ZERO, 1, VIEW, DT)
	for i in 180:
		hero.x += 360.0 * DT
		f.step(hero, Vector2(360, 0), 1, VIEW, DT)
	assert_float(f.center.x - hero.x).is_greater(60.0)
	for i in 180:
		hero.x -= 360.0 * DT
		f.step(hero, Vector2(-360, 0), -1, VIEW, DT)
	assert_float(f.center.x - hero.x).is_less(-60.0)

func test_teleport_snaps() -> void:
	var f := CameraFollow.new(CFG)
	f.step(Vector2.ZERO, Vector2.ZERO, 1, VIEW, DT)
	var c := f.step(Vector2(5000, 3000), Vector2.ZERO, 1, VIEW, DT)
	assert_that(c).is_equal(Vector2(5140, 2880))

func test_dead_k_halves_the_vertical_dead_zone() -> void:
	var f := CameraFollow.new(CFG)
	f.dead_k = 0.5
	f.step(Vector2(0, 0), Vector2.ZERO, 1, VIEW, DT)
	for i in 300:
		f.step(Vector2(0, 100), Vector2.ZERO, 1, VIEW, DT)
	# focus y = 100 - 120 = -20; settles dead_down * 0.5 = 20 above it.
	assert_float(f.center.y).is_equal_approx(-40.0, 0.5)

## Hall exactly the view height (Водяной, room 25 of level seed 304389271:
## room 5400..6120): the floor and the hero stay in frame, the view keeps
## within the room plus bound_slack.
func _settle_in(room: Rect2, hero: Vector2) -> CameraFollow:
	var f := CameraFollow.new(CFG)
	f.bounds = room
	f.step(hero, Vector2.ZERO, 1, VIEW, DT)
	for i in 300:
		f.step(hero, Vector2.ZERO, 1, VIEW, DT)
	return f

func test_hall_exactly_view_high_frames_the_floor() -> void:
	var room := Rect2(4000, 5400, 2560, 720)
	var hero := Vector2(5000, 6120 - 40)  # feet on the bottom cell row
	var f := _settle_in(room, hero)
	var top := f.center.y - VIEW.y / 2.0
	var bottom := f.center.y + VIEW.y / 2.0
	assert_float(bottom).is_greater_equal(6120.0)  # the floor row is in frame
	assert_float(bottom).is_less_equal(6120.0 + 120.0)
	assert_float(top).is_greater_equal(5400.0 - 120.0)
	assert_float(_frac(f.center, hero).y).is_less_equal(1.0 - 150.0 / 720.0 + 0.0001)

func test_tall_room_floor_hero_clear_of_the_bottom_edge() -> void:
	var room := Rect2(0, 0, 2000, 2400)
	var hero := Vector2(1000, 2400 - 40)
	var f := _settle_in(room, hero)
	assert_float(f.center.y + VIEW.y / 2.0).is_less_equal(2400.0 + 120.0)
	assert_float(_frac(f.center, hero).y).is_less_equal(1.0 - 150.0 / 720.0 + 0.0001)
	# Up in the same room the view does not leave the room top.
	var up := _settle_in(room, Vector2(1000, 100))
	assert_float(up.center.y - VIEW.y / 2.0).is_greater_equal(-120.0)

func test_look_ahead_is_clamped_at_a_room_wall() -> void:
	var room := Rect2(0, 0, 3000, 1000)
	var f := _settle_in(room, Vector2(2950, 900))
	assert_float(f.center.x + VIEW.x / 2.0).is_less_equal(3000.0 + 120.0)

## Owner 2026-12-02 («камера там прыгает страшно»): walking from a narrow room
## (smaller than the view, so the view is centred on it) into the next one, the
## new room's bounds ease in: the view never moves more than a few px a frame
## beyond the hero's own 6 px. Before, rule 6 snapped it onto the next room.
func test_room_change_eases_the_view_without_a_jump() -> void:
	var a := Rect2(0, 0, 640, 360).grow_individual(120, 0, 120, 0)
	var b := Rect2(640, 0, 640, 360).grow_individual(120, 0, 120, 0)
	var hero := Vector2(400, 320)
	var cam := _settle_in(a, hero)
	var prev := cam.center
	var worst := 0.0
	for f in 120:
		hero.x += 6.0
		if hero.x >= 640.0:
			cam.bounds = b
		var c := cam.step(hero, Vector2(360, 0), 1, VIEW, DT)
		worst = maxf(worst, (c - prev).length() - 6.0)
		prev = c
	assert_float(worst).is_less(30.0)

func test_ease_rect_moves_part_way_and_lands_on_the_target() -> void:
	var a := Rect2(0, 0, 100, 100)
	var b := Rect2(100, 0, 100, 100)
	assert_that(CameraFollow.ease_rect(a, b, 0.5)).is_equal(Rect2(50, 0, 100, 100))
	assert_that(CameraFollow.ease_rect(a, b, 1.0)).is_equal(b)
	assert_that(CameraFollow.ease_rect(Rect2(), b, 0.1)).is_equal(b)
	assert_that(CameraFollow.ease_rect(a, Rect2(), 0.1)).is_equal(Rect2())
