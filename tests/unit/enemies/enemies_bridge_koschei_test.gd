## Own moves of the location 4-5 kinds (design/gdd/bestiary.md §3.5, package 17):
## the pure rules (BridgeKoscheiRules, DebtMark) and each kind's state machine
## on its real enemies.json row.
extends GdUnitTestSuite

const G: float = 640.0
const DT: float = EnemyFixtures.DT

func _make(script: GDScript, kind: String, at: Vector2 = Vector2(1000, G)) -> Enemy:
	var e: Enemy = auto_free(EnemyFixtures.make(script.new(), Tune.row("enemies", kind).duplicate(), 4, at))
	return e

func _free_shots(e: Enemy) -> void:
	for s in e.orphan_shots:
		if s is PuddleShot:
			for f in (s as PuddleShot).orphan_puddles:
				f.free()
			(s as PuddleShot).orphan_puddles.clear()
		s.free()
	e.orphan_shots.clear()

# ---------------- pure rules ----------------

func test_behind_and_in_front() -> void:
	assert_bool(BridgeKoscheiRules.behind(100.0, 1, 0.0, 150.0)).is_true()
	assert_bool(BridgeKoscheiRules.behind(100.0, 1, -100.0, 150.0)).is_false()
	assert_bool(BridgeKoscheiRules.behind(100.0, 1, 200.0, 150.0)).is_false()
	assert_bool(BridgeKoscheiRules.in_front(100.0, 1, 200.0, 140.0)).is_true()
	assert_bool(BridgeKoscheiRules.in_front(100.0, -1, 200.0, 140.0)).is_false()

func test_link_pick_takes_most_hurt_ally_in_reach_not_another_imp() -> void:
	var allies := [
		{ "pos": Vector2(100, 0), "hp": 5.0, "max_hp": 10.0, "kind": "polkan", "dead": false },
		{ "pos": Vector2(120, 0), "hp": 1.0, "max_hp": 10.0, "kind": "anchutka", "dead": false },
		{ "pos": Vector2(900, 0), "hp": 1.0, "max_hp": 10.0, "kind": "shulikun", "dead": false },
		{ "pos": Vector2(50, 0), "hp": 2.0, "max_hp": 10.0, "kind": "shulikun", "dead": false },
		{ "pos": Vector2(60, 0), "hp": 10.0, "max_hp": 10.0, "kind": "balvan", "dead": false },
	]
	assert_int(BridgeKoscheiRules.link_pick(Vector2.ZERO, allies, 350.0, "anchutka")).is_equal(3)
	assert_int(BridgeKoscheiRules.link_pick(Vector2.ZERO, [allies[4]], 350.0, "anchutka")).is_equal(-1)

func test_link_breaks_on_hero_body_or_distance() -> void:
	var hero := Rect2(190, -80, 40, 80)
	assert_bool(BridgeKoscheiRules.link_broken(Vector2(0, -40), Vector2(300, -40), hero, 350.0)).is_true()
	assert_bool(BridgeKoscheiRules.link_broken(Vector2(0, -40), Vector2(300, -40), Rect2(500, -80, 40, 80), 350.0)).is_false()
	assert_bool(BridgeKoscheiRules.link_broken(Vector2(0, -40), Vector2(400, -40), Rect2(), 350.0)).is_true()

func test_link_heal_never_above_max() -> void:
	assert_float(BridgeKoscheiRules.link_heal(50.0, 100.0, 0.04)).is_equal_approx(4.0, 0.001)
	assert_float(BridgeKoscheiRules.link_heal(98.0, 100.0, 0.04)).is_equal_approx(2.0, 0.001)

func test_hook_tip_stops_at_reach_and_catches() -> void:
	assert_float(BridgeKoscheiRules.hook_tip(0.0, 1, 0.1, 900.0, 260.0)).is_equal_approx(90.0, 0.001)
	assert_float(BridgeKoscheiRules.hook_tip(0.0, -1, 1.0, 900.0, 260.0)).is_equal_approx(-260.0, 0.001)
	assert_bool(BridgeKoscheiRules.hook_caught(200.0, -40.0, 20.0, Rect2(190, -80, 40, 80))).is_true()
	assert_bool(BridgeKoscheiRules.hook_caught(150.0, -40.0, 20.0, Rect2(190, -80, 40, 80))).is_false()

func test_pull_step_stops_short() -> void:
	assert_float(BridgeKoscheiRules.pull_step(300.0, 0.0, 640.0, 0.1, 50.0)).is_equal_approx(236.0, 0.001)
	assert_float(BridgeKoscheiRules.pull_step(60.0, 0.0, 640.0, 0.1, 50.0)).is_equal_approx(50.0, 0.001)
	assert_float(BridgeKoscheiRules.pull_step(40.0, 0.0, 640.0, 0.1, 50.0)).is_equal_approx(40.0, 0.001)

func test_watched_when_hero_faces_the_statue() -> void:
	assert_bool(BridgeKoscheiRules.watched(500.0, 300.0, 1)).is_true()
	assert_bool(BridgeKoscheiRules.watched(500.0, 300.0, -1)).is_false()
	assert_bool(BridgeKoscheiRules.watched(100.0, 300.0, -1)).is_true()

func test_pile_breakers_and_reassembly_limit() -> void:
	assert_bool(BridgeKoscheiRules.pile_breaks(Hit.Kind.STRIKE, false, false)).is_false()
	assert_bool(BridgeKoscheiRules.pile_breaks(Hit.Kind.STRIKE, false, true)).is_true()
	assert_bool(BridgeKoscheiRules.pile_breaks(Hit.Kind.SLAM, false, false)).is_true()
	assert_bool(BridgeKoscheiRules.pile_breaks(Hit.Kind.FLARE, false, false)).is_true()
	assert_bool(BridgeKoscheiRules.pile_breaks(Hit.Kind.STRIKE, true, false)).is_true()
	assert_bool(BridgeKoscheiRules.reassembles(1, 2, false)).is_true()
	assert_bool(BridgeKoscheiRules.reassembles(2, 2, false)).is_false()
	assert_bool(BridgeKoscheiRules.reassembles(0, 2, true)).is_false()

func test_ricochet_flips_the_hit_axis_and_path_bounces() -> void:
	assert_vector(BridgeKoscheiRules.ricochet(Vector2(3, 4), true)).is_equal(Vector2(-3, 4))
	assert_vector(BridgeKoscheiRules.ricochet(Vector2(3, 4), false)).is_equal(Vector2(3, -4))
	var wall := func(p: Vector2) -> bool: return p.x > 300.0
	var path := BridgeKoscheiRules.ricochet_path(Vector2.ZERO, Vector2(1, 0), 1, 500.0, 10.0, wall)
	# out to the wall, back after the bounce
	assert_bool(path.size() >= 3).is_true()
	assert_float(path[path.size() - 1].x).is_less(300.0)

func test_home_turns_at_most_the_rate() -> void:
	var v := BridgeKoscheiRules.home(Vector2(100, 0), Vector2.ZERO, Vector2(0, 100), PI / 2.0, 0.1)
	assert_float(v.angle()).is_equal_approx(PI / 20.0, 0.001)
	assert_float(v.length()).is_equal_approx(100.0, 0.001)

func test_steal_and_return() -> void:
	assert_int(BridgeKoscheiRules.steal_amount(100, 0.12, 5, 40)).is_equal(12)
	assert_int(BridgeKoscheiRules.steal_amount(1000, 0.12, 5, 40)).is_equal(40)
	assert_int(BridgeKoscheiRules.steal_amount(3, 0.12, 5, 40)).is_equal(3)
	assert_int(BridgeKoscheiRules.steal_amount(0, 0.12, 5, 40)).is_equal(0)
	assert_int(BridgeKoscheiRules.steal_return(12, 1.5)).is_equal(18)

func test_debt_mark_is_taken_once_and_fades() -> void:
	var p: Node = auto_free(Node.new())
	assert_float(DebtMark.take(p)).is_equal(1.0)
	DebtMark.lay(p, 2.0, 5.0, null)
	assert_bool(DebtMark.owes(p)).is_true()
	assert_float(DebtMark.take(p)).is_equal(2.0)
	assert_float(DebtMark.take(p)).is_equal(1.0)
	DebtMark.lay(p, 2.0, 0.5, null)
	assert_bool(DebtMark.tick(p, 0.3)).is_true()
	assert_bool(DebtMark.tick(p, 0.3)).is_false()
	assert_bool(DebtMark.owes(p)).is_false()

func test_debt_is_forgiven_with_its_keeper_only() -> void:
	var p: Node = auto_free(Node.new())
	var a: Node = auto_free(Node.new())
	var b: Node = auto_free(Node.new())
	DebtMark.lay(p, 2.0, 5.0, a)
	DebtMark.forgive(p, b)
	assert_bool(DebtMark.owes(p)).is_true()
	DebtMark.forgive(p, a)
	assert_bool(DebtMark.owes(p)).is_false()

# ---------------- kinds ----------------

func test_every_location_4_5_kind_runs_its_own_script() -> void:
	for kind: String in ["zmeyonysh", "letavets", "polkan", "ognevitsa", "anchutka", "shulikun",
			"bone_warrior", "bone_archer", "vran", "kladovik", "statue", "kostnik"]:
		var e: Enemy = auto_free(EnemyRoster.make(kind))
		e.setup()
		assert_str(e.kind_id).override_failure_message(kind).is_equal(kind)
		assert_object(e.get_script()).override_failure_message(kind).is_equal(EnemyRoster.KINDS[kind])

func test_every_own_state_has_a_drawn_sheet() -> void:
	var kinds: Dictionary = DrawnEnemyVisual.registry().get("kinds", {})
	var own := { "letavets": ["drop_w", "downed"], "polkan": ["poke_w", "poke", "kick_w", "kick"],
		"ognevitsa": ["ember_w"], "shulikun": ["hook_w", "hook", "pull"], "vran": ["flee"],
		"kladovik": ["debt_w", "keys_w"], "statue": ["frozen"], "kostnik": ["pile", "rise", "swing_w", "swing"] }
	for kind: String in own:
		var states: Dictionary = (kinds[kind] as Dictionary).states
		for s: String in own[kind]:
			assert_bool(states.has(s)).override_failure_message("%s.%s" % [kind, s]).is_true()

func test_zmeyonysh_spit_leaves_a_puddle_on_the_floor() -> void:
	var e := _make(Zmeyonysh, "zmeyonysh") as Zmeyonysh
	e.face = -1
	e.cd = 0.0
	var hero := Vector2(750, G)
	e.think(DT, hero)
	assert_str(e.st).is_equal("aim")
	EnemyFixtures.time_in_state(e, hero, 2.0)
	assert_int(e.orphan_shots.size()).is_equal(1)
	var s := e.orphan_shots[0] as PuddleShot
	assert_object(s).is_not_null()
	for i in 240:
		if s.life <= 0.0:
			break
		s.step(DT)
	assert_bool(s.laid).is_true()
	assert_int(s.orphan_puddles.size()).is_equal(1)
	assert_float(s.orphan_puddles[0].half).is_equal(60.0)
	_free_shots(e)

func test_letavets_drops_an_ember_straight_down_over_the_hero() -> void:
	var e := _make(Letavets, "letavets", Vector2(1000, G - 260)) as Letavets
	e.drop_cd = 0.0
	var hero := Vector2(1050, G)
	e.think(DT, hero)
	assert_str(e.st).is_equal("drop_w")
	EnemyFixtures.time_in_state(e, hero, 2.0)
	assert_int(e.orphan_shots.size()).is_equal(1)
	assert_float(e.orphan_shots[0].vel.x).is_equal(0.0)
	assert_float(e.orphan_shots[0].vel.y).is_greater(0.0)
	_free_shots(e)

func test_letavets_knocked_down_by_its_parried_ember() -> void:
	var e := _make(Letavets, "letavets", Vector2(1000, G - 260)) as Letavets
	var hit := Hit.make(Hit.Kind.PROJECTILE, 1.0, 1000.0, 0.0)
	hit.source = auto_free(Player.new())
	e._after_hurt(hit)
	assert_str(e.st).is_equal("downed")
	assert_bool(e.flies).is_false()
	assert_float(e.contact_damage()).is_equal(0.0)

func test_letavets_patrol_turns_past_the_hero() -> void:
	assert_int(Letavets.patrol_dir(1300.0, 1000.0, 1, 240.0)).is_equal(-1)
	assert_int(Letavets.patrol_dir(1200.0, 1000.0, 1, 240.0)).is_equal(1)
	assert_int(Letavets.patrol_dir(700.0, 1000.0, -1, 240.0)).is_equal(1)

func test_polkan_kicks_a_hero_behind_without_turning() -> void:
	var e := _make(Polkan, "polkan") as Polkan
	e.face = 1
	e.cd = 0.0
	e.think(DT, Vector2(900, G))
	assert_str(e.st).is_equal("kick_w")
	assert_int(e.face).is_equal(1)
	assert_float(EnemyFixtures.time_in_state(e, Vector2(900, G), 2.0)).is_equal_approx(e.stat("kick_w"), DT + 0.001)
	assert_str(e.st).is_equal("kick")

func test_polkan_pokes_a_hero_in_front() -> void:
	var e := _make(Polkan, "polkan") as Polkan
	e.face = 1
	e.cd = 0.0
	e.think(DT, Vector2(1120, G))
	assert_str(e.st).is_equal("poke_w")

func test_ognevitsa_lets_go_a_homing_ember_at_most_two() -> void:
	var e := _make(Ognevitsa, "ognevitsa") as Ognevitsa
	e.cd = 99.0
	e.push_cd = 99.0
	var hero := Vector2(600, G)
	for n in 3:
		e.ember_cd = 0.0
		e.think(DT, hero)
		if n < 2:
			assert_str(e.st).is_equal("ember_w")
			EnemyFixtures.time_in_state(e, hero, 2.0)
		else:
			assert_str(e.st).is_not_equal("ember_w")
	assert_int(e.orphan_shots.size()).is_equal(2)
	assert_object(e.orphan_shots[0] as HomingEmber).is_not_null()
	_free_shots(e)

func test_anchutka_threads_and_heals_a_hurt_ally() -> void:
	var a := _make(Anchutka, "anchutka") as Anchutka
	var ally := _make(Balvan, "shulikun", Vector2(1200, G))
	ally.hp = ally.max_hp * 0.5
	a.allies = [ally]
	a.link_cd = 0.0
	a.think(DT, Vector2(500, G))
	assert_object(a.link_to).is_same(ally)
	var before := ally.hp
	for i in 40:
		a.think(DT, Vector2(500, G))
	assert_float(ally.hp).is_greater(before)
	a.snap(false)
	assert_object(a.link_to).is_null()
	assert_float(a.link_cd).is_equal(a.stat("link_cd"))

func test_shulikun_throws_the_hook_at_a_hero_out_of_swing_reach() -> void:
	var e := _make(Shulikun, "shulikun") as Shulikun
	e.face = -1
	e.cd = 0.0
	e.hook_cd = 0.0
	var hero := Vector2(800, G)
	e.think(DT, hero)
	assert_str(e.st).is_equal("hook_w")
	EnemyFixtures.time_in_state(e, hero, 2.0)
	assert_str(e.st).is_equal("hook")
	for i in 6:
		e.think(DT, hero)
	assert_float(e.tip_x()).is_less(e.position.x - 50.0)

func test_bone_warrior_swing_is_not_broken_by_blows() -> void:
	var e := _make(BoneWarrior, "bone_warrior") as BoneWarrior
	e.st = "bash"
	e.t = 0.5
	var hit := Hit.make(Hit.Kind.STRIKE, 1.0, 900.0, 400.0)
	hit.stun = 1.0
	hit.finisher = true
	e.hurt(hit)
	assert_str(e.st).is_equal("bash")
	assert_float(e.t).is_equal(0.5)
	assert_float(e.stun).is_equal(0.0)
	assert_float(e.kb).is_equal(0.0)
	assert_float(e.hp).is_less(e.max_hp)

func test_bone_archer_looses_a_bouncing_arrow() -> void:
	var e := _make(BoneArcher, "bone_archer") as BoneArcher
	e.face = -1
	e.cd = 0.0
	var hero := Vector2(600, G)
	e.think(DT, hero)
	assert_str(e.st).is_equal("aim")
	EnemyFixtures.time_in_state(e, hero, 2.0)
	assert_int(e.orphan_shots.size()).is_equal(1)
	var s := e.orphan_shots[0] as RicochetShot
	assert_object(s).is_not_null()
	assert_int(s.bounces).is_equal(int(e.stat("arrow_bounces")))
	assert_float(s.grav).is_equal(0.0)
	assert_float(s.vel.length()).is_equal_approx(e.stat("arrow_speed"), 0.01)
	_free_shots(e)

func test_vran_snatches_embers_and_gives_them_back_with_a_bonus() -> void:
	var e := _make(Vran, "vran", Vector2(1000, G - 240)) as Vran
	assert_int(e.snatch(100)).is_equal(12)
	assert_str(e.st).is_equal("flee")
	assert_int(e.give_back()).is_equal(18)
	assert_int(e.carried).is_equal(0)

func test_vran_gets_away_after_flee_time() -> void:
	var e := _make(Vran, "vran", Vector2(1000, G - 240)) as Vran
	e.room_w = 2000.0
	e.snatch(100)
	for i in roundi(e.stat("flee_time") / DT) + 2:
		e.think(DT, Vector2(900, G))
	assert_str(e.st).is_equal("hover")
	assert_int(e.lost).is_equal(12)
	assert_int(e.carried).is_equal(0)

func test_kladovik_winds_up_the_debt_only_with_a_hero() -> void:
	var e := _make(Kladovik, "kladovik") as Kladovik
	e.cd = 99.0
	e.debt_cd = 0.0
	e.think(DT, Vector2(700, G))
	# no hero node in a bare test: nobody to put in debt
	assert_str(e.st).is_equal("walk")

func test_kladovik_swings_keys_close_up() -> void:
	var e := _make(Kladovik, "kladovik") as Kladovik
	e.cd = 0.0
	e.debt_cd = 99.0
	e.think(DT, Vector2(950, G))
	assert_str(e.st).is_equal("keys_w")
	EnemyFixtures.time_in_state(e, Vector2(950, G), 2.0)
	assert_str(e.st).is_equal("swipe")

func test_statue_freezes_when_watched_and_slides_when_not() -> void:
	var e := _make(Statue, "statue") as Statue
	e.cd = 99.0
	e.look_face = 1  # hero at x 600 looks right, at the statue
	e.think(DT, Vector2(600, G))
	assert_str(e.st).is_equal("frozen")
	assert_float(e.vel.x).is_equal(0.0)
	e.look_face = -1
	e.think(DT, Vector2(600, G))
	assert_str(e.st).is_equal("walk")
	assert_float(e.vel.x).is_equal(-e.stat("slide"))

func test_statue_blow_cancelled_when_the_hero_turns() -> void:
	var e := _make(Statue, "statue") as Statue
	e.cd = 0.0
	e.look_face = -1
	e.think(DT, Vector2(920, G))
	assert_str(e.st).is_equal("poke_wind")
	e.look_face = 1
	e.think(DT, Vector2(920, G))
	assert_str(e.st).is_equal("frozen")

func test_kostnik_falls_apart_and_gets_up_twice_then_dies() -> void:
	var e := _make(Kostnik, "kostnik") as Kostnik
	var plain := Hit.make(Hit.Kind.STRIKE, 999.0, 900.0, 0.0)
	e.hurt(plain)
	assert_bool(e.dead).is_false()
	assert_str(e.st).is_equal("pile")
	# a plain blow on the pile does not finish it
	e.hurt(Hit.make(Hit.Kind.STRIKE, 5.0, 900.0, 0.0))
	assert_bool(e.dead).is_false()
	for i in roundi((e.stat("pile_time") + e.stat("rise_time")) / DT) + 2:
		e.think(DT, Vector2(500, G))
	assert_int(e.reassembled).is_equal(1)
	assert_float(e.hp).is_equal_approx(e.max_hp * e.stat("reassemble_hp"), 0.01)
	e.hurt(plain)
	for i in roundi((e.stat("pile_time") + e.stat("rise_time")) / DT) + 2:
		e.think(DT, Vector2(500, G))
	assert_int(e.reassembled).is_equal(2)
	e.hurt(plain)
	assert_bool(e.dead).is_true()

func test_kostnik_pile_broken_by_a_slam() -> void:
	var e := _make(Kostnik, "kostnik") as Kostnik
	e.hurt(Hit.make(Hit.Kind.STRIKE, 999.0, 900.0, 0.0))
	assert_str(e.st).is_equal("pile")
	e.hurt(Hit.make(Hit.Kind.SLAM, 5.0, 900.0, 0.0))
	assert_bool(e.dead).is_true()
