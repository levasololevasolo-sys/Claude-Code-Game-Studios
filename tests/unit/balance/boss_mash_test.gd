extends GdUnitTestSuite
## Boss mash fix (2026-12-01): standing at a boss and mashing attack must not
## win. The player beat Кикимора and Лихо that way: a boss's standing body did
## not hurt (contact_idle_mult 0), each blow staggered it (boss_stun_mult 0.3)
## and nothing punished a hero who stayed close. Tuning boss_crowd_*,
## boss_hit_stun_mult, boss_contact_idle_mult.

class SpyHero extends Player:
	var got := 0.0
	func hurt(hit: Hit) -> float:
		got += hit.dmg
		return hit.dmg

func _boss(spy: Player) -> LairBoss:
	var lb := LairBoss.new()
	lb.stats = {"dmg": 10.0, "contact_mult": 1.0, "lunge_contact_mult": 1.0, "w": 100, "h": 100}
	lb.w = 100
	lb.h = 100
	lb.st = "idle"
	lb.introduced = true
	lb.target = spy
	lb.position = Vector2(500, 500)
	return lb

func test_boss_standing_body_hurts_the_hero_touching_it() -> void:
	# Arrange: an idle boss and a hero inside its body
	var spy := SpyHero.new()
	var lb := _boss(spy)
	spy.position = Vector2(500, 500)
	# Act
	lb._touch_hero()
	# Assert: contact 10 x boss_contact_idle_mult
	assert_float(spy.got).is_equal_approx(10.0 * Tune.f("boss_contact_idle_mult"), 0.01)
	assert_float(spy.got).is_greater(0.0)
	lb.free()
	spy.free()

func test_ordinary_blow_does_not_stagger_a_boss() -> void:
	assert_float(Tune.f("boss_hit_stun_mult")).is_equal(0.0)

func test_hero_next_to_the_box_is_crowding() -> void:
	var r := Rect2(450, 400, 100, 100)  # feet at y 500
	assert_bool(LairBoss.crowded(r, Vector2(560, 500), 90.0)).is_true()
	assert_bool(LairBoss.crowded(r, Vector2(400, 500), 90.0)).is_true()

func test_hero_beyond_the_pad_is_not_crowding() -> void:
	var r := Rect2(450, 400, 100, 100)
	assert_bool(LairBoss.crowded(r, Vector2(641, 500), 90.0)).is_false()

func test_off_map_box_is_never_crowded() -> void:
	# Горыныч with no head lying: hurt_rect() is far off the map
	var r := Rect2(-100000.0, -100000.0, 1.0, 1.0)
	assert_bool(LairBoss.crowded(r, Vector2(-100000.0, -100000.0), 90.0)).is_false()

func test_crowd_count_falls_twice_as_fast_when_the_hero_leaves() -> void:
	assert_float(LairBoss.crowd_step(1.0, 0.1, true, 1.6, false).x).is_equal_approx(1.1, 0.0001)
	assert_float(LairBoss.crowd_step(1.0, 0.1, false, 1.6, false).x).is_equal_approx(0.8, 0.0001)

func test_crowd_stomp_waits_for_a_gap_between_moves() -> void:
	assert_float(LairBoss.crowd_step(1.6, 0.1, true, 1.6, false).y).is_equal(0.0)
	assert_float(LairBoss.crowd_step(1.6, 0.1, true, 1.6, true).y).is_equal(1.0)

func test_crowd_stomp_comes_anyway_well_past_the_count() -> void:
	assert_float(LairBoss.crowd_step(4.1, 0.1, true, 1.6, false).y).is_equal(1.0)

func test_hero_staying_close_starts_a_stomp_a_stagger_cannot_stop() -> void:
	# Arrange: an idle boss, the hero at its side, the boss staggered
	var spy := SpyHero.new()
	var lb := _boss(spy)
	spy.position = Vector2(570, 500)
	lb.stun = 0.5
	var need := Tune.f("boss_crowd_time")
	# Act: stand there for the crowd time
	var started := false
	var ticks := 0
	while not started and ticks < int((need + 1.0) * 60.0):
		started = lb._pre_behave(1.0 / 60.0)
		ticks += 1
	# Assert: the stomp winds after about the crowd time and clears the stagger
	assert_bool(started).is_true()
	assert_float(ticks / 60.0).is_between(need - 0.05, need + 0.05)
	assert_float(lb.crowd_w).is_greater(0.0)
	assert_float(lb.stun).is_equal(0.0)
	lb.free()
	spy.free()

func test_hero_who_steps_away_gets_no_stomp() -> void:
	var spy := SpyHero.new()
	var lb := _boss(spy)
	spy.position = Vector2(900, 500)
	var started := false
	for i in 300:
		started = started or lb._pre_behave(1.0 / 60.0)
	assert_bool(started).is_false()
	lb.free()
	spy.free()

func test_stomp_hits_a_hero_on_the_ground_in_the_zone() -> void:
	assert_bool(LairBoss.stomp_hits(Vector2(600, 500), true, 500.0, 220.0, 500.0)).is_true()

func test_jump_clears_the_stomp() -> void:
	assert_bool(LairBoss.stomp_hits(Vector2(600, 450), false, 500.0, 220.0, 500.0)).is_false()

func test_stomp_misses_a_hero_outside_the_zone() -> void:
	assert_bool(LairBoss.stomp_hits(Vector2(721, 500), true, 500.0, 220.0, 500.0)).is_false()

func test_phase_change_clears_the_boss_shots_in_the_air() -> void:
	# path to 9 F.7: 2 honest deaths a series to a Кикимора throw landing in her roar
	# Arrange: a world node with one of her shots and one of another enemy's
	var parent: Node = auto_free(Node.new())
	var lb := LairBoss.new()
	var other := LairBoss.new()
	var mine := EnemyShot.new()
	mine.source = lb
	var theirs := EnemyShot.new()
	theirs.source = other
	parent.add_child(mine)
	parent.add_child(theirs)
	# Act
	var n := lb.clear_shots_in(parent)
	# Assert: only hers go
	assert_int(n).is_equal(1)
	assert_bool(mine.is_queued_for_deletion()).is_true()
	assert_bool(theirs.is_queued_for_deletion()).is_false()
	lb.free()
	other.free()
