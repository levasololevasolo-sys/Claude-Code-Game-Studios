## Review P1-1: a dash pressed during its cooldown starts when the cooldown
## ends (dash_buffer), and is dropped once the buffer runs out.
extends GdUnitTestSuite

const DT := 1.0 / 60.0

func _hero() -> Player:
	var p: Player = auto_free(Player.new())
	p.scripted = true
	add_child(p)
	return p

func _tick(p: Player, dash: bool) -> void:
	p.fake = { &"dash": dash }
	p._physics_process(DT)

func test_dash_pressed_in_cooldown_starts_when_ready() -> void:
	var p := _hero()
	p.dash_cd = Tune.f("dash_buffer") * 0.5
	_tick(p, true)
	assert_float(p.dash_t).is_less_equal(0.0)
	for i in int(Tune.f("dash_buffer") / DT):
		_tick(p, false)
	assert_float(p.dash_t).is_greater(0.0)

func test_dash_pressed_too_early_is_dropped() -> void:
	var p := _hero()
	p.dash_cd = Tune.f("dash_buffer") * 3.0
	_tick(p, true)
	for i in int(Tune.f("dash_buffer") * 3.0 / DT) + 2:
		_tick(p, false)
	assert_float(p.dash_t).is_less_equal(0.0)

func test_parry_cuts_swing_recovery_only() -> void:
	var p := _hero()
	p.atk_dur = 0.3
	p.atk_t = 0.25  # early in the swing: inside the hit window
	assert_bool(p.in_recovery()).is_false()
	assert_bool(p.start_parry()).is_false()
	p.atk_t = 0.03  # 90% through: recovery
	assert_bool(p.in_recovery()).is_true()
	assert_bool(p.start_parry()).is_true()
	assert_float(p.atk_t).is_equal(0.0)
