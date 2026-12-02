## Boss finishers (src/enemies/boss_finisher.gd, assets/data/finishers.json):
## row merge, beat order, letterbox, kneel/death progress, body fade, and that
## every lair boss has its own finisher with a known style.
extends GdUnitTestSuite

const STYLES: Array[String] = ["moonstone", "stake", "effigy", "heads", "needle"]
const BOSSES: Array[String] = ["kikimora", "likho", "morena", "gorynych", "koschei"]

static func tbl() -> Dictionary:
	return {
		"defaults": { "reach": 190, "kneel_k": 0.4, "prompt": "[E] Добить" },
		"kikimora": { "style": "moonstone", "title": "Куриный бог", "reach": 150, "beats": { "prop": 0.5, "strike": 2.0, "burst": 2.2, "end": 5.0 } },
	}

func test_row_for_own_row_overrides_defaults() -> void:
	var r := BossFinisher.row_for(tbl(), "kikimora")
	assert_float(float(r.reach)).is_equal(150.0)
	assert_float(float(r.kneel_k)).is_equal(0.4)
	assert_str(String(r.style)).is_equal("moonstone")
	assert_str(String(r.id)).is_equal("kikimora")

func test_row_for_unknown_boss_gets_generic_style() -> void:
	var r := BossFinisher.row_for(tbl(), "nobody")
	assert_str(String(r.style)).is_equal("generic")
	assert_bool((r.beats as Dictionary).has("end")).is_true()
	assert_str(String(r.prompt)).is_equal("[E] Добить")

func test_row_for_does_not_change_the_table() -> void:
	var t := tbl()
	var r := BossFinisher.row_for(t, "kikimora")
	r.reach = 1
	assert_float(float(t.kikimora.reach)).is_equal(150.0)

func test_beats_crossed_in_time_order() -> void:
	var beats := { "end": 5.0, "strike": 2.0, "prop": 0.5, "burst": 2.2 }
	assert_array(BossFinisher.beats_crossed(beats, 0.0, 2.1)).is_equal(["prop", "strike"])
	assert_array(BossFinisher.beats_crossed(beats, 2.1, 6.0)).is_equal(["burst", "end"])

func test_beats_crossed_fires_each_beat_once() -> void:
	var beats := { "strike": 1.0 }
	assert_array(BossFinisher.beats_crossed(beats, 0.0, 1.0)).is_equal(["strike"])
	assert_array(BossFinisher.beats_crossed(beats, 1.0, 1.5)).is_empty()

func test_bar_k_slides_in_and_out() -> void:
	assert_float(BossFinisher.bar_k(0.0, 0.4, 5.0)).is_equal(0.0)
	assert_float(BossFinisher.bar_k(0.2, 0.4, 5.0)).is_equal_approx(0.5, 0.001)
	assert_float(BossFinisher.bar_k(3.0, 0.4, 5.0)).is_equal(1.0)
	assert_float(BossFinisher.bar_k(5.2, 0.4, 5.0)).is_equal_approx(0.5, 0.001)
	assert_float(BossFinisher.bar_k(6.0, 0.4, 5.0)).is_equal(0.0)

func test_death_progress_holds_the_kneel_until_the_burst() -> void:
	assert_float(BossFinisher.death_progress(0.0, 2.0, 1.0, 0.4)).is_equal(0.4)
	assert_float(BossFinisher.death_progress(2.0, 2.0, 1.0, 0.4)).is_equal(0.4)
	assert_float(BossFinisher.death_progress(2.5, 2.0, 1.0, 0.4)).is_equal_approx(0.7, 0.001)
	assert_float(BossFinisher.death_progress(9.0, 2.0, 1.0, 0.4)).is_equal(1.0)

func test_body_alpha_fades_after_the_burst() -> void:
	assert_float(BossFinisher.body_alpha(1.0, 2.0, 1.0)).is_equal(1.0)
	assert_float(BossFinisher.body_alpha(2.5, 2.0, 1.0)).is_equal_approx(0.5, 0.001)
	assert_float(BossFinisher.body_alpha(4.0, 2.0, 1.0)).is_equal(0.0)

func test_every_lair_boss_has_its_own_finisher() -> void:
	var t := Tune.table("finishers")
	var styles: Array[String] = []
	for id in BOSSES:
		var r := BossFinisher.row_for(t, id)
		assert_str(String(r.style)).is_not_equal("generic")
		assert_bool(STYLES.has(String(r.style))).is_true()
		assert_bool(styles.has(String(r.style))).is_false()
		styles.append(String(r.style))
		var b: Dictionary = r.beats
		assert_bool(b.has("strike") and b.has("burst") and b.has("end")).is_true()
		assert_float(float(b.strike)).is_less(float(b.burst))
		assert_float(float(b.burst)).is_less(float(b.end))
		assert_str(String(r.title)).is_not_empty()
		assert_str(String(r.hint)).is_not_empty()

func test_finisher_sfx_ids_exist_in_the_sound_table() -> void:
	var sounds: Dictionary = Tune.table("audio").get("sounds", {})
	var t := Tune.table("finishers")
	for id in BOSSES:
		for k: String in (t[id].sfx as Dictionary):
			assert_bool(sounds.has(String(t[id].sfx[k]))).override_failure_message("%s sfx %s" % [id, t[id].sfx[k]]).is_true()

## Playtest 2026-11-30: Водяной's finisher was the generic stand-in. Every
## mini-boss of mini_bosses.json has a scene of its own, with sounds that exist.
func test_every_mini_boss_has_its_own_finisher() -> void:
	var t := Tune.table("finishers")
	var sounds: Dictionary = Tune.table("audio").get("sounds", {})
	var mbs: Dictionary = Tune.table("mini_bosses")
	var styles: Array[String] = []
	for id: String in mbs:
		if not mbs[id] is Dictionary or not (mbs[id] as Dictionary).has("moves"):
			continue
		var r := BossFinisher.row_for(t, id)
		assert_str(String(r.style)).override_failure_message("%s has no finisher of its own" % id).is_not_equal("generic")
		assert_bool(styles.has(String(r.style))).override_failure_message("%s shares style %s" % [id, r.style]).is_false()
		styles.append(String(r.style))
		var b: Dictionary = r.beats
		assert_float(float(b.strike)).is_less(float(b.burst))
		assert_float(float(b.burst)).is_less(float(b.end))
		assert_str(String(r.title)).is_not_empty()
		var sfx: Dictionary = r.get("sfx", {})
		for k: String in sfx:
			assert_bool(sounds.has(String(sfx[k]))).override_failure_message("%s sfx %s" % [id, sfx[k]]).is_true()

func test_busy_is_false_without_a_tree() -> void:
	assert_bool(BossFinisher.busy(null)).is_false()

func _boss() -> LairBoss:
	var e := LairBoss.new()
	e.boss_id = "kikimora"
	e.beaten_before = 0
	e.clears = 0
	e.tier = 1
	e.room_w = 2200.0
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = 7
	e.position = Vector2(1300, 640)
	e.setup()
	return auto_free(e)

## Hits the boss into its last phase: one phase change a blow, each ward let end.
func _to_last(b: LairBoss) -> void:
	var n := 0
	while b.phase < b.last_phase() and n < 10:
		b.hurt(Hit.make(Hit.Kind.STRIKE, b.max_hp * 0.85, b.position.x - 10.0, 0.0))
		b.shift_end = -1.0
		n += 1

func test_on_break_before_the_last_phase_does_nothing() -> void:
	var b := _boss()
	b.hurt(Hit.make(Hit.Kind.STRIKE, b.max_hp * 0.6, b.position.x - 10.0, 0.0))
	assert_int(b.phase).is_less(b.last_phase())
	assert_bool(b.on_break()).is_false()
	assert_bool(b.dead).is_false()

func test_on_break_in_the_last_phase_kneels_her() -> void:
	var b := _boss()
	_to_last(b)
	assert_int(b.phase).is_equal(b.last_phase())
	assert_bool(b.on_break()).is_true()
	assert_bool(b.dead).is_true()

func test_on_break_with_finishers_off_does_nothing() -> void:
	var b := _boss()
	b.finisher_on = false
	_to_last(b)
	assert_bool(b.on_break()).is_false()

func test_zoom_eases_in_and_back_out() -> void:
	assert_float(BossFinisher.zoom_at(0.0, 1.5, 0.6, 5.0, 0.4)).is_equal(1.0)
	assert_float(BossFinisher.zoom_at(2.0, 1.5, 0.6, 5.0, 0.4)).is_equal(1.5)
	assert_float(BossFinisher.zoom_at(5.4, 1.5, 0.6, 5.0, 0.4)).is_equal(1.0)

func test_cache_x_is_a_share_of_the_room_inside_the_margin() -> void:
	assert_float(FinisherCache.cache_x(2000.0, 0.1, 140.0)).is_equal(200.0)
	assert_float(FinisherCache.cache_x(2000.0, 0.0, 140.0)).is_equal(140.0)
	assert_float(FinisherCache.cache_x(2000.0, 1.0, 140.0)).is_equal(1860.0)

func test_in_reach_checks_distance_and_floor() -> void:
	assert_bool(FinisherCache.in_reach(Vector2(300, 640), Vector2(200, 640), 120.0)).is_true()
	assert_bool(FinisherCache.in_reach(Vector2(330, 640), Vector2(200, 640), 120.0)).is_false()
	assert_bool(FinisherCache.in_reach(Vector2(200, 400), Vector2(200, 640), 120.0)).is_false()

func test_every_lair_boss_has_a_cache_with_its_weapon() -> void:
	var t := Tune.table("finishers")
	for id in BOSSES:
		var c: Dictionary = BossFinisher.row_for(t, id).get("cache", {})
		assert_bool(c.is_empty()).override_failure_message("%s has no cache" % id).is_false()
		for k: String in ["base", "item", "prompt", "need", "take_line"]:
			assert_str(String(c.get(k, ""))).override_failure_message("%s cache.%s" % [id, k]).is_not_empty()
		for k: String in ["base", "base_open", "item"]:
			if c.has(k):
				assert_bool(ResourceLoader.exists(String(c[k]))).override_failure_message("%s cache.%s %s" % [id, k, c[k]]).is_true()
		var x := float(c.get("x_k", 0.12))
		assert_float(x).is_between(0.0, 1.0)

func test_finisher_waits_for_the_weapon_from_the_cache() -> void:
	var b := _boss()
	var f: BossFinisher = auto_free(BossFinisher.new())
	f.boss = b
	assert_bool(f.has_item()).is_true()
	var c: FinisherCache = auto_free(FinisherCache.new())
	b.cache = c
	assert_bool(f.has_item()).is_false()
	c.taken = true
	assert_bool(f.has_item()).is_true()

# ---------------- pass 6: the hero stays inside a narrow arena ----------------

## Горыныч is a giant (w wider than half his 1280 px arena): the finisher mark
## at his edge fell outside the room and the hero stuck at x 1494 below the
## floor (bot run, balance pass 6).
func test_finisher_mark_of_a_giant_stays_inside_the_arena() -> void:
	var x := BossFinisher.stand_x(787.0, 1.0, 1300.0, 107.0, 0.6, 1280.0)
	assert_float(x).is_between(40.0, 1240.0)

func test_finisher_mark_flips_to_the_side_with_room() -> void:
	# no room on the right of a boss at 1100: the hero stands on his left
	var x := BossFinisher.stand_x(1100.0, 1.0, 200.0, 100.0, 0.6, 1280.0)
	assert_float(x).is_equal_approx(1100.0 - (100.0 + 60.0), 0.001)

func test_finisher_mark_with_room_is_unchanged() -> void:
	var x := BossFinisher.stand_x(600.0, -1.0, 200.0, 100.0, 0.6, 2200.0)
	assert_float(x).is_equal_approx(600.0 - 160.0, 0.001)

func test_finisher_mark_without_a_room_width_is_unchanged() -> void:
	var x := BossFinisher.stand_x(600.0, 1.0, 200.0, 100.0, 0.6, 0.0)
	assert_float(x).is_equal_approx(760.0, 0.001)

## The hero died while the boss knelt: the lair (and the boss) went away but the
## finisher, a child of the World, waited on into the next run with its prompt
## at the old spot (the bot walked into the wall at x 14 after it, pass 6).
func test_waiting_finisher_of_a_gone_boss_frees_itself() -> void:
	var f := BossFinisher.new()
	f.state = "wait"
	f.boss = null
	f._physics_process(1.0 / 60.0)
	assert_bool(f.is_queued_for_deletion()).is_true()
	f.free()
