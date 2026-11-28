## Parry shock wave life (fix-plan P2-6): PostFx.wave_k.
extends GdUnitTestSuite

func test_wave_k_starts_at_zero() -> void:
	assert_float(PostFx.wave_k(0.4, 0.4)).is_equal_approx(0.0, 0.0001)

func test_wave_k_halfway_is_half() -> void:
	assert_float(PostFx.wave_k(0.2, 0.4)).is_equal_approx(0.5, 0.0001)

func test_wave_k_finished_is_off() -> void:
	assert_float(PostFx.wave_k(0.0, 0.4)).is_equal(-1.0)
	assert_float(PostFx.wave_k(-0.1, 0.4)).is_equal(-1.0)

func test_wave_k_zero_duration_is_off() -> void:
	assert_float(PostFx.wave_k(0.3, 0.0)).is_equal(-1.0)
