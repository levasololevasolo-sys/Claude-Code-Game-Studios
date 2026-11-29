## Голос героя (redesign-plan Н-5): bark cooldown, per-moment chance, named
## lines after hero_named, no repeat until the bank is spent. Reads barks.json.
extends GdUnitTestSuite

const BANK := { "chance": { "_default": 0.5, "boss_down": 1.0 },
	"lines": { "m": ["a", "b", { "ru": "c", "named": true }] } }

func test_cooldown() -> void:
	assert_bool(BarkRules.cooled(1000, 0, 40.0)).is_false()
	assert_bool(BarkRules.cooled(40000, 0, 40.0)).is_true()

func test_chance_falls_back_to_default() -> void:
	assert_float(BarkRules.chance(BANK, "boss_down")).is_equal(1.0)
	assert_float(BarkRules.chance(BANK, "other")).is_equal(0.5)
	assert_float(BarkRules.chance({}, "x")).is_equal(1.0)

func test_named_lines_wait_for_the_name() -> void:
	assert_array(BarkRules.lines(BANK, "m", false)).is_equal(["a", "b"])
	assert_array(BarkRules.lines(BANK, "m", true)).is_equal(["a", "b", "c"])

func test_pick_prefers_unsaid_lines() -> void:
	assert_str(BarkRules.pick(BANK, "m", false, ["a"], 0.0)).is_equal("b")
	assert_str(BarkRules.pick(BANK, "m", false, ["a", "b"], 0.99)).is_equal("b")
	assert_str(BarkRules.pick(BANK, "none", false, [], 0.0)).is_equal("")

func test_remember_keeps_the_last_lines() -> void:
	var r := BarkRules.remember(["a", "b"], "c", 2)
	assert_array(r).is_equal(["b", "c"])
	assert_array(BarkRules.remember(["a", "b"], "a", 3)).is_equal(["b", "a"])

func test_shipped_bank_has_every_moment() -> void:
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/barks.json"))
	for m in ["loc_enter", "lair", "boss_down", "clear_low", "rune", "curse", "meet", "spring"]:
		assert_bool(BarkRules.lines(bank, m, false).is_empty()).override_failure_message(m).is_false()
	assert_float(float(bank.cooldown_s)).is_greater(0.0)
