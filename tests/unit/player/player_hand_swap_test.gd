## Two hands on the hero (overhaul plan Б-2): Player.swap_hands through the
## scripted input.
extends GdUnitTestSuite

const DT := 1.0 / 60.0

func _hero() -> Player:
	var p: Player = auto_free(Player.new())
	p.scripted = true
	add_child(p)
	p.weapon = Weapon.make("blade")
	p.hands.spare = Weapon.make("spear")
	return p

func _tick(p: Player, keys: Dictionary = {}) -> void:
	p.fake = keys
	p._physics_process(DT)

func test_swap_without_spare_keeps_the_weapon() -> void:
	var p := _hero()
	p.hands.spare = null
	_tick(p, { &"swap": true })
	assert_str(p.weapon.id).is_equal("blade")

func test_plain_swap_trades_hands_and_resets_the_combo() -> void:
	var p := _hero()
	p.combo = 2
	_tick(p, { &"swap": true })
	assert_str(p.weapon.id).is_equal("spear")
	assert_str(p.hands.spare.id).is_equal("blade")
	assert_int(p.combo).is_equal(0)

## A swap during the combo finisher is a plain swap too: the combo starts over
## and no amulet charge is spent.
func test_finisher_swap_is_a_plain_swap() -> void:
	var p := _hero()
	p.amulet.charge = 60.0
	p.combo = 2
	p.combo_t = 0.5
	_tick(p, { &"strike": true })
	_tick(p)
	_tick(p, { &"swap": true })
	_tick(p, { &"swap": true })
	assert_str(p.weapon.id).is_equal("spear")
	assert_str(p.hands.spare.id).is_equal("blade")
	assert_int(p.combo).is_equal(0)
	assert_float(p.amulet.charge).is_equal(60.0)

## The swap plays its trade animation (Player._draw_swap) for hand_swap.anim s.
func test_swap_starts_the_trade_animation() -> void:
	var p := _hero()
	_tick(p, { &"swap": true })
	assert_float(p.swap_t).is_greater(0.0)
	assert_float(p.swap_dur).is_equal(float(p.hands.cfg.get("anim", 0.22)))
	for i in 30:
		_tick(p)
	assert_float(p.swap_t).is_equal(0.0)
