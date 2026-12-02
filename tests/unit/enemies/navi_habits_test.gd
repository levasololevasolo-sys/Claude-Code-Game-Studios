## Витки Нави habits of the existing kinds (design/gdd/navi-turns.md §3.3, F6):
## the pure decision maths of NaviHabits, and per habit that it is OFF at
## виток 0 and ON from its виток (feint 1, chain_leap / flank / pair_charge 2,
## lead_aim 4, death_echo 8, dodge 10, last_rage 13). Habit numbers are read
## from navi.json (Navi.behaviour), the source the game itself reads.
extends GdUnitTestSuite

const G: float = 640.0
const DT: float = EnemyFixtures.DT

var _room: Node2D

func before_test() -> void:
	Navi.level = 0
	_room = auto_free(Node2D.new())
	add_child(_room)

func after_test() -> void:
	Navi.level = 0

func _p(id: String) -> Dictionary:
	return Navi.behaviour(id)

## An enemy of `row` at `x` inside the test room (in the tree: _around, groups).
func _spawn(e: Enemy, row: Dictionary, x: float, pack_id: int = -1) -> Enemy:
	EnemyFixtures.make(e, row, 1, Vector2(x, G))
	e.pack = pack_id
	e.visible = false  # fixture rows carry no colours; nothing to draw here
	_room.add_child(e)
	return e

func _hero(x: float, vx: float = 0.0) -> Player:
	var p: Player = auto_free(Player.new())
	p.position = Vector2(x, G)
	p.velocity = Vector2(vx, 0.0)
	return p

# ---------------- pure maths ----------------

func test_floored_wind_speeds_up_but_never_under_the_floor() -> void:
	assert_float(NaviHabits.floored_wind(0.7, 0.8, 0.25)).is_equal_approx(0.56, 0.0001)
	assert_float(NaviHabits.floored_wind(0.3, 0.8, 0.25)).is_equal_approx(0.25, 0.0001)
	# A wind-up already under the floor is not made slower.
	assert_float(NaviHabits.floored_wind(0.2, 0.8, 0.25)).is_equal_approx(0.2, 0.0001)

func test_feint_rolls_under_chance_only_off_cooldown() -> void:
	assert_bool(NaviHabits.feint_rolls(0.1, 0.35, 0.0)).is_true()
	assert_bool(NaviHabits.feint_rolls(0.5, 0.35, 0.0)).is_false()
	assert_bool(NaviHabits.feint_rolls(0.1, 0.35, 1.0)).is_false()

func test_feint_plan_stops_pauses_and_winds_again() -> void:
	var p := { "stop_at": 0.5, "pause": 0.25, "rewind": 0.45, "min_windup": 0.25 }
	var plan := NaviHabits.feint_plan(0.7, p)
	assert_float(float(plan.total)).is_equal_approx(1.05, 0.0001)
	assert_array(plan.flash_at).is_equal([0.7, 0.45])

func test_feint_plan_keeps_the_min_windup_floor() -> void:
	var plan := NaviHabits.feint_plan(0.7, { "stop_at": 0.5, "pause": 0.25, "rewind": 0.1, "min_windup": 0.25 })
	assert_float(float((plan.flash_at as Array)[1])).is_equal_approx(0.25, 0.0001)

func test_chain_delays_step_by_gap() -> void:
	assert_array(NaviHabits.chain_delays(3, 0.28)).is_equal([0.0, 0.28, 0.56])
	assert_array(NaviHabits.chain_delays(0, 0.28)).is_empty()

func test_chain_pick_takes_the_nearest_within_radius() -> void:
	var xs: Array[float] = [900.0, 1100.0, 1050.0, 1500.0]
	# Leader at 1000, r 260, chain of 3: the two nearest of those within reach.
	assert_array(NaviHabits.chain_pick(1000.0, xs, 260.0, 3)).is_equal([2, 0])
	assert_array(NaviHabits.chain_pick(1000.0, xs, 60.0, 3)).is_equal([2])

func test_flank_sides_split_the_pair_round_the_hero() -> void:
	assert_vector(NaviHabits.flank_sides(800.0, 1200.0, 1000.0)).is_equal(Vector2i(-1, 1))
	# Both on the right: the nearer keeps it, the other goes round.
	assert_vector(NaviHabits.flank_sides(1100.0, 1300.0, 1000.0)).is_equal(Vector2i(1, -1))
	assert_vector(NaviHabits.flank_sides(1300.0, 1100.0, 1000.0)).is_equal(Vector2i(-1, 1))

func test_flank_x_stays_inside_the_floor() -> void:
	assert_float(NaviHabits.flank_x(1000.0, -1, 160.0, 0.0, 2000.0)).is_equal(840.0)
	assert_float(NaviHabits.flank_x(100.0, -1, 160.0, 40.0, 2000.0)).is_equal(40.0)

func test_lead_point_f6_example_and_cap() -> void:
	var p := Vector2(500, 600)
	# F6 example: 300 px/s × 0.7 s = 210 px ahead.
	assert_vector(NaviHabits.lead_point(p, Vector2(300, 0), 0.7, 260.0, true)).is_equal_approx(Vector2(710, 600), Vector2(0.01, 0.01))
	assert_vector(NaviHabits.lead_point(p, Vector2(-600, 0), 0.7, 260.0, true)).is_equal_approx(Vector2(240, 600), Vector2(0.01, 0.01))
	assert_vector(NaviHabits.lead_point(p, Vector2(300, 0), 0.7, 260.0, false)).is_equal(p)

func test_dodge_room_refuses_a_hop_into_the_wall() -> void:
	assert_bool(NaviHabits.dodge_room(1000.0, 1, 140.0, 40.0, 2000.0)).is_true()
	assert_bool(NaviHabits.dodge_room(100.0, -1, 140.0, 40.0, 2000.0)).is_false()

func test_dodge_wants_a_facing_close_swing_and_a_free_body() -> void:
	assert_bool(NaviHabits.dodge_wants(1100.0, 1000.0, 1, 190.0, false, 0.0, 0.1, 0.4)).is_true()
	assert_bool(NaviHabits.dodge_wants(1100.0, 1000.0, -1, 190.0, false, 0.0, 0.1, 0.4)).is_false()
	assert_bool(NaviHabits.dodge_wants(1300.0, 1000.0, 1, 190.0, false, 0.0, 0.1, 0.4)).is_false()
	assert_bool(NaviHabits.dodge_wants(1100.0, 1000.0, 1, 190.0, true, 0.0, 0.1, 0.4)).is_false()
	assert_bool(NaviHabits.dodge_wants(1100.0, 1000.0, 1, 190.0, false, 1.0, 0.1, 0.4)).is_false()
	assert_bool(NaviHabits.dodge_wants(1100.0, 1000.0, 1, 190.0, false, 0.0, 0.5, 0.4)).is_false()

func test_rage_due_only_for_the_last_of_three() -> void:
	assert_bool(NaviHabits.rage_due(1, 3, 3)).is_true()
	assert_bool(NaviHabits.rage_due(1, 2, 3)).is_false()
	assert_bool(NaviHabits.rage_due(2, 4, 3)).is_false()

# ---------------- feint (виток 1) ----------------

## Winds the balvan up `n` times in reach; returns the wind-up times seen,
## then its own wind-up (scaled by the виток step) last.
func _balvan_winds(n: int) -> Array[float]:
	var e: Balvan = auto_free(EnemyFixtures.make(Balvan.new(), EnemyFixtures.balvan(), 1, Vector2(1000, G)))
	var out: Array[float] = []
	for i in n:
		e.st = "walk"
		e.cd = 0.0
		e._feint_cd = 0.0
		e.think(DT, Vector2(950, G))
		out.append(e.t)
	out.append(e.stat("wind"))
	return out

func test_feint_off_at_vitok_0() -> void:
	var winds := _balvan_winds(30)
	assert_float(winds.pop_back()).is_equal_approx(0.7, 0.0001)
	for t in winds:
		assert_float(t).is_equal_approx(0.7, 0.0001)

func test_feint_on_at_vitok_1() -> void:
	Navi.level = 1
	var winds := _balvan_winds(30)
	var wind: float = winds.pop_back()
	var plan := NaviHabits.feint_plan(wind, _p("feint"))
	assert_bool(winds.any(func(t: float) -> bool: return is_equal_approx(t, float(plan.total)))).is_true()
	assert_bool(winds.any(func(t: float) -> bool: return is_equal_approx(t, wind))).is_true()
	assert_bool(winds.all(func(t: float) -> bool: return is_equal_approx(t, wind) or is_equal_approx(t, float(plan.total)))).is_true()

func test_feint_flashes_twice_before_the_real_swing() -> void:
	Navi.level = 1
	var e: Balvan = auto_free(EnemyFixtures.make(Balvan.new(), EnemyFixtures.balvan(), 1, Vector2(1000, G)))
	var plan := NaviHabits.feint_plan(0.7, _p("feint"))
	e.st = "wind"
	e.t = float(plan.total)
	e._feint_marks = (plan.flash_at as Array).duplicate()
	var flashes := 0
	var was := 0.0
	while e.st == "wind":
		e.think(DT, Vector2(950, G))
		e._navi_tick(DT)
		if e.navi_flash > was:
			flashes += 1
		was = e.navi_flash
	assert_int(flashes).is_equal(2)
	assert_str(e.st).is_equal("swing")

# ---------------- chain_leap (виток 2) ----------------

func _chain() -> Array[Shishiga]:
	var out: Array[Shishiga] = []
	for x: float in [1000.0, 1080.0, 1160.0]:
		out.append(_spawn(Shishiga.new(), EnemyFixtures.shishiga(), x) as Shishiga)
	for s in out:
		s.st = "walk"
	return out

func test_chain_leap_off_at_vitok_0() -> void:
	var c := _chain()
	c[0].cd = 0.0
	c[0].think(DT, Vector2(900, G))
	assert_str(c[0].st).is_equal("crouch")
	assert_float(c[1].navi_wait).is_equal(0.0)
	assert_float(c[2].navi_wait).is_equal(0.0)

func test_chain_leap_on_at_vitok_2_crouches_in_turn() -> void:
	Navi.level = 2
	var c := _chain()
	c[0].cd = 0.0
	c[0].think(DT, Vector2(900, G))
	var gap := float(_p("chain_leap").gap)
	assert_str(c[0].st).is_equal("crouch")
	assert_float(c[1].navi_wait).is_equal_approx(gap, 0.0001)
	assert_float(c[2].navi_wait).is_equal_approx(gap * 2.0, 0.0001)
	# The member crouches when its turn comes.
	for i in roundi(gap / DT) + 1:
		c[1]._navi_busy(DT)
	assert_str(c[1].st).is_equal("crouch")

# ---------------- flank (виток 2) ----------------

func _wolves() -> Array[Wolf]:
	var row: Dictionary = Tune.row("enemies", "wolf").duplicate()
	var a := _spawn(Wolf.new(), row, 1150.0) as Wolf
	var b := _spawn(Wolf.new(), row, 1250.0) as Wolf
	a.st = "run"
	b.st = "run"
	a.cd = 0.0
	return [a, b]

func test_flank_off_at_vitok_0() -> void:
	var p := _wolves()
	p[0].think(DT, Vector2(1000, G))
	assert_str(p[0].st).is_equal("crouch")
	assert_str(p[1].st).is_equal("run")

func test_flank_on_at_vitok_2_splits_the_pair() -> void:
	Navi.level = 2
	var p := _wolves()
	p[0].think(DT, Vector2(1000, G))
	assert_str(p[0].st).is_equal("flank")
	assert_str(p[1].st).is_equal("flank")
	var dx := float(_p("flank").side_dx)
	assert_float(p[0].flank_x).is_equal(1000.0 + dx)
	assert_float(p[1].flank_x).is_equal(1000.0 - dx)
	# Arrived, each stands `hold` s (the second sync_gap longer) before the bite.
	p[0].position.x = p[0].flank_x
	p[0].think(DT, Vector2(1000, G))
	assert_str(p[0].st).is_equal("crouch")
	assert_float(p[0].t).is_equal_approx(float(_p("flank").hold), 0.0001)
	assert_int(p[0].face).is_equal(-1)

# ---------------- pair_charge (виток 2) ----------------

func _rams() -> Array[Crawler]:
	var a := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1100.0) as Crawler
	var b := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1250.0) as Crawler
	a.st = "walk"
	b.st = "walk"
	a.cd = 0.0
	b.cd = 99.0
	return [a, b]

func test_pair_charge_off_at_vitok_0() -> void:
	var r := _rams()
	r[0].think(DT, Vector2(900, G))
	assert_str(r[0].st).is_equal("wind")
	assert_float(r[1].navi_wait).is_equal(0.0)

func test_pair_charge_on_at_vitok_2_second_follows_later() -> void:
	Navi.level = 2
	var r := _rams()
	r[0].think(DT, Vector2(900, G))
	var gap := float(_p("pair_charge").follow_gap)
	assert_float(r[1].navi_wait).is_equal_approx(gap, 0.0001)
	for i in roundi(gap / DT) + 1:
		r[1]._navi_busy(DT)
	assert_str(r[1].st).is_equal("wind")
	assert_int(r[1].face).is_equal(-1)

# ---------------- lead_aim (виток 4) ----------------

## Stone launch vx of `n` throws at a hero running right at 300 px/s.
func _throws(n: int) -> Array[float]:
	var e: Thrower = auto_free(EnemyFixtures.make(Thrower.new(), EnemyFixtures.thrower(), 1, Vector2(1000, G)))
	e.target = _hero(600.0, 300.0)
	var out: Array[float] = []
	for i in n:
		e.st = "aim"
		e.t = 0.0
		e.think(DT, e.target.position)
		out.append(snappedf(e.orphan_shots[-1].vel.x, 0.01))
	for s in e.orphan_shots:
		s.free()
	return out

func test_lead_aim_off_at_vitok_0() -> void:
	var vx := _throws(12)
	assert_bool(vx.all(func(v: float) -> bool: return is_equal_approx(v, vx[0]))).is_true()

func test_lead_aim_on_at_vitok_4_mixes_led_and_straight_throws() -> void:
	Navi.level = 4
	var vx := _throws(12)
	var straight: float = vx.min()
	var led: float = vx.max()
	assert_float(led).is_greater(straight)
	assert_bool(vx.all(func(v: float) -> bool: return is_equal_approx(v, straight) or is_equal_approx(v, led))).is_true()

# ---------------- death_echo (виток 8) ----------------

func _kill(e: Enemy, finisher: bool = false) -> void:
	var h := Hit.make(Hit.Kind.STRIKE, 9999.0, e.position.x - 10.0, 0.0)
	h.finisher = finisher
	e.hurt(h)
	if e.navi_down >= 0.0:
		# Law 13 (виток 13+): the body lies glowing; a second blow finishes it.
		e.hurt(Hit.make(Hit.Kind.STRIKE, 1.0, e.position.x - 10.0, 0.0))
	# A death without a world keeps its flying part here: free it with the test.
	for part in e.orphan_parts:
		auto_free(part)

func test_death_echo_off_at_vitok_0() -> void:
	var e := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1000.0)
	_kill(e)
	assert_float(e.echo_t).is_less(0.0)

func test_death_echo_on_at_vitok_8_glows_then_leaves_a_bog() -> void:
	Navi.level = 8
	var e := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1000.0)
	_kill(e)
	assert_float(e.echo_t).is_equal_approx(float(_p("death_echo").warn), 0.0001)
	assert_bool(e._navi_echo_tick(DT)).is_true()
	assert_bool(e._navi_echo_tick(1.0)).is_false()
	var bog := e.navi_left as NaviBog
	assert_object(bog).is_not_null()
	assert_float(bog.half * 2.0).is_equal(float(_p("death_echo").puddle_w))
	assert_float(bog.slowed(100.0, Vector2(1000, G))).is_equal_approx(100.0 * float(_p("death_echo").puddle_slow), 0.001)
	assert_float(bog.slowed(100.0, Vector2(1300, G))).is_equal(100.0)
	bog.free()

func test_death_echo_cancelled_by_a_finisher() -> void:
	Navi.level = 8
	var e := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1000.0)
	_kill(e, true)
	assert_float(e.echo_t).is_less(0.0)

func test_death_echo_thrower_throws_a_last_weaker_stone() -> void:
	Navi.level = 8
	var e := _spawn(Thrower.new(), EnemyFixtures.thrower(), 1000.0)
	e.target = _hero(700.0)
	_kill(e)
	e._navi_echo_tick(1.0)
	assert_int(e.orphan_shots.size()).is_equal(1)
	var want: float = float(EnemyFixtures.thrower().shot_dmg) * float(_p("death_echo").shot_dmg) * e.dmg_mult()
	assert_float(e.orphan_shots[0].dmg).is_equal_approx(want, 0.001)
	e.orphan_shots[0].free()

# ---------------- dodge (виток 10) ----------------

func _sentry() -> Sentry:
	var e := _spawn(Sentry.new(), EnemyFixtures.sentry(), 1100.0) as Sentry
	e.target = _hero(1000.0)
	e.target.face = 1
	e.st = "walk"
	return e

func test_dodge_off_at_vitok_0() -> void:
	var e := _sentry()
	assert_bool(Events.hero_acted.is_connected(e._navi_hero_acted)).is_false()
	for i in 20:
		Events.hero_acted.emit(&"swing", 1.0)
	assert_float(e.dodge_react).is_less(0.0)

func test_dodge_on_at_vitok_10_hops_back_after_the_head_up() -> void:
	Navi.level = 10
	var e := _sentry()
	assert_bool(Events.hero_acted.is_connected(e._navi_hero_acted)).is_true()
	for i in 30:
		if e.dodge_react >= 0.0:
			break
		Events.hero_acted.emit(&"swing", 1.0)
	var b := _p("dodge")
	assert_float(e.dodge_react).is_equal_approx(float(b.react), 0.0001)
	var n := 0
	while e.dodge_react >= 0.0:
		e._navi_busy(DT)
		n += 1
	assert_float(n * DT).is_greater_equal(float(b.react))
	e._navi_busy(DT)
	assert_float(e.vel.x).is_equal_approx(float(b.hop_dx) / float(b.hop_time), 0.01)

func test_dodge_never_in_a_wind_up() -> void:
	Navi.level = 10
	var e := _sentry()
	e.st = "bash"
	for i in 30:
		Events.hero_acted.emit(&"swing", 1.0)
	assert_float(e.dodge_react).is_less(0.0)

# ---------------- last_rage (виток 13) ----------------

func _three() -> Array[Balvan]:
	var out: Array[Balvan] = []
	for x: float in [900.0, 1000.0, 1100.0]:
		var e := _spawn(Balvan.new(), EnemyFixtures.balvan(), x, 0) as Balvan
		out.append(e)
	return out

func test_last_rage_off_at_vitok_0() -> void:
	var b := _three()
	_kill(b[0])
	_kill(b[1])
	assert_bool(b[2].raging_last).is_false()
	assert_float(b[2].stat("wind")).is_equal(0.7)

func test_last_rage_on_at_its_vitok_for_the_last_only() -> void:
	Navi.level = int(Navi.behaviour("last_rage").from)
	var b := _three()
	var r := _p("last_rage")
	var wind := b[2].stat("wind")
	_kill(b[0])
	assert_bool(b[2].raging_last).is_false()
	_kill(b[1])
	assert_bool(b[2].raging_last).is_true()
	assert_float(b[2].rage_roar).is_equal_approx(float(r.roar), 0.0001)
	assert_float(b[2].stat("wind")).is_equal_approx(NaviHabits.floored_wind(wind, float(r.wind_mult), float(r.min_windup)), 0.0001)
	assert_str(String(b[2].stats.eye)).is_equal(String(r.eye))
	# The roar holds it; after it, it moves ×speed_mult.
	assert_bool(b[2]._navi_busy(DT)).is_true()
	b[2].rage_roar = 0.0
	assert_float(b[2]._navi_speed()).is_equal_approx(float(r.speed_mult), 0.0001)

func test_last_rage_not_in_a_room_of_two() -> void:
	Navi.level = int(Navi.behaviour("last_rage").from)
	var a := _spawn(Balvan.new(), EnemyFixtures.balvan(), 900.0, 0)
	var b := _spawn(Balvan.new(), EnemyFixtures.balvan(), 1000.0, 0)
	_kill(a)
	assert_bool(b.raging_last).is_false()
