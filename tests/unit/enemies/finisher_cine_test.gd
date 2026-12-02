## FinisherCine pure rules (src/enemies/finisher_cine.gd): the slow wind-up,
## the camera push, the blow's flash, the boss's recoil and the dissolve.
extends GdUnitTestSuite

const STRIKES: Array[float] = [1.3, 2.0, 2.7]

func test_warp_slow_only_in_windup_before_each_blow() -> void:
	# Act / Assert
	assert_float(FinisherCine.warp(0.5, STRIKES, 0.45, 0.3)).is_equal(1.0)
	assert_float(FinisherCine.warp(1.0, STRIKES, 0.45, 0.3)).is_equal(0.3)
	assert_float(FinisherCine.warp(1.3, STRIKES, 0.45, 0.3)).is_equal(1.0)
	assert_float(FinisherCine.warp(2.5, STRIKES, 0.45, 0.3)).is_equal(0.3)

func test_strike_times_sorted_strike_beats_only() -> void:
	var t := FinisherCine.strike_times({ "prop": 0.4, "strike3": 2.7, "strike": 1.3, "burst": 2.9, "strike2": 2.0 })
	assert_array(t).is_equal([1.3, 2.0, 2.7])

func test_push_k_rises_over_windup_holds_then_eases_back() -> void:
	assert_float(FinisherCine.push_k(0.5, 1.3, 0.45, 2.0, 0.5, 1.0)).is_equal(0.0)
	assert_float(FinisherCine.push_k(1.3, 1.3, 0.45, 2.0, 0.5, 1.0)).is_equal(1.0)
	assert_float(FinisherCine.push_k(2.4, 1.3, 0.45, 2.0, 0.5, 1.0)).is_equal(1.0)
	assert_float(FinisherCine.push_k(3.6, 1.3, 0.45, 2.0, 0.5, 1.0)).is_equal(0.0)

func test_zoom_reaches_strike_zoom_at_full_push() -> void:
	var z := FinisherCine.zoom(1.45, 1.45, 2.3, 1.0, 9.0, 0.1)
	assert_float(z).is_equal_approx(2.3, 0.001)

func test_zoom_punch_right_after_blow() -> void:
	var z := FinisherCine.zoom(1.45, 1.45, 2.3, 1.0, 0.0, 0.1)
	assert_float(z).is_equal_approx(2.3 * 1.1, 0.001)

func test_flash_at_white_core_then_colour() -> void:
	var at0 := FinisherCine.flash_at(0.0, 0.05, 0.3, 0.6)
	var at1 := FinisherCine.flash_at(0.1, 0.05, 0.3, 0.6)
	assert_float(at0.x).is_equal_approx(0.6, 0.001)
	assert_float(at1.x).is_equal(0.0)
	assert_float(at1.y).is_greater(0.0)
	assert_float(FinisherCine.flash_at(0.4, 0.05, 0.3, 0.6).y).is_equal(0.0)

func test_recoil_leans_then_settles() -> void:
	var early := FinisherCine.recoil(0.06, 0.55)
	var late := FinisherCine.recoil(0.6, 0.55)
	assert_float(early.x).is_greater(0.7)
	assert_float(early.z).is_greater(0.0)
	assert_vector(late).is_equal(Vector3.ZERO)

func test_dissolve_k_zero_before_burst_one_after_time() -> void:
	assert_float(FinisherCine.dissolve_k(1.9, 2.0, 1.3)).is_equal(0.0)
	assert_float(FinisherCine.dissolve_k(3.3, 2.0, 1.3)).is_equal(1.0)

func test_val_boss_cine_over_defaults() -> void:
	# Arrange: the row as BossFinisher.row_for builds it
	var tbl := { "defaults": { "cine": { "pre": 0.45, "edge": "#ffffff" } }, "likho": { "cine": { "edge": "#ff8a3d" } } }
	var row := BossFinisher.row_for(tbl, "likho")
	# Assert: own key wins, a missing one comes from the defaults
	assert_str(String(FinisherCine.val(row, "edge", ""))).is_equal("#ff8a3d")
	assert_float(float(FinisherCine.val(row, "pre", 0.0))).is_equal(0.45)
	assert_float(float(FinisherCine.val(row, "slow", 0.3))).is_equal(0.3)

func test_every_boss_row_scene_fits_short_length() -> void:
	# Every finisher's scene clock ends 2..5 s after the start (the slow
	# wind-up and the freeze-frame add about 1.5 s of real time).
	var tbl := Tune.table("finishers")
	for id: String in tbl:
		if id.begins_with("_") or id == "defaults":
			continue
		var b: Dictionary = (tbl[id] as Dictionary).get("beats", {})
		assert_float(float(b.get("end", 0.0))).is_between(2.0, 5.0)
		assert_float(float(b.get("end", 0.0)) - float(b.get("burst", 0.0))).is_greater_equal(1.4)

func test_dissolve_shader_uses_colour_once_keeps_boss_brightness() -> void:
	# Arrange: in a Godot 4 canvas_item fragment COLOR is already the texture
	# times the modulate; sampling TEXTURE again squares it (the boss went dark
	# on the blow, film 2026-12-01).
	var code := FinisherCine.DISSOLVE_CODE
	# Act
	var resampled := code.contains("texture(TEXTURE")
	# Assert
	assert_bool(resampled).is_false()
	assert_bool(code.contains("vec4 c = COLOR;")).is_true()
