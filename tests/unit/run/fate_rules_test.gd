## Доли (redesign-plan С-7): the deal, M_fate = min(1 + 0.1·Σburden, 1.3),
## the card mods, the start hp, and the shipped fates.json (12 cards).
extends GdUnitTestSuite

const TBL := { "count": 3, "min_runs": 1, "burden_k": 0.1, "m_cap": 1.3, "cards": {
	"a": { "weapon": "hammer", "gift": { "mods": { "hurt_mult": 0.8 } }, "flaw": { "burden": 1, "mods": { "dash_cd_mult": 1.3 } } },
	"b": { "weapon": "staff", "gift": { "mods": { "embers_mult": 1.2 } }, "flaw": { "burden": 2, "hp_start": 0.25, "mods": {} } },
	"c": { "weapon": "spear", "gift": { "mods": {} }, "flaw": { "burden": 5, "mods": {} } },
	"d": { "weapon": "blade", "gift": { "mods": {} }, "flaw": { "burden": 0, "mods": {} } } } }

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func test_open_from_min_runs() -> void:
	assert_bool(FateRules.open(0, TBL)).is_false()
	assert_bool(FateRules.open(1, TBL)).is_true()

func test_deal_three_distinct_and_repeatable() -> void:
	var d := FateRules.deal(_rng(3), TBL)
	assert_int(d.size()).is_equal(3)
	assert_bool(d[0] != d[1] and d[1] != d[2] and d[0] != d[2]).is_true()
	assert_array(FateRules.deal(_rng(3), TBL)).is_equal(d)

func test_m_fate_formula_and_cap() -> void:
	assert_float(FateRules.m_fate(["d"], TBL)).is_equal(1.0)
	assert_float(FateRules.m_fate(["a"], TBL)).is_equal_approx(1.1, 0.0001)
	assert_float(FateRules.m_fate(["a", "b"], TBL)).is_equal_approx(1.3, 0.0001)
	assert_float(FateRules.m_fate(["c"], TBL)).is_equal_approx(1.3, 0.0001)

func test_mods_join_gift_flaw_and_m_fate() -> void:
	var m := FateRules.mods("b", TBL)
	assert_float(CrossroadsRules.mod(m, "embers_mult")).is_equal_approx(1.2 * 1.2, 0.0001)
	var ma := FateRules.mods("a", TBL)
	assert_float(CrossroadsRules.mod(ma, "hurt_mult")).is_equal(0.8)
	assert_float(CrossroadsRules.mod(ma, "dash_cd_mult")).is_equal(1.3)
	assert_dict(FateRules.mods("zzz", TBL)).is_empty()

func test_start_hp_takes_the_flaw_share() -> void:
	assert_float(FateRules.start_hp("b", 100.0, TBL)).is_equal(75.0)
	assert_float(FateRules.start_hp("a", 100.0, TBL)).is_equal(100.0)

func test_shipped_twelve_cards_with_real_weapons() -> void:
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/fates.json"))
	var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/weapons.json"))
	assert_int((t.cards as Dictionary).size()).is_equal(12)
	for id: String in t.cards:
		var c: Dictionary = t.cards[id]
		assert_bool(weapons.has(String(c.weapon))).override_failure_message("%s: weapon %s" % [id, c.weapon]).is_true()
		assert_float(FateRules.m_fate([id], t)).is_less_equal(1.3)
		assert_float(float(c.flaw.burden)).is_greater(0.0)
