## Родовое древо (design/gdd/navi-legacy.md §3.3-3.5, §8): Жар-цвет earn rules
## by виток, rank gating by виток and cost, effect sums, the free toggle, the
## save round trip through MetaState and identity with an empty tree.
extends GdUnitTestSuite

var _fx: Dictionary
var _level: int

func before_test() -> void:
	_fx = Legacy.fx.duplicate()
	_level = Navi.level
	Legacy.fx = {}

func after_test() -> void:
	Legacy.fx = _fx
	Navi.level = _level

func _t() -> Dictionary:
	return Legacy.table()

## A save that reached виток `mx` with `wins` wins, rich in embers.
func _meta(mx: int, wins: int = 1, embers: int = 100000) -> MetaState:
	var m := MetaState.new()
	m.wins = wins
	m.embers = embers
	m.extra[Navi.SAVE_KEY] = { "max": mx, "pick": mx }
	m.extra[Legacy.SAVE_KEY] = { "fern": 0, "ranks": {}, "off": {}, "clears": {}, "heir": [] }
	return m

# ---------------- earning ----------------

func test_boss_on_vitok_zero_gives_no_fern() -> void:
	assert_int(int(Legacy.earn(0, 3, false, 0, false, _t()).fern)).is_equal(0)

## Balance pass 3: per_levels 5 -> 10 (a win kills 5 хозяева, not 3).
func test_boss_fern_grows_every_ten_vitki() -> void:
	assert_int(int(Legacy.earn(5, 1, false, 0, false, _t()).boss)).is_equal(1)
	assert_int(int(Legacy.earn(10, 1, false, 0, false, _t()).boss)).is_equal(2)
	assert_int(int(Legacy.earn(15, 1, false, 0, false, _t()).boss)).is_equal(2)
	assert_int(int(Legacy.earn(20, 1, false, 0, false, _t()).boss)).is_equal(3)
	assert_int(int(Legacy.earn(4, 2, false, 0, false, _t()).boss)).is_equal(2)

func test_first_win_of_the_game_gives_twelve() -> void:
	var g := Legacy.earn(0, 0, true, 0, true, _t())
	assert_int(int(g.fern)).is_equal(12)
	assert_int(int(g.embers)).is_equal(0)

func test_first_win_on_vitok_six_with_ash_seven() -> void:
	# AC 4: 2 + 2 + 2 + 4 = 10 (bosses not counted here) and +600 embers.
	var g := Legacy.earn(6, 0, true, 7, true, _t())
	assert_int(int(g.fern)).is_equal(10)
	assert_int(int(g.embers)).is_equal(600)

func test_bank_run_second_win_on_same_vitok_has_no_bonus() -> void:
	var m := _meta(6)
	var a := Legacy.bank_run(m, 6, 0, true, 0, [], _t())
	var b := Legacy.bank_run(m, 6, 0, true, 0, [], _t())
	assert_int(int(a.first)).is_equal(4)
	assert_int(int(b.first)).is_equal(0)
	assert_int(int(b.embers)).is_equal(0)
	assert_int(Legacy.fern(m)).is_equal(int(a.fern) + int(b.fern))

func test_bank_run_full_tree_banks_fern_as_embers() -> void:
	var m := _meta(20)
	var ranks := {}
	for n: Dictionary in Legacy.nodes(_t()):
		ranks[n.id] = Legacy.max_rank(n)
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["ranks"] = ranks
	var e0 := m.embers
	var g := Legacy.bank_run(m, 20, 1, false, 0, [], _t())
	assert_int(Legacy.fern(m)).is_equal(0)
	assert_int(m.embers - e0).is_equal(int(g.fern) * 100)

func test_old_winning_save_gets_the_gift_once() -> void:
	var m := MetaState.new()
	m.wins = 2
	assert_int(Legacy.fern(m)).is_equal(12)
	assert_bool(bool((Legacy.state(m).clears as Dictionary).get("0", false))).is_true()

func test_fresh_save_starts_with_no_fern() -> void:
	assert_int(Legacy.fern(MetaState.new())).is_equal(0)

# ---------------- ranks and costs ----------------

func test_rank_above_reached_vitok_is_locked() -> void:
	var m := _meta(1)
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["fern"] = 100
	assert_bool(Legacy.buy(m, "root_hp", _t())).is_true()
	# rank 2 of «Сок корня» opens at виток 4
	assert_str(Legacy.block(m, "root_hp", _t())).is_equal("locked")
	assert_bool(Legacy.buy(m, "root_hp", _t())).is_false()
	assert_str(Legacy.block(m, "trunk_third", _t())).is_equal("locked")

func test_buy_pays_embers_and_fern() -> void:
	var m := _meta(1, 1, 1000)
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["fern"] = 5
	assert_bool(Legacy.buy(m, "root_hp", _t())).is_true()
	assert_int(m.embers).is_equal(850)
	assert_int(Legacy.fern(m)).is_equal(2)
	assert_int(Legacy.rank(m, "root_hp")).is_equal(1)

func test_short_of_fern_refuses() -> void:
	var m := _meta(1)
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["fern"] = 2
	assert_str(Legacy.block(m, "root_hp", _t())).is_equal("fern")

func test_gift_buys_exactly_every_vitok_one_node() -> void:
	# AC 2: the 12 of the first win buy all five nodes of виток 1.
	var m := _meta(1)
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["fern"] = 12
	for id: String in ["root_hp", "root_bark", "root_store", "trunk_arm", "crown_path"]:
		assert_bool(Legacy.buy(m, id, _t())).override_failure_message(id).is_true()
	assert_int(Legacy.fern(m)).is_equal(0)

func test_table_totals_match_design() -> void:
	# AC 12: 28 nodes, 388 fern, 19 400 embers, embers = 50 × fern (balance
	# pass 4 added «Сок корня» IV on виток 19: 14 fern, 700 embers).
	var f := 0
	var e := 0
	for n: Dictionary in Legacy.nodes(_t()):
		for r in range(1, Legacy.max_rank(n) + 1):
			var c := Legacy.cost(n, r, _t())
			f += int(c.fern)
			e += int(c.embers)
			assert_int(int(c.embers)).is_equal(int(c.fern) * 50)
	assert_int(Legacy.nodes(_t()).size()).is_equal(28)
	assert_int(f).is_equal(388)
	assert_int(e).is_equal(19400)

# ---------------- effects ----------------

func test_effects_sum_per_rank() -> void:
	var m := _meta(20)
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["ranks"] = { "root_hp": 3, "trunk_arm": 2, "root_second": 1 }
	var fx := Legacy.effects(m, _t())
	assert_float(float(fx.hero_hp)).is_equal_approx(45.0, 0.001)
	assert_float(float(fx.hero_dmg)).is_equal_approx(0.10, 0.0001)
	assert_float(float(fx.revives)).is_equal_approx(1.0, 0.0001)

func test_max_hp_adds_root_sap() -> void:
	Legacy.fx = { "hero_hp": 45.0 }
	assert_float(Legacy.max_hp()).is_equal_approx(Tune.f("player_hp") + 45.0, 0.001)

func test_strike_bonuses_add_inside_and_multiply_outside() -> void:
	Legacy.fx = { "hero_dmg": 0.10, "finisher_dmg": 0.20, "boss_dmg": 0.10 }
	assert_float(Legacy.strike_k(false, false)).is_equal_approx(1.10, 0.0001)
	assert_float(Legacy.strike_k(true, true)).is_equal_approx(1.10 * 1.20 * 1.10, 0.0001)

func test_toggle_off_removes_effect_and_back_on_restores() -> void:
	var m := _meta(1)
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["ranks"] = { "root_hp": 1 }
	assert_bool(Legacy.toggle(m, "root_hp")).is_false()
	assert_bool(Legacy.effects(m, _t()).has("hero_hp")).is_false()
	assert_bool(Legacy.toggle(m, "root_hp")).is_true()
	assert_float(float(Legacy.effects(m, _t()).hero_hp)).is_equal_approx(15.0, 0.001)

func test_toggle_unbought_node_does_nothing() -> void:
	var m := _meta(1)
	assert_bool(Legacy.toggle(m, "root_hp")).is_false()
	assert_bool(Legacy.is_off(m, "root_hp")).is_false()

func test_start_quality_sums_and_caps_at_three_stars() -> void:
	Legacy.fx = { "start_quality": 2.0 }
	assert_int(Legacy.start_q()).is_equal(3)
	Legacy.fx = { "start_quality": 5.0 }
	assert_int(Legacy.start_q()).is_equal(3)
	Legacy.fx = {}
	assert_int(Legacy.start_q()).is_equal(1)

func test_location_charge_caps_at_ready() -> void:
	Legacy.fx = { "flare_charge_start": 25.0 }
	assert_float(Legacy.location_charge(10.0, 100.0)).is_equal_approx(35.0, 0.001)
	assert_float(Legacy.location_charge(90.0, 100.0)).is_equal_approx(100.0, 0.001)
	assert_float(Legacy.location_charge(120.0, 100.0)).is_equal_approx(120.0, 0.001)

func test_revive_plan_order_thread_tree_mokosh() -> void:
	var p := Legacy.revive_plan(1, 0.5, 1, 0.35, 1, 0.5)
	assert_array(p.map(func(x: Dictionary) -> String: return String(x.src))).is_equal(["second", "legacy", "mokosh"])
	assert_float(float((p[1] as Dictionary).frac)).is_equal_approx(0.35, 0.0001)

# ---------------- save and identity ----------------

func test_save_round_trip_keeps_the_tree() -> void:
	var m := _meta(3)
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["fern"] = 9
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["ranks"] = { "root_hp": 1, "trunk_forge": 1 }
	(m.extra[Legacy.SAVE_KEY] as Dictionary)["off"] = { "trunk_forge": true }
	var back := MetaState.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	assert_int(Legacy.fern(back)).is_equal(9)
	assert_int(Legacy.rank(back, "root_hp")).is_equal(1)
	assert_bool(Legacy.is_off(back, "trunk_forge")).is_true()
	assert_dict(Legacy.effects(back, _t())).is_equal(Legacy.effects(m, _t()))

func test_empty_tree_is_identity() -> void:
	var m := MetaState.new()
	assert_dict(Legacy.effects(m, _t())).is_empty()
	Legacy.fx = Legacy.effects(m, _t())
	assert_float(Legacy.max_hp()).is_equal(Tune.f("player_hp"))
	assert_float(Legacy.hurt_mult()).is_equal(1.0)
	assert_float(Legacy.strike_k(true, true)).is_equal(1.0)
	assert_float(Legacy.mult("heal")).is_equal(1.0)
	assert_float(Legacy.location_charge(40.0, 100.0)).is_equal(40.0)
	assert_bool(Legacy.on("start_god")).is_false()
	assert_bool(m.extra.has(Legacy.SAVE_KEY)).is_false()
