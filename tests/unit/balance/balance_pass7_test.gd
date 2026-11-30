## Balance pass 7 (design/balance/balance-pass-7-2026-11-30.md): late-boss hp and
## live_k from the bot's damage a fight-second, Кикимора's contact softened.
extends GdUnitTestSuite

const LATE := ["likho", "yaga", "morena", "gorynych", "koschei"]

func test_late_bosses_carry_a_live_factor_that_grows_with_the_location() -> void:
	var b := Tune.table("bosses")
	var prev := 1.0
	for id: String in ["likho", "morena", "gorynych", "koschei"]:
		var k := float((b[id] as Dictionary).get("live_k", 1.0))
		assert_float(k).override_failure_message("%s live_k %.2f" % [id, k]).is_greater_equal(prev)
		prev = k
	assert_float(float((b.kikimora as Dictionary).get("live_k", 1.0))).is_equal(1.0)

func test_live_factor_stays_inside_the_measured_spread() -> void:
	var b := Tune.table("bosses")
	for id: String in LATE:
		assert_float(float((b[id] as Dictionary).get("live_k", 1.0))).override_failure_message(id).is_between(1.0, 2.0)

func test_kikimora_contact_is_softened_to_half() -> void:
	var row: Dictionary = Tune.table("bosses").kikimora
	assert_float(float(row.dmg) * float(row.contact_mult)).is_equal_approx(9.0, 0.01)
