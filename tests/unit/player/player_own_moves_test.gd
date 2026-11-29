## GD-04 own movesets on the hero: the dash_slash finisher, the reap's back
## then front cut, the own hold of Вихрь-серпы (a spin) through _fire_charged.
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

func test_perunsword_finisher_dashes_forward_with_iframes() -> void:
	var p := _hero("perunsword")
	p.face = 1
	_finisher(p)
	assert_int(p.combo).is_equal(3)
	assert_float(p.inv).is_greater(0.0)
	# move_and_slide steps by the engine's own delta, so the speed is checked, not the distance
	var f: Dictionary = p.weapon.body().fin
	assert_float(p.velocity.x).is_equal_approx(float(f.px) / float(f.dur), 0.01)

func test_plain_blade_finisher_does_not_dash() -> void:
	var p := _hero("blade")
	p.face = 1
	_finisher(p)
	assert_float(p.velocity.x).is_less(1000.0)

func test_marascythe_reap_cuts_behind_first() -> void:
	var p := _hero("marascythe")
	p.face = 1
	_finisher(p)
	var rs := p.strike_rects()
	assert_int(rs.size()).is_equal(1)
	assert_float(rs[0].end.x).is_less_equal(p.position.x + 1.0)

func test_jumphammer_side_combo_is_one_strike() -> void:
	var p := _hero("jumphammer")
	assert_int(p._times().size()).is_equal(1)

func test_whirlsickles_hold_is_a_spin() -> void:
	var p := _hero("whirlsickles")
	var cg := p.charged_row()
	assert_str(String(cg.get("type", ""))).is_equal("spin")
	p._fire_charged(cg)
	assert_float(p.spin_t).is_equal_approx(float(cg.dur), 0.0001)
	assert_int(p.strike_rects().size()).is_equal(2)  # it spins: both sides

func test_thunderpike_hold_line_reach_px() -> void:
	var p := _hero("thunderpike")
	p._fire_charged(p.charged_row())
	assert_bool(p.charged_now).is_true()
	assert_float(p.strike_reach()).is_equal_approx(200.0 * p.weapon.reach_mult(), 0.01)

func test_weapon_without_hold_has_no_charged_row() -> void:
	var p := _hero("blade")
	assert_dict(p.charged_row()).is_empty()
