## А-3 lite / А-2b: EnemyFeel size band and hit reaction curve.
extends GdUnitTestSuite

const HERO_H: float = 100.0

func _table() -> Dictionary:
	return { "hero_h": HERO_H, "lo": 0.8, "hi": 1.2, "w_k": 0.75, "min_scale": 0.75, "max_scale": 1.5,
		"kinds": { "small": { "vis_h": 60.0, "vis_w": 30.0 }, "tall": { "vis_h": 150.0, "vis_w": 40.0 },
			"fixed": { "scale": 1.1, "vis_h": 10.0, "vis_w": 10.0 } } }

func test_scale_for_small_kind_grows_to_the_band_floor() -> void:
	var s := EnemyFeel.scale_for(60.0, 30.0, HERO_H, 0.8, 1.2, 0.75, 0.75, 1.5)
	assert_float(60.0 * s).is_equal_approx(80.0, 0.001)

func test_scale_for_tall_kind_shrinks_to_the_band_top() -> void:
	var s := EnemyFeel.scale_for(150.0, 40.0, HERO_H, 0.8, 1.2, 0.75, 0.75, 1.5)
	assert_float(150.0 * s).is_equal_approx(120.0, 0.001)

func test_scale_for_kind_inside_the_band_is_unchanged() -> void:
	assert_float(EnemyFeel.scale_for(100.0, 40.0, HERO_H, 0.8, 1.2, 0.75, 0.75, 1.5)).is_equal_approx(1.0, 0.0001)

func test_scale_for_is_clamped_by_max_scale() -> void:
	assert_float(EnemyFeel.scale_for(20.0, 20.0, HERO_H, 0.8, 1.2, 0.75, 0.75, 1.5)).is_equal_approx(1.5, 0.0001)

func test_scale_for_long_low_body_counts_its_width() -> void:
	# 40 tall but 120 long: measure = 90, inside the band.
	assert_float(EnemyFeel.scale_for(40.0, 120.0, HERO_H, 0.8, 1.2, 0.75, 0.75, 1.5)).is_equal_approx(1.0, 0.0001)

func test_kind_scale_reads_rows_and_overrides() -> void:
	var t := _table()
	assert_float(EnemyFeel.kind_scale(t, "small") * 60.0).is_equal_approx(80.0, 0.001)
	assert_float(EnemyFeel.kind_scale(t, "fixed")).is_equal_approx(1.1, 0.0001)

func test_kind_scale_reskin_uses_its_base_and_unknown_is_one() -> void:
	var t := _table()
	assert_float(EnemyFeel.kind_scale(t, "skin", "tall")).is_equal_approx(EnemyFeel.kind_scale(t, "tall"), 0.0001)
	assert_float(EnemyFeel.kind_scale(t, "nobody")).is_equal(1.0)

func test_hit_react_squashes_at_the_hit() -> void:
	var r := EnemyFeel.hit_react(0.0, 0.2, 0.2, 10.0)
	assert_float(r.y).is_equal_approx(0.8, 0.0001)
	assert_float(r.x).is_greater(1.0)
	assert_float(r.z).is_equal_approx(0.0, 0.0001)

func test_hit_react_recoil_peaks_at_a_quarter() -> void:
	assert_float(EnemyFeel.hit_react(0.05, 0.2, 0.2, 10.0).z).is_equal_approx(10.0, 0.001)

func test_hit_react_is_identity_outside_the_reaction() -> void:
	assert_vector(EnemyFeel.hit_react(0.2, 0.2, 0.2, 10.0)).is_equal(Vector3(1, 1, 0))
	assert_vector(EnemyFeel.hit_react(-0.1, 0.2, 0.2, 10.0)).is_equal(Vector3(1, 1, 0))
	assert_vector(EnemyFeel.hit_react(0.1, 0.0, 0.2, 10.0)).is_equal(Vector3(1, 1, 0))
