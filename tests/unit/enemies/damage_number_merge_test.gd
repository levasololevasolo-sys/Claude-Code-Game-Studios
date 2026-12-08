## Review P1-2: hits on one target within 0.25 s read as one number.
extends GdUnitTestSuite

func test_fast_hits_merge_into_one_number() -> void:
	var nums: Array[Dictionary] = []
	Enemy.merge_number(nums, 10, 1.0, 0.25, 0.0)
	nums[0].t = 0.9  # 0.1 s later
	Enemy.merge_number(nums, 7, 1.0, 0.25, 0.0)
	assert_int(nums.size()).is_equal(1)
	assert_int(int(nums[0].v)).is_equal(17)
	assert_float(float(nums[0].t)).is_equal(1.0)

func test_slow_hits_stay_apart() -> void:
	var nums: Array[Dictionary] = []
	Enemy.merge_number(nums, 10, 1.0, 0.25, 0.0)
	nums[0].t = 0.6  # 0.4 s later
	Enemy.merge_number(nums, 7, 1.0, 0.25, 0.0)
	assert_int(nums.size()).is_equal(2)

func test_windup_tint_warm_then_white_blink() -> void:
	assert_object(DrawnEnemyVisual.windup_tint(false, true, 0.4, 0.15)).is_equal(DrawnEnemyVisual.WINDUP_TINT)
	assert_object(DrawnEnemyVisual.windup_tint(false, true, 0.1, 0.15)).is_equal(Color(2.4, 2.3, 2.2))
	assert_object(DrawnEnemyVisual.windup_tint(false, false, 0.1, 0.15)).is_equal(Color.WHITE)
