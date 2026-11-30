## Перековка (design/gdd/late-weapons-prices.md §3.7, AC 8.2): forge-only kinds
## bought with cinder / gold / hearts once found and the boss is beaten.
extends GdUnitTestSuite

const SHELF := ["ragesword", "arrowspear", "jumphammer", "batog", "perunsword", "frostscythe", "oslop",
	"thunderpike", "marascythe", "whirlsickles"]
const SHELF_SUB := ["axes", "spikes", "totem", "boltwand", "windflute", "navbell"]

func _forge() -> Dictionary:
	return ShopRules.forge_cfg(Tune.table("base"))

func _meta() -> MetaState:
	var m := MetaState.new()
	m.res = MetaState.defaults().res.duplicate()
	return m

func test_late_price_returns_bank_shape() -> void:
	var w := Tune.table("weapons")
	assert_dict(ShopRules.late_price(w.marascythe)).is_equal({ "embers": 0, "res": { "cinder": 30, "gold": 45, "cores": 1 } })
	assert_dict(ShopRules.late_price(w.blade)).is_equal({ "embers": 0, "res": {} })

func test_is_late_only_for_forge_rows() -> void:
	var w := Tune.table("weapons")
	var s := Tune.table("subweapons")
	for id: String in SHELF:
		assert_bool(ShopRules.is_late(w[id])).override_failure_message(id).is_true()
	for id: String in SHELF_SUB:
		assert_bool(ShopRules.is_late(s[id])).override_failure_message(id).is_true()
	for id: String in ["blade", "ringsword", "velesspear", "stick"]:
		assert_bool(ShopRules.is_late(w[id])).override_failure_message(id).is_false()

func test_late_block_needs_a_find_first() -> void:
	var m := _meta()
	m.bosses = { "koschei": 1 }
	assert_str(ShopRules.late_block(m, "marascythe", Tune.table("weapons").marascythe, _forge())).is_equal("Сначала найди в забеге")

func test_late_block_needs_the_boss() -> void:
	var m := _meta()
	m.story.arms_found = { "marascythe": 1, "perunsword": 1 }
	var w := Tune.table("weapons")
	assert_str(ShopRules.late_block(m, "marascythe", w.marascythe, _forge())).is_equal("Сначала одолей: Кощей Бессмертный")
	assert_str(ShopRules.late_block(m, "perunsword", w.perunsword, _forge())).is_equal("Сначала одолей: Змей Горыныч")

func test_late_block_rare_needs_only_a_find() -> void:
	var m := _meta()
	m.story.arms_found = { "batog": 1 }
	assert_str(ShopRules.late_block(m, "batog", Tune.table("weapons").batog, _forge())).is_empty()

func test_buy_late_pays_owns_and_takes_to_start() -> void:
	var m := _meta()
	m.story.arms_found = { "marascythe": 1 }
	m.bosses = { "koschei": 1 }
	m.res.cinder = 30
	m.res.gold = 45
	m.res.cores = 1
	assert_bool(ShopRules.buy_weapon(m, "marascythe", false, Tune.table("weapons"), _forge())).is_true()
	assert_int(int(m.res.cinder)).is_equal(0)
	assert_int(int(m.res.gold)).is_equal(0)
	assert_int(int(m.res.cores)).is_equal(0)
	assert_bool(bool(m.weapons.get("marascythe", false))).is_true()
	assert_str(m.weapon).is_equal("marascythe")

func test_buy_late_refused_when_blocked_or_short() -> void:
	var m := _meta()
	m.res.cinder = 30
	assert_bool(ShopRules.buy_weapon(m, "batog", false, Tune.table("weapons"), _forge())).is_false()
	assert_int(int(m.res.cinder)).is_equal(30)
	m.story.arms_found = { "batog": 1 }
	m.res.cinder = 19
	assert_bool(ShopRules.buy_weapon(m, "batog", false, Tune.table("weapons"), _forge())).is_false()
	assert_int(int(m.res.cinder)).is_equal(19)
	assert_bool(bool(m.weapons.get("batog", false))).is_false()

func test_buy_late_without_forge_cfg_is_refused() -> void:
	var m := _meta()
	m.story.arms_found = { "batog": 1 }
	m.res.cinder = 50
	assert_bool(ShopRules.buy_weapon(m, "batog", false, Tune.table("weapons"))).is_false()
	assert_int(int(m.res.cinder)).is_equal(50)

func test_owned_late_is_retaken_free_and_sub_toggles() -> void:
	var m := _meta()
	m.story.arms_found = { "windflute": 1 }
	m.bosses = { "koschei": 1 }
	m.res.cinder = 30
	m.res.gold = 45
	m.res.cores = 1
	var s := Tune.table("subweapons")
	assert_bool(ShopRules.buy_weapon(m, "windflute", true, s, _forge())).is_true()
	assert_str(m.sub).is_equal("windflute")
	assert_bool(ShopRules.buy_weapon(m, "windflute", true, s, _forge())).is_true()
	assert_str(m.sub).is_equal("")
	assert_bool(ShopRules.buy_weapon(m, "windflute", true, s, _forge())).is_true()
	assert_str(m.sub).is_equal("windflute")
	assert_int(int(m.res.gold)).is_equal(0)

func test_buy_late_owned_ignores_new_block() -> void:
	var m := _meta()
	m.story.arms_found = { "perunsword": 1 }
	m.bosses = { "gorynych": 1 }
	m.res.cinder = 40
	m.res.gold = 15
	var w := Tune.table("weapons")
	assert_bool(ShopRules.buy_weapon(m, "perunsword", false, w, _forge())).is_true()
	m.bosses = {}
	m.weapon = "stick"
	assert_bool(ShopRules.buy_weapon(m, "perunsword", false, w, _forge())).is_true()
	assert_str(m.weapon).is_equal("perunsword")

func test_forge_cfg_defaults_when_missing() -> void:
	assert_dict(ShopRules.forge_cfg({})).is_equal(ShopRules.FORGE_DEFAULTS)

func test_forged_weapon_starts_at_one_star_even_with_good_blank() -> void:
	var weapons := Tune.table("weapons")
	var base := Tune.table("base")
	assert_int(RunDirector.start_q_for("marascythe", 3, weapons, base)).is_equal(1)
	assert_int(RunDirector.start_q_for("spear", 3, weapons, base)).is_equal(3)
	assert_int(RunDirector.start_q_for("stick", 1, weapons, base)).is_equal(1)
