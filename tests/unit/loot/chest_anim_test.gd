## Chest open animation timing (design/gdd/loot-and-chests.md §3.2).
extends GdUnitTestSuite

func test_shake_only_while_shaking() -> void:
	var a: Dictionary = Tune.table("loot").chest_anim
	assert_vector(Vector2(Chest.shake_at(-1.0, a).x, Chest.shake_at(-1.0, a).z)).is_equal(Vector2.ZERO)
	assert_vector(Vector2(Chest.shake_at(float(a.shake_t) + 0.01, a).x, 0)).is_equal(Vector2.ZERO)
	var mx := 0.0
	for i in 30:
		mx = maxf(mx, absf(Chest.shake_at(float(a.shake_t) * i / 30.0, a).z))
	assert_float(mx).is_greater(1.0)

func test_weapon_pop_lands_on_its_spot() -> void:
	assert_vector(WeaponDrop.pop_offset(0.0, Vector2(-46, 0), 70.0, 0.55)).is_equal(Vector2(-46, 0))
	assert_vector(WeaponDrop.pop_offset(0.55, Vector2(-46, 0), 70.0, 0.55)).is_equal(Vector2.ZERO)
	assert_float(WeaponDrop.pop_offset(0.275, Vector2(-46, 0), 70.0, 0.55).y).is_equal_approx(-70.0, 0.01)

const ANIM := { "shake_t": 0.5, "rattle_from": 0.4, "frame3_t": 0.07, "frame4_t": 0.6 }

func test_frame_at_closed_before_open_first_frame() -> void:
	assert_int(Chest.frame_at(-1.0, ANIM)).is_equal(0)
	assert_int(Chest.frame_at(0.1, ANIM)).is_equal(0)

func test_frame_at_late_shake_rattles_lid() -> void:
	var seen := {}
	for i in 30:
		seen[Chest.frame_at(0.2 + 0.3 * i / 30.0, ANIM)] = true
	assert_bool(seen.has(1)).is_true()
	assert_bool(seen.has(2) or seen.has(3) or seen.has(4)).is_false()

func test_frame_at_after_pop_goes_45_then_back_then_open() -> void:
	assert_int(Chest.frame_at(0.52, ANIM)).is_equal(2)
	assert_int(Chest.frame_at(0.6, ANIM)).is_equal(3)
	assert_int(Chest.frame_at(1.3, ANIM)).is_equal(4)
