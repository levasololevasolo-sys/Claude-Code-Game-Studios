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
