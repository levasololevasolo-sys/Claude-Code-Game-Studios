## Late laws on the enemies (design/gdd/navi-turns.md laws 13 and 20, §3.7,
## AC 13): the rise of a fallen body (any hit in the 2 s window finishes it,
## else it rises once with 40% hp, a finisher stops it), the ambush under the
## floor (hidden, untouchable, rises by distance / time / a hit), and the
## mini-bosses' виток hp, damage and new move. Off at виток 0.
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

func _spawn(e: Enemy, row: Dictionary, x: float) -> Enemy:
	EnemyFixtures.make(e, row, 1, Vector2(x, G))
	e.visible = false
	_room.add_child(e)
	return e

func _hero(x: float) -> Player:
	var p: Player = auto_free(Player.new())
	p.position = Vector2(x, G)
	return p

func _kill(e: Enemy, finisher: bool = false) -> void:
	var h := Hit.make(Hit.Kind.STRIKE, 9999.0, e.position.x - 10.0, 0.0)
	h.finisher = finisher
	e.hurt(h)
	for part in e.orphan_parts:
		auto_free(part)

func _tick(e: Enemy, seconds: float) -> void:
	var n := int(ceil(seconds / DT))
	for i in n:
		e._navi_late_tick(DT)

func _rise_p() -> Dictionary:
	return Navi.behaviour("rise_again")

# ---------------- law 13 ----------------

func test_rise_off_below_vitok_13() -> void:
	Navi.level = 12
	var e := _spawn(Sentry.new(), EnemyFixtures.sentry(), 1000.0)
	_kill(e)
	assert_bool(e.dead).is_true()
	assert_float(e.navi_down).is_less(0.0)

func test_fallen_body_lies_glowing_then_rises_once_with_40_percent() -> void:
	Navi.level = 13
	var e := _spawn(Sentry.new(), EnemyFixtures.sentry(), 1000.0)
	_kill(e)
	assert_bool(e.dead).is_false()
	assert_float(e.navi_down).is_equal_approx(float(_rise_p().down_time), 0.0001)
	_tick(e, float(_rise_p().down_time) + 0.05)
	assert_float(e.navi_down).is_less(0.0)
	assert_float(e.hp).is_equal_approx(e.max_hp * float(_rise_p().rise_hp), 0.001)
	_tick(e, float(_rise_p().rise_wind) + 0.05)
	assert_float(e.navi_rise).is_equal(0.0)
	assert_float(e.rotation).is_equal(0.0)
	# The second death is for good.
	_kill(e)
	assert_bool(e.dead).is_true()

func test_any_hit_on_the_glowing_body_kills_it_for_good() -> void:
	Navi.level = 13
	var e := _spawn(Sentry.new(), EnemyFixtures.sentry(), 1000.0)
	_kill(e)
	_tick(e, 1.0)
	e.hurt(Hit.make(Hit.Kind.STRIKE, 0.1, e.position.x - 10.0, 0.0))
	assert_bool(e.dead).is_true()
	assert_float(e.navi_down).is_less(0.0)

func test_a_finisher_kill_stops_the_rise() -> void:
	Navi.level = 13
	var e := _spawn(Sentry.new(), EnemyFixtures.sentry(), 1000.0)
	_kill(e, true)
	assert_bool(e.dead).is_true()
	assert_float(e.navi_down).is_less(0.0)

func test_kinds_without_the_habit_die_at_once() -> void:
	Navi.level = 20
	var e := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1000.0)
	_kill(e)
	assert_bool(e.dead).is_true()

# ---------------- law 20 ----------------

func test_hidden_one_is_untouchable_and_a_hit_wakes_it() -> void:
	Navi.level = 20
	var e := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1000.0)
	e.ambush_hide()
	assert_bool(e.navi_hidden).is_true()
	var hp0 := e.hp
	assert_float(e.hurt(Hit.make(Hit.Kind.STRIKE, 50.0, 900.0, 0.0))).is_equal(0.0)
	assert_float(e.hp).is_equal(hp0)
	assert_bool(e.navi_hidden).is_false()
	assert_float(e.navi_emerge).is_equal_approx(float(Navi.behaviour("ambush").rise_warn), 0.0001)

func test_hidden_one_rises_when_the_hero_comes_near() -> void:
	Navi.level = 20
	var p := Navi.behaviour("ambush")
	var e := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1000.0)
	e.target = _hero(1000.0 - float(p.trigger_r) - 60.0)
	e.ambush_hide()
	_tick(e, 0.5)
	assert_bool(e.navi_hidden).is_true()
	e.target.position.x = 1000.0 - float(p.trigger_r) + 10.0
	_tick(e, DT)
	assert_bool(e.navi_hidden).is_false()
	_tick(e, float(p.rise_warn) + 0.05)
	assert_float(e.navi_emerge).is_equal(0.0)
	assert_vector(e.scale).is_equal(Vector2.ONE)
	assert_float(e.cd).is_greater_equal(float(p.first_attack_delay))

func test_hidden_one_rises_after_max_hide() -> void:
	Navi.level = 20
	var p := Navi.behaviour("ambush")
	var e := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1000.0)
	e.target = _hero(200.0)
	e.ambush_hide()
	_tick(e, float(p.max_hide) - 0.2)
	assert_bool(e.navi_hidden).is_true()
	_tick(e, 0.3)
	assert_bool(e.navi_hidden).is_false()

func test_hidden_one_is_no_target_of_the_hero() -> void:
	Navi.level = 20
	var e := _spawn(Crawler.new(), EnemyFixtures.crawler(), 1000.0)
	e.ambush_hide()
	var hr := e.hurt_rect()
	assert_float(hr.size.y).is_less(e.h * 0.5)

# ---------------- mini-bosses (F7) ----------------

func _mb(id: String) -> MiniBoss:
	var tbl := Tune.table(MiniBossRules.TABLE)
	var e := MiniBoss.make_mb(id)
	e.tier = int(MiniBossRules.row(tbl, id).tier)
	e.beaten_before = 0
	e.room_w = 2200.0
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = 5
	e.position = Vector2(1100, G)
	e.setup()
	return auto_free(e)

func test_mini_boss_hp_and_damage_scale_by_their_own_step() -> void:
	var base := _mb("leshy")
	var hp0 := base.max_hp
	var dm0 := base.dmg_mult()
	Navi.level = 10
	var e := _mb("leshy")
	var m := Navi.mini_mult_at("leshy", 10, Navi.table())
	assert_float(e.max_hp).is_equal_approx(hp0 * float(m.hp), 0.01)
	assert_float(e.dmg_mult()).is_equal_approx(dm0 * float(m.dmg), 0.0001)

func test_mini_boss_new_move_only_from_move_from() -> void:
	for id in ["vodyanoy", "leshy", "metelitsa", "solovey", "viy"]:
		var row := NaviLateLaws.mini_row(id, Navi.table())
		var mid := String((row.move as Dictionary).id)
		Navi.level = int(row.move_from) - 1
		var a := _mb(id)
		assert_bool((a.stats.moves as Dictionary).has(mid)).is_false()
		Navi.level = int(row.move_from)
		var b := _mb(id)
		assert_bool((b.stats.moves as Dictionary).has(mid)).is_true()
		for p in [1, 2]:
			assert_bool(mid in MiniBoss.move_ids(b.stats.phases, p)).is_true()

func test_mini_boss_trophy_row_is_not_scaled() -> void:
	Navi.level = 20
	var e := _mb("vodyanoy")
	var row := MiniBossRules.row(Tune.table(MiniBossRules.TABLE), "vodyanoy")
	assert_dict(e.stats.trophy).is_equal(row.trophy)

func test_krug_lays_a_root_ring_with_one_gap_round_the_hero() -> void:
	Navi.level = 6
	var e := _mb("leshy")
	e.target = _hero(1000.0)
	e.start_move("lesh_n_krug", Vector2(1000, G))
	assert_str(e.st).is_equal("navi_w")
	e.t = 0.0
	e.think(DT, Vector2(1000, G))
	var n := int(e.mv.ring_n)
	assert_int(e.hazards.filter(func(h: Dictionary) -> bool: return h.kind == "mzone").size()).is_equal(n - 1)

func test_veki_darkens_and_burns_a_grounded_open_hero() -> void:
	Navi.level = 16
	var e := _mb("viy")
	var p := _hero(1500.0)
	e.target = p
	e.think(DT, p.position)  # place the slabs
	e.start_move("viy_n_veki", p.position)
	assert_float(e.light_cap()).is_greater(0.0)
	e.t = 0.0
	var hp0 := p.hp
	e.think(DT, p.position)
	assert_bool(e.veki_hit).is_true()
	assert_float(p.hp).is_less(hp0)

func test_peresvist_sends_two_low_rings() -> void:
	Navi.level = 13
	var e := _mb("solovey")
	e.target = _hero(1500.0)
	e.start_move("sol_n_peresvist", Vector2(1500, G))
	e.t = 0.0
	e.think(DT, Vector2(1500, G))
	var rings := e.hazards.filter(func(h: Dictionary) -> bool: return h.kind == "mline" and h.look == "ring")
	assert_int(rings.size()).is_equal(int(e.mv.rings))
	assert_float(float(rings[0].h)).is_equal(float(e.mv.ring_h))
