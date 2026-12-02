## Platform chase pick (design/gdd/enemy-platform-chase.md, PlatformHop): which
## floor a walker hops to toward the hero, by mode, over hand-made level grids.
extends GdUnitTestSuite

const CELL: float = 40.0

## A one-room LevelRoom over `rows` (top row first), never added to the tree.
func _lr(rows: Array) -> LevelRoom:
	var lr: LevelRoom = auto_free(LevelRoom.new())
	lr.cell = CELL
	lr.grid = PackedStringArray(rows)
	lr.rows = rows.size()
	lr.cols = String(rows[0]).length()
	lr.mw = lr.cols
	lr.mh = lr.rows
	lr.level = {"rooms": [{"i": 0, "x": 0, "y": 0, "w": 1, "h": 1}]}
	return lr

## Ground (top y 520), a high ledge on cols 2..7 (top 320) and a one-way plank
## on cols 10..14 (top 400).
func _ledges() -> LevelRoom:
	return _lr([
		"####################",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#.######...........#",
		"#..................#",
		"#.........=====....#",
		"#..................#",
		"#..................#",
		"####################",
	])

## Two floors at top 400 split by a 3-cell pit (bottom 520).
func _pit() -> LevelRoom:
	return _lr([
		"####################",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"########...#########",
		"#######.....########",
		"#######.....########",
		"####################",
	])

func _cfg() -> Dictionary:
	return {
		"enabled": true, "max_rise": 130, "max_drop": 480, "max_gap": 170, "drop_gap": 110,
		"search_cols": 9, "improve_min": 70, "y_weight": 1.5, "arc_extra": 46, "ranged_engage": 420,
		"heavy_weight": 1.8, "ranged_roles": ["thrower", "ranged", "support"], "kinds": {"sosulnik": "none", "rootling": "full"},
	}

func _pick(lr: LevelRoom, from: Vector2, hero: Vector2, mode: String) -> Dictionary:
	return PlatformHop.pick(lr, from, lr.span_at(from), 15.0, 40.0, hero, mode, _cfg())

func test_walker_on_a_ledge_drops_to_the_hero_below() -> void:
	var lr := _ledges()
	var r := _pick(lr, Vector2(180, 320), Vector2(420, 520), "full")
	assert_str(String(r.get("kind", ""))).is_equal("drop")
	assert_float((r.land as Vector2).y).is_equal(520.0)
	# It leaves from its own ledge, toward the hero.
	assert_float((r.takeoff as Vector2).y).is_equal(320.0)
	assert_float((r.land as Vector2).x).is_greater((r.takeoff as Vector2).x)

func test_walker_on_the_ground_jumps_up_onto_the_plank() -> void:
	var lr := _ledges()
	var r := _pick(lr, Vector2(300, 520), Vector2(500, 400), "full")
	assert_str(String(r.get("kind", ""))).is_equal("jump")
	assert_float((r.land as Vector2).y).is_equal(400.0)

func test_a_heavy_walker_never_jumps_up() -> void:
	var lr := _ledges()
	assert_dict(_pick(lr, Vector2(300, 520), Vector2(500, 400), "drop")).is_empty()

func test_a_heavy_walker_still_drops_off_a_ledge() -> void:
	var lr := _ledges()
	var r := _pick(lr, Vector2(180, 320), Vector2(420, 520), "drop")
	assert_str(String(r.get("kind", ""))).is_equal("drop")

func test_a_ledge_higher_than_max_rise_is_out_of_reach() -> void:
	var lr := _ledges()
	# The ledge (top 320) is 200 px over the ground: more than max_rise 130.
	assert_dict(_pick(lr, Vector2(500, 520), Vector2(180, 320), "full")).is_empty()

func test_hero_on_the_same_floor_needs_no_hop() -> void:
	var lr := _ledges()
	assert_dict(_pick(lr, Vector2(300, 520), Vector2(600, 520), "full")).is_empty()

func test_walker_jumps_the_pit_rather_than_falling_in() -> void:
	var lr := _pit()
	var r := _pick(lr, Vector2(200, 400), Vector2(600, 400), "full")
	assert_str(String(r.get("kind", ""))).is_equal("jump")
	assert_float((r.land as Vector2).y).is_equal(400.0)
	assert_float((r.land as Vector2).x).is_greater(440.0)

func test_none_mode_never_hops() -> void:
	var lr := _ledges()
	assert_dict(_pick(lr, Vector2(180, 320), Vector2(420, 520), "none")).is_empty()

func test_a_low_ceiling_blocks_the_jump() -> void:
	var lr := _lr([
		"####################",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#.....###########..#",
		"#..........=====...#",
		"#..................#",
		"#..................#",
		"####################",
	])
	# The plank (top 400) sits right under a solid slab: no room to stand, no way up.
	assert_dict(_pick(lr, Vector2(200, 520), Vector2(520, 400), "full")).is_empty()

func test_the_arc_starts_and_ends_on_its_points_and_rises_between() -> void:
	var a := Vector2(100, 500)
	var b := Vector2(300, 400)
	assert_vector(PlatformHop.arc_point(a, b, 46.0, 0.0)).is_equal(a)
	assert_vector(PlatformHop.arc_point(a, b, 46.0, 1.0)).is_equal(b)
	assert_float(PlatformHop.arc_point(a, b, 46.0, 0.5).y).is_less(400.0)

func test_modes_by_kind() -> void:
	var c := _cfg()
	assert_str(PlatformHop.mode_of("bat", "bat", {}, true, false, 0.6, c)).is_equal("none")
	assert_str(PlatformHop.mode_of("lair", "lair", {}, false, true, 3.0, c)).is_equal("none")
	assert_str(PlatformHop.mode_of("sentry", "sentry", {}, false, false, 1.8, c)).is_equal("drop")
	assert_str(PlatformHop.mode_of("thrower", "thrower", {"role": "thrower"}, false, false, 1.1, c)).is_equal("ranged")
	assert_str(PlatformHop.mode_of("x", "x", {"keep_dx": 400}, false, false, 0.9, c)).is_equal("ranged")
	assert_str(PlatformHop.mode_of("balvan", "balvan", {"role": "plain_swing"}, false, false, 1.2, c)).is_equal("full")
	assert_str(PlatformHop.mode_of("sosulnik", "sosulnik", {}, false, false, 0.8, c)).is_equal("none")
	# A reskin follows its base's entry.
	assert_str(PlatformHop.mode_of("skin", "sosulnik", {}, false, false, 0.8, c)).is_equal("none")

func test_switched_off_table_means_no_chase() -> void:
	var c := _cfg()
	c.enabled = false
	assert_str(PlatformHop.mode_of("balvan", "balvan", {}, false, false, 1.2, c)).is_equal("none")

func test_air_time_is_clamped() -> void:
	var c := {"air_speed": 400.0, "air_min_s": 0.3, "air_max_s": 0.7}
	assert_float(PlatformHop.air_time(10.0, c)).is_equal(0.3)
	assert_float(PlatformHop.air_time(200.0, c)).is_equal(0.5)
	assert_float(PlatformHop.air_time(2000.0, c)).is_equal(0.7)

func test_shipped_table_is_on_and_tells_before_every_hop() -> void:
	var c := PlatformHop.cfg()
	assert_bool(bool(c.get("enabled", false))).is_true()
	assert_float(PlatformHop.tell_time(c, false)).is_greater_equal(0.3)
	assert_float(PlatformHop.tell_time(c, true)).is_greater(PlatformHop.tell_time(c, false))

# ---------------- mini-bosses (Хозяева мест, §3.7) ----------------

## Ground (top 520) and two one-way ledges 120 px up: a narrow one on cols 3..5
## (x 120..240) and a wide one on cols 11..18 (x 440..760).
func _boss_ledges() -> LevelRoom:
	return _lr([
		"######################",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#..===.....========..#",
		"#....................#",
		"#....................#",
		"######################",
	])

func _boss_cfg() -> Dictionary:
	var c := _cfg()
	c["boss"] = {"boss_enabled": true, "mode": "full", "max_rise": 170, "max_gap": 240, "drop_gap": 200,
		"search_cols": 14, "improve_min": 90, "min_floor_k": 1.15, "land_keep": 140, "boss_kinds": {"viy": "drop"}}
	return PlatformHop.boss_cfg_of(c)

func _boss_pick(lr: LevelRoom, from: Vector2, hero: Vector2) -> Dictionary:
	# Водяной's body: 150 x 200.
	return PlatformHop.pick(lr, from, lr.span_at(from), 75.0, 200.0, hero, "full", _boss_cfg())

func test_boss_block_overrides_the_table_and_keeps_the_rest() -> void:
	var c := _boss_cfg()
	assert_float(float(c.max_rise)).is_equal(170.0)
	assert_float(float(c.y_weight)).is_equal(1.5)

func test_mini_boss_mode_comes_from_the_boss_block() -> void:
	var c := _boss_cfg()
	assert_str(PlatformHop.boss_mode_of("vodyanoy", c)).is_equal("full")
	assert_str(PlatformHop.boss_mode_of("viy", c)).is_equal("drop")
	c.boss_enabled = false
	assert_str(PlatformHop.boss_mode_of("vodyanoy", c)).is_equal("none")

func test_ordinary_mode_still_keeps_bosses_put() -> void:
	# A lair boss goes through mode_of, not the boss block: it never hops.
	assert_str(PlatformHop.mode_of("kikimora", "kikimora", {}, false, true, 4.0, _boss_cfg())).is_equal("none")

func test_big_body_jumps_onto_the_wide_ledge_by_the_hero() -> void:
	var lr := _boss_ledges()
	var r := _boss_pick(lr, Vector2(560, 520), Vector2(520, 400))
	assert_str(String(r.get("kind", ""))).is_equal("jump")
	assert_float((r.land as Vector2).y).is_equal(400.0)
	# The whole 150 px body stands on the 440..760 ledge.
	assert_float((r.land as Vector2).x).is_between(440.0 + 75.0, 760.0 - 75.0)

func test_big_body_lands_beside_the_hero_not_on_him() -> void:
	var lr := _boss_ledges()
	# From the left, under the ledge: it lands land_keep px left of the hero.
	var r := _boss_pick(lr, Vector2(560, 520), Vector2(700, 400))
	assert_float((r.land as Vector2).x).is_equal(560.0)
	# The ledge ends 75 px past the hero's left: the keep is clamped into it,
	# still off his head.
	var r2 := _boss_pick(lr, Vector2(400, 520), Vector2(540, 400))
	assert_float((r2.land as Vector2).x).is_equal(515.0)

func test_big_body_does_not_land_on_a_ledge_narrower_than_itself() -> void:
	var lr := _boss_ledges()
	# The hero stands on the 120 px ledge: the 150 px body does not fit there.
	var r := _boss_pick(lr, Vector2(260, 520), Vector2(160, 400))
	assert_float(float((r.land as Vector2).y) if not r.is_empty() else 520.0).is_equal(520.0)
	# An ordinary 30 px walker does jump onto it.
	var small := PlatformHop.pick(lr, Vector2(260, 520), lr.span_at(Vector2(260, 520)), 15.0, 40.0, Vector2(160, 400), "full", _cfg())
	assert_float((small.land as Vector2).y).is_equal(400.0)

func test_big_body_needs_headroom_over_its_whole_width() -> void:
	# A solid lintel 3 rows over the right part of the ledge (cols 13..17):
	# the body's centre column is free, but its right half has no room for 200 px.
	var lr := _lr([
		"######################",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#............#####...#",
		"#....................#",
		"#....................#",
		"#.........=======....#",
		"#....................#",
		"#....................#",
		"######################",
	])
	var r := _boss_pick(lr, Vector2(200, 520), Vector2(480, 400))
	assert_float(float((r.land as Vector2).y) if not r.is_empty() else 520.0).is_equal(520.0)
	# Without the lintel the same hop lands on the ledge.
	var open := _boss_ledges()
	assert_float((_boss_pick(open, Vector2(200, 520), Vector2(480, 400)).land as Vector2).y).is_equal(400.0)

func test_shipped_boss_block_reads_slower_than_a_walker() -> void:
	var c := PlatformHop.cfg()
	var b := PlatformHop.boss_cfg()
	assert_bool(bool(b.get("boss_enabled", false))).is_true()
	assert_float(PlatformHop.tell_time(b, false)).is_greater(PlatformHop.tell_time(c, false))
	assert_float(float(b.cd_s)).is_greater(float(c.cd_s))
	for id in ["vodyanoy", "leshy", "metelitsa", "solovey", "viy"]:
		assert_str(PlatformHop.boss_mode_of(id, b)).is_not_equal("none")
