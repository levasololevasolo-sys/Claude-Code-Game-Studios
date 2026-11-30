## ТЗ SD-06: the four Горн Сварога god upgrades (Клеймо бога, Закалка в
## стихии, Мехи, Наковальня богов) on the shipped svarog.json and runes.json.
extends GdUnitTestSuite

const GOD_UPS: Array[String] = ["sv_god_brand", "sv_god_quench", "sv_god_bellows", "sv_god_anvil"]

func _with_strike(id: String = "perun_s") -> RunBuild:
	var b := RunBuild.make()
	b.take(id)
	return b

func test_brand_fin_shot_carries_strike_status() -> void:
	# Arrange
	var b := _with_strike()
	var before := b.forge_god_payload("fin_shot", Tune.data)
	b.take_forge("sv_god_brand")
	# Act
	var shot := b.forge_god_payload("fin_shot", Tune.data)
	var charged := b.forge_god_payload("charged", Tune.data)
	var deflect := b.forge_god_payload("deflect", Tune.data)
	# Assert
	assert_dict(before).is_empty()
	assert_int(int(shot.get("shock", 0))).is_equal(1)  # Perun's status at strength 1
	assert_int(int(charged.get("shock", 0))).is_equal(1)
	assert_dict(deflect).is_empty()  # that is Закалка в стихии, with a Dash god

func test_god_ups_hidden_without_strike_god() -> void:
	# Arrange
	var empty := RunBuild.make()
	var held := _with_strike()
	# Act
	var none: Array = empty.forge_pool("blade").any
	var some: Array = held.forge_pool("blade").any
	# Assert
	for id in GOD_UPS:
		assert_bool(none.has(id)).override_failure_message(id).is_false()
	for id in ["sv_god_brand", "sv_god_quench", "sv_god_bellows"]:
		assert_bool(some.has(id)).override_failure_message(id).is_true()
	assert_bool(some.has("sv_god_anvil")).is_false()  # only on the paid third reforge

func test_anvil_caps_level_3_and_only_paid() -> void:
	# Arrange
	var b := _with_strike()
	# Act
	var free_pool: Array = b.forge_pool("blade").any
	var paid_pool: Array = b.forge_pool("blade", true).any
	b.take_forge("sv_god_anvil")
	# Assert
	assert_bool(free_pool.has("sv_god_anvil")).is_false()
	assert_bool(paid_pool.has("sv_god_anvil")).is_true()
	assert_int(b.level("perun_s")).is_equal(2)
	# At level 3 it is not offered and cannot push past the cap.
	var top := _with_strike()
	top.level_up("perun_s")
	top.level_up("perun_s")
	assert_bool((top.forge_pool("blade", true).any as Array).has("sv_god_anvil")).is_false()
	top.take_forge("sv_god_anvil")
	assert_int(top.level("perun_s")).is_equal(RunBuild.MAX_LEVEL)
