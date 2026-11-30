## Balance pass 7 (design/balance/balance-pass-7-2026-11-30.md): late-boss hp and
## live_k from the bot's damage a fight-second, Кикимора's contact softened.
extends GdUnitTestSuite

const LATE := ["likho", "yaga", "morena", "gorynych", "koschei"]

## Pass-6 hp, the model's TTK anchor: live_k lengthens the live fight only.
const PASS6_HP := {"likho": 1875, "yaga": 750, "morena": 2200, "gorynych": 1580, "koschei": 2230}

func test_live_factor_keeps_the_model_ttk_of_pass_6() -> void:
	var b := Tune.table("bosses")
	for id: String in PASS6_HP:
		var row: Dictionary = b[id]
		var model_hp := float(row.hp) / float(row.get("live_k", 1.0))
		assert_float(model_hp).override_failure_message("%s hp/live_k %.0f" % [id, model_hp]).is_equal_approx(float(PASS6_HP[id]), float(PASS6_HP[id]) * 0.02)
	assert_float(float((b.kikimora as Dictionary).get("live_k", 1.0))).is_equal(1.0)

func test_live_factor_stays_inside_the_measured_spread() -> void:
	var b := Tune.table("bosses")
	for id: String in LATE:
		assert_float(float((b[id] as Dictionary).get("live_k", 1.0))).override_failure_message(id).is_between(1.0, 2.0)

func test_kikimora_contact_is_softened_to_half() -> void:
	var row: Dictionary = Tune.table("bosses").kikimora
	assert_float(float(row.dmg) * float(row.contact_mult)).is_equal_approx(9.0, 0.01)

func test_kikimora_touch_is_free_while_she_sinks_or_lies_open() -> void:
	for state: String in ["dive", "open", "down"]:
		assert_bool(KikimoraBoss.touch_off(state)).override_failure_message(state).is_true()

func test_kikimora_touch_still_hurts_while_she_walks_or_lunges() -> void:
	for state: String in ["walk", "lunge"]:
		assert_bool(KikimoraBoss.touch_off(state)).override_failure_message(state).is_false()

func test_fire_vent_death_names_its_killer() -> void:
	var vent: FireVent = auto_free(FireVent.new())
	assert_array(RunDirector.hazard_killer(vent)).is_equal(["fire_vent", "огненная отдушина"])

func test_enemy_is_not_a_hazard_killer() -> void:
	var n: Node2D = auto_free(Node2D.new())
	assert_array(RunDirector.hazard_killer(n)).is_empty()
