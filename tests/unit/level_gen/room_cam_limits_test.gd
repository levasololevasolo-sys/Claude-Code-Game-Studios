## Review r2 D2: the camera stays inside the current room of a graph level.
extends GdUnitTestSuite

const VIEW := Vector2(1280, 720)

func test_big_room_limits_are_the_room() -> void:
	var r := Rect2(1000, 500, 3000, 1600)
	assert_that(LevelFlow.cam_limits(r, VIEW)).is_equal(Rect2i(1000, 500, 3000, 1600))

func test_short_room_is_centred_vertically() -> void:
	var r := Rect2(0, 1000, 2600, 400)
	var lim := LevelFlow.cam_limits(r, VIEW)
	assert_int(lim.size.y).is_equal(720)
	assert_int(lim.position.y + lim.size.y / 2).is_equal(1200)
	assert_int(lim.position.x).is_equal(0)

func test_narrow_shaft_is_centred_horizontally() -> void:
	var r := Rect2(500, 0, 600, 3000)
	var lim := LevelFlow.cam_limits(r, VIEW)
	assert_int(lim.size.x).is_equal(1280)
	assert_int(lim.position.x + lim.size.x / 2).is_equal(800)

## LR-5: over a room under the open sky the camera may rise one module row.
func test_sky_room_lets_the_camera_rise_one_module() -> void:
	assert_float(LevelFlow.sky_margin({ "sky": true }, 1.0, 9, 40.0)).is_equal(360.0)
	assert_float(LevelFlow.sky_margin({ "sky": false }, 1.0, 9, 40.0)).is_equal(0.0)
	assert_float(LevelFlow.sky_margin({}, 1.0, 9, 40.0)).is_equal(0.0)
