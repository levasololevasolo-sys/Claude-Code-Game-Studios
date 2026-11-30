## Навьи стадии боссов (design/gdd/navi-turns.md §3.6, F4, AC 9): the stage
## maths (hp shares, remapped marks, stage marks, Закон Нави), the stage lists by
## виток, identity on виток 0, the move lists of Омутница / Лихо Навье / Навья
## Яга, and a boss entering its stage and playing its three moves.
extends GdUnitTestSuite

const G: float = 640.0
const STAGE_BOSSES: Array[String] = ["kikimora", "likho", "yaga"]

static func _tbl(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % name))

var _runs: int = 0

## A veteran's boss: the novice first-boss discount (balance pass 4,
## ThreatBudget.novice_boss) is out of these tests.
func before_test() -> void:
	_runs = Game.meta.runs
	Game.meta.runs = 10

func after_test() -> void:
	Navi.level = 0
	Game.meta.runs = _runs

func _boss(id: String, level: int, p_seed: int = 7) -> LairBoss:
	Navi.level = level
	var e := LairBoss.make(id)
	e.beaten_before = 0
	e.clears = 0
	e.stats = (_tbl("bosses")[id] as Dictionary).duplicate(true)
	e.tier = 1
	e.room_w = 2200.0
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = p_seed
	e.position = Vector2(1300, G)
	e.setup()
	return auto_free(e)

## Hits the boss for `dmg` with a plain strike (gates off).
func _hit(e: LairBoss, dmg: float) -> void:
	e.gate_off = true
	var h := Hit.make(Hit.Kind.STRIKE, dmg, e.position.x - 50.0, 0.0)
	e.hurt(h)
	e.summon_queue.clear()

# ---------------- pure maths ----------------

func test_share_sum_of_no_stages_is_zero() -> void:
	assert_float(NaviStage.share_sum([])).is_equal(0.0)
	assert_float(NaviStage.hp_mult([])).is_equal(1.0)

func test_kikimora_marks_match_f4_example() -> void:
	var rows := Navi.boss_stages_at("kikimora", 3, _tbl("navi"))
	var m := NaviStage.marks([0.67, 0.34], rows)
	assert_int(m.size()).is_equal(3)
	assert_float(float(m[0])).is_equal_approx(0.746, 0.001)
	assert_float(float(m[1])).is_equal_approx(0.492, 0.001)
	assert_float(float(m[2])).is_equal_approx(0.231, 0.001)
	assert_float(NaviStage.hp_mult(rows)).is_equal_approx(1.3, 0.0001)

func test_koschei_two_stages_marks_match_f4_example() -> void:
	var rows := Navi.boss_stages_at("koschei", 19, _tbl("navi"))
	assert_int(rows.size()).is_equal(2)
	var sm := NaviStage.stage_marks(rows)
	# F4 with the balance pass 6 shares 0.15 + 0.08 (s = 0.23): (s2 + s1)/(1 + s), s2/(1 + s).
	assert_float(float(sm[0])).is_equal_approx(0.23 / 1.23, 0.001)
	assert_float(float(sm[1])).is_equal_approx(0.08 / 1.23, 0.001)
	assert_float(NaviStage.hp_mult(rows)).is_equal_approx(1.23, 0.0001)

func test_marks_without_stages_are_unchanged() -> void:
	assert_array(NaviStage.marks([0.67, 0.34], [])).is_equal([0.67, 0.34])
	assert_float(NaviStage.remap_mark(0.5, 0.0)).is_equal(0.5)

func test_stage_of_phase_counts_from_after_the_old_marks() -> void:
	assert_int(NaviStage.stage_of(3, 2)).is_equal(0)
	assert_int(NaviStage.stage_of(4, 2)).is_equal(1)
	assert_int(NaviStage.stage_of(5, 2)).is_equal(2)

func test_stage_lists_by_vitok() -> void:
	var t := _tbl("navi")
	for id in STAGE_BOSSES:
		assert_int(Navi.boss_stages_at(id, 2, t).size()).is_equal(0)
		assert_int(Navi.boss_stages_at(id, 3, t).size()).is_equal(1)
	assert_int(Navi.boss_stages_at("morena", 3, t).size()).is_equal(0)
	assert_int(Navi.boss_stages_at("morena", 7, t).size()).is_equal(1)
	assert_int(Navi.boss_stages_at("koschei", 11, t).size()).is_equal(1)
	assert_int(Navi.boss_stages_at("koschei", 19, t).size()).is_equal(2)

func test_law_of_navi_speeds_stages_from_15_only() -> void:
	var t := _tbl("navi")
	var row: Dictionary = Navi.boss_stages_at("kikimora", 3, t)[0]
	assert_float(NaviStage.fast_at(row, 3, t)).is_equal_approx(1.45, 0.0001)
	assert_float(NaviStage.rest_at(row, 14, t)).is_equal_approx(0.9, 0.0001)
	assert_float(NaviStage.fast_at(row, 15, t)).is_equal_approx(1.45 * 1.15, 0.0001)
	assert_float(NaviStage.rest_at(row, 15, t)).is_equal_approx(0.9 * 0.8, 0.0001)

func test_each_stage_has_three_moves_with_weights() -> void:
	var t := _tbl("navi")
	var want := {
		"kikimora": ["kik_n_whirl", "kik_n_reeds", "kik_n_drown"],
		"likho": ["likho_n_eclipse", "likho_n_twin_gaze", "likho_n_woe_rain"],
		"yaga": ["yaga_n_hut_call", "yaga_n_broom_ring", "yaga_n_cauldron"],
	}
	for id: String in want:
		var row: Dictionary = Navi.boss_stages_at(id, 3, t)[0]
		assert_array(NaviStage.move_ids(row)).is_equal(want[id])
		assert_int(NaviStage.weights(row).size()).is_equal(3)
		for m: Dictionary in row.moves:
			assert_float(float(m.wind)).is_greater_equal(float(_tbl("bosses")[id].min_windup))

# ---------------- bosses ----------------

func test_vitok_zero_boss_is_unchanged() -> void:
	for id in STAGE_BOSSES:
		var e := _boss(id, 0)
		var row: Dictionary = _tbl("bosses")[id]
		assert_float(e.max_hp).is_equal(float(row.hp))
		assert_array(e.stats.phase_marks).is_equal(row.phase_marks)
		assert_int(e.last_phase()).is_equal(3)
		assert_bool(e.stage_rows.is_empty()).is_true()

func test_vitok_three_adds_a_last_phase_at_the_share_mark() -> void:
	for id in STAGE_BOSSES:
		var e := _boss(id, 3)
		var share := float((_tbl("navi").boss_stages[id] as Array)[0].hp_share)
		assert_int(e.stage_rows.size()).is_equal(1)
		assert_int(e.last_phase()).is_equal(4)
		assert_float(e.stage_mark(1)).is_equal_approx(share / (1.0 + share), 0.0001)

func test_apply_stages_multiplies_hp_by_one_plus_share() -> void:
	# виток's own hp step is another multiplier (Navi.mult); this is the stage part only
	for id in STAGE_BOSSES:
		var e := _boss(id, 0)
		var rows := Navi.boss_stages_at(id, 3, _tbl("navi"))
		var before := e.max_hp
		e.apply_stages(rows)
		assert_float(e.max_hp).is_equal_approx(before * (1.0 + float(rows[0].hp_share)), 0.01)
		assert_float(e.hp).is_equal(e.max_hp)

func test_crossing_the_stage_mark_enters_the_stage() -> void:
	var e := _boss("kikimora", 3)
	_hit(e, e.max_hp * (1.0 - e.stage_mark(1)) + 1.0)
	assert_int(e.phase).is_equal(4)
	assert_int(e.stage_i).is_equal(1)
	assert_str(e.st).is_equal("roar")
	assert_str(e.line).is_equal(String((_tbl("navi").boss_stages.kikimora as Array)[0].line))

func test_break_finishes_only_in_the_stage() -> void:
	var e := _boss("likho", 3)
	e.finisher_on = true
	_hit(e, e.max_hp * 0.7)
	assert_int(e.phase).is_equal(3)
	assert_bool(e.on_break()).is_false()

func test_stage_plays_all_three_moves_and_no_old_attacks() -> void:
	for id in STAGE_BOSSES:
		var e := _boss(id, 3, 11)
		_hit(e, e.max_hp * (1.0 - e.stage_mark(1)) + 1.0)
		e.attack_log.clear()
		var hero := Vector2(900, G)
		for i in roundi(60.0 / EnemyFixtures.DT):
			hero.x = 700.0 + 500.0 * sin(i * EnemyFixtures.DT * 0.7)
			e.think(EnemyFixtures.DT, hero)
		var ids := NaviStage.move_ids(Navi.boss_stages_at(id, 3, _tbl("navi"))[0])
		for m in ids:
			assert_bool(m in e.attack_log).override_failure_message("%s never played %s: %s" % [id, m, e.attack_log]).is_true()
		for a in e.attack_log:
			assert_bool(String(a) in ids).override_failure_message("%s played %s in the stage" % [id, a]).is_true()
