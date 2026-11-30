## Перековка never changes the drop pool (late-weapons-prices.md §3.5, AC 8.2).
extends GdUnitTestSuite

const SHELF := ["ragesword", "arrowspear", "jumphammer", "batog", "perunsword", "frostscythe", "oslop",
	"thunderpike", "marascythe", "whirlsickles"]
const SHELF_SUB := ["axes", "spikes", "totem", "boltwand", "windflute", "navbell"]

func _bought(ids: Array) -> Dictionary:
	var o := { "stick": true }
	for id: String in ids:
		o[id] = true
	return o

func test_pool_same_with_and_without_forge_purchases() -> void:
	var w := Tune.table("weapons")
	var s := Tune.table("subweapons")
	assert_dict(LootRoller.pool(w, { "stick": true }, [])).is_equal(LootRoller.pool(w, _bought(SHELF), []))
	assert_dict(LootRoller.pool(s, {}, [])).is_equal(LootRoller.pool(s, _bought(SHELF_SUB), []))

func test_forged_kind_still_drops_unbought() -> void:
	var l: Array = LootRoller.pool(Tune.table("weapons"), { "stick": true }, [])["l"]
	assert_array(l).contains(["marascythe", "thunderpike", "whirlsickles"])

func _legend_share(owned_arms: Dictionary, owned_subs: Dictionary) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var tb := { "weapons": Tune.table("weapons"), "subweapons": Tune.table("subweapons"), "affixes": Tune.table("affixes") }
	var n := 100000
	var l := 0
	for i in n:
		var d := LootRoller.roll(r, { "kind": "arm", "owned_arms": owned_arms, "owned_subs": owned_subs, "pity": {} }, tb, Tune.data)
		if d.get("rar", "") == "l":
			l += 1
	return float(l) / n

func test_legendary_share_unchanged_by_forge() -> void:
	var none := _legend_share({ "stick": true }, {})
	var all := _legend_share(_bought(SHELF), _bought(SHELF_SUB))
	assert_float(none).is_between(0.048, 0.052)
	assert_float(all).is_between(0.048, 0.052)
	assert_float(all).is_equal(none)
