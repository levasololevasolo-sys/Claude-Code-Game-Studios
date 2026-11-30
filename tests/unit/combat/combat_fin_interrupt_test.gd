## GD-07 «вес боя»: a combo finisher cancels the wind-up of light enemies
## (weight <= fin_interrupt_weight), never of heavy ones, elites or bosses;
## a boss parry fills Надлом × parry_boss_k.
extends GdUnitTestSuite

const TUNE := { "fin_interrupt_weight": 1.0 }
const POS := Vector2(500, 640)

func _fin(finisher: bool = true) -> Hit:
	var h := Hit.make(Hit.Kind.STRIKE, 1.0, POS.x - 60.0, 0.0)
	h.finisher = finisher
	return h

func _enemy(e: Enemy, kind: String) -> Enemy:
	auto_free(e)
	e.kind_id = kind
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = 5
	e.position = POS
	e.setup()
	return e

func _weight(kind: String) -> float:
	return float((Tune.table("enemies").get(kind, {}) as Dictionary).get("weight", 1.0))

func test_fin_interrupts_balvan_weight_does_not_interrupt() -> void:
	assert_bool(DamageRules.fin_interrupts(_fin(), _weight("balvan"), true, false, Tune.data)).is_false()

func test_fin_interrupts_shishiga_weight_interrupts() -> void:
	assert_bool(DamageRules.fin_interrupts(_fin(), _weight("shishiga"), true, false, Tune.data)).is_true()

func test_fin_interrupts_plain_strike_never() -> void:
	assert_bool(DamageRules.fin_interrupts(_fin(false), 0.5, true, false, TUNE)).is_false()

func test_fin_interrupts_elite_or_boss_never() -> void:
	assert_bool(DamageRules.fin_interrupts(_fin(), 0.5, true, true, TUNE)).is_false()

func test_fin_interrupts_not_winding_no_effect() -> void:
	assert_bool(DamageRules.fin_interrupts(_fin(), 0.5, false, false, TUNE)).is_false()

func test_fin_interrupts_boundary_weight_equal_interrupts() -> void:
	assert_bool(DamageRules.fin_interrupts(_fin(), 1.0, true, false, TUNE)).is_true()
	assert_bool(DamageRules.fin_interrupts(_fin(), 1.01, true, false, TUNE)).is_false()

func test_enemy_shishiga_crouch_cancelled_by_finisher() -> void:
	var e := _enemy(Shishiga.new(), "shishiga")
	e.st = "crouch"
	e.hurt(_fin())
	assert_str(e.st).is_equal("idle")
	assert_float(e.stun).is_equal_approx(Tune.f("limb_arm_stagger"), 0.0001)

func test_enemy_balvan_wind_kept_by_finisher() -> void:
	var e := _enemy(Balvan.new(), "balvan")
	e.st = "wind"
	e.hurt(_fin())
	assert_str(e.st).is_equal("wind")

func test_enemy_shishiga_crouch_kept_by_plain_strike() -> void:
	var e := _enemy(Shishiga.new(), "shishiga")
	e.st = "crouch"
	e.hurt(_fin(false))
	assert_str(e.st).is_equal("crouch")

func test_break_parry_fill_boss_times_k() -> void:
	var m := BreakMeter.make({ "break": { "parry": 0.2, "parry_boss_k": 1.5 } })
	assert_float(m.parry_fill(false)).is_equal_approx(0.2, 0.0001)
	assert_float(m.parry_fill(true)).is_equal_approx(0.3, 0.0001)
