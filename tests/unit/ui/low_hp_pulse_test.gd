## Low health pulse (hud.md §2) and the killing-blow words of the run summary.
extends GdUnitTestSuite

const BELOW := 0.3

func test_low_hp_k_zero_at_or_above_threshold() -> void:
	assert_float(Vfx.low_hp_k(30.0, 100.0, BELOW)).is_equal(0.0)
	assert_float(Vfx.low_hp_k(100.0, 100.0, BELOW)).is_equal(0.0)

func test_low_hp_k_rises_toward_zero_health() -> void:
	var near := Vfx.low_hp_k(29.0, 100.0, BELOW)
	var low := Vfx.low_hp_k(5.0, 100.0, BELOW)
	assert_float(near).is_greater(0.0)
	assert_float(low).is_greater(near)
	assert_float(Vfx.low_hp_k(0.0, 100.0, BELOW)).is_equal_approx(1.0, 0.001)

func test_blow_text_names_kind_and_damage() -> void:
	var h := Hit.new()
	h.kind = Hit.Kind.PROJECTILE
	h.dmg = 13.2
	assert_str(RunDirector.blow_text(h)).is_equal("выстрел, 14 урона")
	assert_str(RunDirector.blow_text(null)).is_equal("")
