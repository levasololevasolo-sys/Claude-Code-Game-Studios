## Коробейник (redesign-plan С-10): goods per location, tier prices, the
## once-only sale, the catches, and the shipped peddler.json.
extends GdUnitTestSuite

const TBL := { "count": 3, "per_tier": 0.25, "goods": {
	"a": { "name": "А", "desc": "лечит", "catch": "", "price": 40, "effect": { "heal_frac": 0.4 } },
	"b": { "name": "Б", "desc": "точит", "catch": "", "price": 60, "effect": { "raise": 1 } },
	"c": { "name": "В", "desc": "ворожит", "catch": "возьмёт здоровье", "price": 20, "effect": { "hp_frac": 0.1, "embers_frac": 0.5 } },
	"d": { "name": "Г", "desc": "огарок", "catch": "", "price": 10, "effect": { "charge_hits": 6 } } } }

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func test_three_distinct_goods_same_for_same_seed() -> void:
	var g1 := PeddlerRules.pick_goods(_rng(7), TBL)
	assert_int(g1.size()).is_equal(3)
	var uniq := {}
	for id in g1:
		uniq[id] = true
	assert_int(uniq.size()).is_equal(3)
	assert_array(PeddlerRules.pick_goods(_rng(7), TBL)).is_equal(g1)

func test_price_grows_by_tier() -> void:
	assert_int(PeddlerRules.price("a", 1, TBL)).is_equal(40)
	assert_int(PeddlerRules.price("a", 3, TBL)).is_equal(60)

func test_can_buy_once_with_embers_and_a_raisable_rune() -> void:
	assert_bool(PeddlerRules.can_buy("a", 40, 1, [], false, TBL)).is_true()
	assert_bool(PeddlerRules.can_buy("a", 39, 1, [], false, TBL)).is_false()
	assert_bool(PeddlerRules.can_buy("a", 99, 1, ["a"], false, TBL)).is_false()
	assert_bool(PeddlerRules.can_buy("b", 99, 1, [], false, TBL)).is_false()
	assert_bool(PeddlerRules.can_buy("b", 99, 1, [], true, TBL)).is_true()
	assert_str(String(PeddlerRules.row_of("a", 1, 99, ["a"], true, TBL).note)).is_equal("Продано")

func test_catches_never_kill_and_take_embers() -> void:
	assert_float(PeddlerRules.catch_hp("c", 50.0, 100.0, TBL)).is_equal(10.0)
	assert_float(PeddlerRules.catch_hp("c", 5.0, 100.0, TBL)).is_equal(4.0)
	assert_int(PeddlerRules.catch_embers("c", 30, TBL)).is_equal(15)
	assert_int(PeddlerRules.catch_embers("a", 30, TBL)).is_equal(0)
	assert_str(String(PeddlerRules.row_of("c", 1, 99, [], true, TBL).sub)).contains("возьмёт здоровье")

func test_shipped_goods_use_known_effects() -> void:
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/peddler.json"))
	var known := ["heal_frac", "charge_hits", "raise", "weapon", "offer", "hp_frac", "embers_frac"]
	assert_int((t.goods as Dictionary).size()).is_greater_equal(int(t.count))
	for id: String in t.goods:
		for k: String in (t.goods[id].effect as Dictionary):
			assert_bool(k in known).override_failure_message("%s: unknown effect %s" % [id, k]).is_true()
