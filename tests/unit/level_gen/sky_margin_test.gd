## LR-5: over a room under the open sky the camera may rise one module above
## the room frame, so the moon sky is not cut off; cave rooms keep the frame.
extends GdUnitTestSuite

func test_sky_room_lets_the_camera_rise_one_module() -> void:
	assert_float(LevelFlow.sky_margin({ "sky": true }, 1.0, 9, 40.0)).is_equal(360.0)
	assert_float(LevelFlow.sky_margin({ "sky": false }, 1.0, 9, 40.0)).is_equal(0.0)
	assert_float(LevelFlow.sky_margin({}, 1.0, 9, 40.0)).is_equal(0.0)
