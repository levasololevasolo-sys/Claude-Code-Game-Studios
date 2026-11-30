## GD-04 own movesets, QA-03 weapon check regressions: a tap after a swing
## continues the combo with an own hold; the reap's front cut reaches the foe in
## contact.
extends GdUnitTestSuite

const DT := 1.0 / 60.0

func _hero(id: String) -> Player:
	var p: Player = auto_free(Player.new())
	p.scripted = true
	add_child(p)
	p.weapon = Weapon.make(id)
	return p

func _tick(p: Player, keys: Dictionary = {}) -> void:
	p.fake = keys
	p._physics_process(DT)

## Starts the finisher swing of the weapon in hand.
func _finisher(p: Player) -> void:
	p.combo = p._times().size() - 1
	p.combo_t = 0.5
	_tick(p, { &"strike": true })

## A hero standing on a floor body (the charge only starts on the floor).
func _hero_on_floor(id: String) -> Player:
	var floor_body: StaticBody2D = auto_free(StaticBody2D.new())
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(4000.0, 40.0)
	shape.shape = rect
	floor_body.add_child(shape)
	floor_body.position = Vector2(0.0, 320.0)
	add_child(floor_body)
	var p := _hero(id)
	p.position = Vector2(0.0, 299.0)
	p.face = 1
	for i in 10:
		_tick(p)
		await get_tree().physics_frame
	return p

## Plays one strike tap (one tick pressed), then ticks until the swing is over.
func _tap_and_finish(p: Player) -> void:
	_tick(p, { &"strike": true })
	await get_tree().physics_frame
	for i in 120:
		if p.atk_t <= 0.0:
			break
		_tick(p)
		await get_tree().physics_frame

func test_holding_after_a_swing_still_fires_the_own_hold() -> void:
	var p := await _hero_on_floor("thunderpike")
	await _tap_and_finish(p)
	var hold_ticks: int = int(ceil(float(p.charged_row().hold) * 60.0)) + 3
	for i in hold_ticks:
		_tick(p, { &"strike": true })
		await get_tree().physics_frame
	assert_bool(p.charging).is_true()
	_tick(p)
	assert_bool(p.charged_now).is_true()

func test_marascythe_reap_front_cut_hits_the_foe_in_contact() -> void:
	# Regression (QA-03 weapon check, GD-04): the reap stepped the hero 60 px back
	# before its front cut, so the foe the combo was hitting (in contact, +46 px)
	# was out of reach and the finisher dealt 0.
	var p := _hero("marascythe")
	p.position = Vector2(500.0, 300.0)
	p.face = 1
	var e := auto_free(StrawDummy.new()) as Enemy
	e.position = Vector2(546.0, 300.0)
	add_child(e)
	e.max_hp = 1.0e6
	e.hp = 1.0e6
	var hits: Array = []
	e.damaged.connect(func(_e: Enemy, _a: float, h: Hit) -> void: hits.append(h.kind))
	_finisher(p)
	for i in 30:
		_tick(p)
	assert_bool(hits.has(Hit.Kind.STRIKE)).override_failure_message("reap hits %s" % [hits]).is_true()

func test_tap_after_a_swing_continues_the_combo_with_an_own_hold() -> void:
	# Regression (QA-03 weapon check, GD-04): with an own `hold` (Рогатина
	# Громовника, Вихрь-серпы) the second tap after a swing started a charge and
	# its release cancelled it: the combo never got past swing 1.
	for id: String in ["thunderpike", "whirlsickles"]:
		# Arrange
		var p := await _hero_on_floor(id)
		assert_bool(p.is_on_floor()).override_failure_message("%s: hero not on the floor" % id).is_true()
		await _tap_and_finish(p)
		assert_int(p.combo).is_equal(1)
		# Act: a short tap inside the combo window
		_tick(p, { &"strike": true })
		await get_tree().physics_frame
		for i in 3:
			_tick(p)
			await get_tree().physics_frame
		# Assert
		assert_bool(p.charging).override_failure_message("%s: still charging" % id).is_false()
		assert_int(p.combo).override_failure_message("%s: combo %d after the 2nd tap" % [id, p.combo]).is_equal(2)
		assert_float(p.atk_t).override_failure_message("%s: no 2nd swing" % id).is_greater(0.0)
