## Two hands and Перехват on the hero (overhaul plan Б-2, СВ-4): Player.swap_hands
## through the scripted input.
extends GdUnitTestSuite

const DT := 1.0 / 60.0

## `intercept` = Перехват switched on in the hero's hand cfg (off ships).
func _hero(intercept: bool = true) -> Player:
	var p: Player = auto_free(Player.new())
	p.scripted = true
	add_child(p)
	p.weapon = Weapon.make("blade")
	p.hands.spare = Weapon.make("spear")
	p.hands.cfg["intercept"] = intercept
	return p

func _tick(p: Player, keys: Dictionary = {}) -> void:
	p.fake = keys
	p._physics_process(DT)

## Starts the blade finisher (combo step 3 of 3).
func _finisher(p: Player) -> void:
	p.combo = 2
	p.combo_t = 0.5
	_tick(p, { &"strike": true })
	_tick(p)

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
	assert_bool(p.hands.fresh()).is_false()

func test_swap_in_the_finisher_window_plays_the_swap_strike() -> void:
	var p := _hero()
	_finisher(p)
	assert_int(p.combo).is_equal(3)
	_tick(p, { &"swap": true })
	_tick(p, { &"swap": true })
	assert_str(p.weapon.id).is_equal("spear")
	assert_bool(p.swap_now).is_true()
	assert_float(p.atk_t).is_greater(0.0)
	assert_int(p.combo).is_equal(2)  # the spear's finisher step
	assert_bool(p.hands.fresh()).is_true()

func test_held_swap_intercept_spends_no_charge() -> void:
	var p := _hero()
	p.amulet.charge = 60.0
	_finisher(p)
	for i in int(Tune.f("strike_buffer") / DT) + int(0.4 / DT):
		_tick(p, { &"swap": true })
	_tick(p)
	assert_float(p.amulet.charge).is_equal(60.0)

func test_the_swap_strike_does_not_open_a_new_window() -> void:
	var p := _hero()
	_finisher(p)
	_tick(p, { &"swap": true })
	_tick(p, { &"swap": true })
	assert_bool(p.hands.in_window()).is_false()

func test_intercept_off_finisher_swap_is_a_plain_swap() -> void:
	var p := _hero(false)
	p.amulet.charge = 60.0
	_finisher(p)
	_tick(p, { &"swap": true })
	_tick(p, { &"swap": true })
	assert_str(p.weapon.id).is_equal("spear")
	assert_str(p.hands.spare.id).is_equal("blade")
	assert_bool(p.swap_now).is_false()
	assert_bool(p.hands.fresh()).is_false()
	assert_int(p.combo).is_equal(0)
	assert_float(p.amulet.charge).is_equal(60.0)
