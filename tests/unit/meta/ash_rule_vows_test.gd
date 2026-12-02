## Пепел 2.0 — узлы Недоли (redesign-plan БЛ-2): the first vow opens after the
## first boss kill, rule vows add flags and Перекрёсток mods, and the shipped
## ash.json has 15 vows with at least 7 rule vows.
extends GdUnitTestSuite

const T := { "cap_first_boss": 2, "cap_per_win": 3, "cap_max": 24, "embers_per_point": 0.1,
	"vows": {
		"hp": { "max": 3, "weight": 1, "effects": { "enemy_hp": 0.2 } },
		"thief": { "max": 1, "weight": 2, "rule": true, "effects": { "steal_embers": 4 } },
		"moonless": { "max": 1, "weight": 2, "rule": true, "effects": {}, "mods": { "light_base_mult": 0.5 } },
		"swarm": { "max": 1, "weight": 2, "rule": true, "effects": {}, "mods": { "nav_mult": 2 } },
		"rage": { "max": 1, "weight": 2, "rule": true, "effects": { "boss_hp": 0.25 } } } }

func test_cap_opens_with_the_first_boss_kill() -> void:
	assert_int(Ash.cap(0, T, 0)).is_equal(0)
	assert_int(Ash.cap(0, T, 1)).is_equal(2)
	assert_int(Ash.cap(1, T, 3)).is_equal(5)
	assert_int(Ash.cap(20, T, 9)).is_equal(24)

func test_first_rule_vow_takeable_after_a_boss_not_before() -> void:
	assert_int(Ash.next_rank({}, "thief", 0, T, 0)).is_equal(0)
	assert_int(Ash.next_rank({}, "thief", 0, T, 1)).is_equal(1)
	assert_int(Ash.next_rank({ "thief": 1 }, "moonless", 0, T, 1)).is_equal(0)

func test_rule_effects_add_and_mods_combine() -> void:
	var v := { "thief": 1, "moonless": 1, "swarm": 1, "rage": 1 }
	assert_float(Ash.add_of("steal_embers", v, T)).is_equal(4.0)
	assert_float(Ash.add_of("steal_embers", {}, T)).is_equal(0.0)
	var m := Ash.mods_of(v, T)
	assert_float(CrossroadsRules.mod(m, "light_base_mult")).is_equal(0.5)
	assert_float(CrossroadsRules.mod(m, "nav_mult")).is_equal(2.0)
	assert_float(Ash.mult_of("boss_hp", v, T)).is_equal_approx(1.25, 0.0001)
	assert_dict(Ash.mods_of({ "hp": 2 }, T)).is_empty()

func test_shipped_table_has_fifteen_vows_half_rules() -> void:
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/ash.json"))
	var rules := 0
	for id: String in t.vows:
		rules += 1 if bool((t.vows[id] as Dictionary).get("rule", false)) else 0
	assert_int((t.vows as Dictionary).size()).is_equal(15)
	assert_int(rules).is_greater_equal(7)
	assert_int((t.order as Array).size()).is_equal(15)
	assert_int(Ash.cap(0, t, 1)).is_greater(0)
