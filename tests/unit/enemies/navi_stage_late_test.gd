## Навьи стадии, part 2 (design/gdd/navi-turns.md §3.6, F4, edge cases 9-11,
## AC 9): «Зимняя Морена» and «Отрастающие головы» (виток 7), «Кощеево
## царство» (виток 11) and «Смерть в игле» (виток 19). Stage lists by виток,
## виток 0 identity, the entry lines (row line, then the story layer's), each
## stage playing all its moves, and the logic of every new move.
extends GdUnitTestSuite

const G: float = 640.0
const DT: float = 1.0 / 60.0
const LATE: Dictionary = { "morena": 7, "gorynych": 7, "koschei": 11 }
## Head blows Горыныч's stage moves are made of (logged by GorynychBoss._start).
const HEAD_BLOWS: Array[String] = ["bite", "breath", "slam", "cross"]

var _runs: int = 0

## A veteran's boss: the novice first-boss discount (balance pass 4,
## ThreatBudget.novice_boss) is out of these tests.
func before_test() -> void:
	_runs = Game.meta.runs
	Game.meta.runs = 10

func after_test() -> void:
	Navi.level = 0
	Game.meta.runs = _runs

static func _navi() -> Dictionary:
	return Navi.table()

static func _stage_row(id: String, n: int, k: int = 1) -> Dictionary:
	return Navi.boss_stages_at(id, n, _navi())[k - 1]

func _boss(id: String, level: int, p_seed: int = 7) -> LairBoss:
	Navi.level = level
	var e := LairBoss.make(id)
	e.beaten_before = 0
	e.clears = 0
	e.stats = Tune.row("bosses", id).duplicate(true)
	e.tier = 1
	e.room_w = 1280.0 if id == "gorynych" else 2200.0
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = p_seed
	e.position = Vector2(1300 if id != "gorynych" else 760, G)
	e.setup()
	if e is GorynychBoss:
		(e as GorynychBoss)._spawn_heads()
	return auto_free(e)

func _hero(x: float) -> Player:
	var p: Player = auto_free(Player.new())
	p.position = Vector2(x, G)
	p.hp = 500.0
	return p

## Takes the boss into stage `k` with one blow (gates off) and lets the roar end.
func _to_stage(e: LairBoss, k: int = 1) -> void:
	e.gate_off = true
	var h := Hit.make(Hit.Kind.STRIKE, e.hp - e.stage_mark(k) * e.max_hp + 1.0, e.position.x - 50.0, 0.0)
	var n := 0
	while e.stage_i < k and n < 10:  # one phase change a blow (LairBoss.shift_hp)
		e.hurt(h)
		e.shift_end = -1.0  # let the phase ward end
		h = Hit.make(Hit.Kind.STRIKE, e.hp - e.stage_mark(k) * e.max_hp + 1.0, e.position.x - 50.0, 0.0)
		n += 1
	e.gate_off = false
	e.summon_queue.clear()

func _ticks(e: LairBoss, seconds: float, hero: Vector2) -> void:
	for i in roundi(seconds / DT):
		e.think(DT, hero)

## Starts move `id` and ticks until the wind-up is over.
func _fire(e: LairBoss, id: String, hero: Vector2) -> void:
	assert_bool(e.start_stage_move(id, hero)).override_failure_message("no move " + id).is_true()
	var n := 0
	while e.st == "nv_w" and n < 600:
		e.think(DT, hero)
		n += 1

func _meta(n: int) -> MetaState:
	var m := MetaState.new()
	m.wins = n
	m.extra["navi"] = { "max": n, "pick": n }
	return m

# ---------------- tables ----------------

func test_late_stage_lists_by_vitok() -> void:
	var t := _navi()
	assert_int(Navi.boss_stages_at("morena", 6, t).size()).is_equal(0)
	assert_int(Navi.boss_stages_at("morena", 7, t).size()).is_equal(1)
	assert_int(Navi.boss_stages_at("gorynych", 6, t).size()).is_equal(0)
	assert_int(Navi.boss_stages_at("gorynych", 7, t).size()).is_equal(1)
	assert_int(Navi.boss_stages_at("koschei", 10, t).size()).is_equal(0)
	assert_int(Navi.boss_stages_at("koschei", 18, t).size()).is_equal(1)
	var two := Navi.boss_stages_at("koschei", 20, t)
	assert_str(String(two[0].id)).is_equal("koschei_navya")
	assert_str(String(two[1].id)).is_equal("koschei_navya_2")

func test_late_stages_have_their_three_moves_wound_up_fairly() -> void:
	var want := {
		"morena_navya": ["morena_n_ice_forest", "morena_n_triple_mirror", "morena_n_frost_ring"],
		"gorynych_navya": ["gor_n_triple_cross", "gor_n_fire_river", "gor_n_bridge_slam"],
		"koschei_navya": ["kos_n_bone_storm", "kos_n_close_walls", "kos_n_egg"],
		"koschei_navya_2": ["kos_n2_needle", "kos_n2_morena", "kos_n2_last_dash"],
	}
	var rows := [_stage_row("morena", 7), _stage_row("gorynych", 7), _stage_row("koschei", 19, 1), _stage_row("koschei", 19, 2)]
	for r: Dictionary in rows:
		assert_array(NaviStage.move_ids(r)).is_equal(want[String(r.id)])
		var boss := "morena" if String(r.id).begins_with("morena") else ("gorynych" if String(r.id).begins_with("gor") else "koschei")
		for m: Dictionary in r.moves:
			assert_float(float(m.wind)).is_greater_equal(float(Tune.row("bosses", boss).min_windup))
			assert_str(String(m.get("sign", ""))).is_not_empty()

# ---------------- виток 0 and the stage entry ----------------

func test_vitok_zero_late_bosses_are_unchanged() -> void:
	for id: String in LATE:
		var e := _boss(id, 0)
		var row := Tune.row("bosses", id)
		assert_float(e.max_hp).is_equal(float(row.hp))
		assert_array(e.stats.phase_marks).is_equal(BossArena.marks_of(row.phases))
		assert_int(e.last_phase()).is_equal(3)
		assert_bool(e.stage_rows.is_empty()).is_true()
		assert_bool(e.navi_plugged()).is_true()

func test_vitok_below_the_stage_adds_nothing() -> void:
	for id: String in LATE:
		var e := _boss(id, int(LATE[id]) - 1)
		assert_bool(e.stage_rows.is_empty()).override_failure_message(id).is_true()
		assert_int(e.last_phase()).is_equal(3)

## The banner a stage row opens with: its line, or for a chorus row (r4 ТЗ-WR-01,
## line_parts) the first head's part under its name.
func _row_line(row: Dictionary) -> String:
	if row.get("line_parts") is Array:
		return StoryRules.chorus_banner(StoryRules.chorus_parts({ "parts": row.line_parts }, StoryRules.chorus_cfg())[0])
	return String(row.line)
func test_stage_vitok_adds_the_last_phase_and_enters_it() -> void:
	for id: String in LATE:
		var e := _boss(id, int(LATE[id]))
		var row := _stage_row(id, int(LATE[id]))
		assert_int(e.last_phase()).override_failure_message(id).is_equal(4)
		assert_float(e.stage_mark(1)).is_equal_approx(float(row.hp_share) / (1.0 + float(row.hp_share)), 0.0001)
		_to_stage(e)
		assert_int(e.stage_i).override_failure_message(id).is_equal(1)
		assert_str(e.st).is_equal("roar")
		assert_str(e.line).is_equal(_row_line(row))

func test_koschei_19_enters_both_stages_in_order_and_breaks_only_in_the_last() -> void:
	var e := _boss("koschei", 19)
	e.finisher_on = true
	assert_int(e.last_phase()).is_equal(5)
	# balance pass 6: koschei shares 0.15 + 0.07 (pass 3: 0.2 + 0.15), s = 0.22.
	assert_float(e.stage_mark(1)).is_equal_approx(0.22 / 1.22, 0.001)
	assert_float(e.stage_mark(2)).is_equal_approx(0.07 / 1.22, 0.001)
	_to_stage(e, 1)
	assert_str(e.line).is_equal(String(_stage_row("koschei", 19, 1).line))
	assert_bool(e.on_break()).is_false()
	_ticks(e, 2.0, Vector2(900, G))
	_to_stage(e, 2)
	assert_int(e.stage_i).is_equal(2)
	assert_str(String(e.stage_row.id)).is_equal("koschei_navya_2")
	assert_str(e.line).is_equal(String(_stage_row("koschei", 19, 2).line))

func test_stage_entry_says_the_row_line_then_the_story_line() -> void:
	var want := { "morena": "nv_morena_stage_7", "gorynych": "nv_gor_stage_7", "koschei": "nv_kos_stage_11a" }
	var bank := NaviStory.boss_lines()
	for id: String in want:
		var e := _boss(id, int(LATE[id]))
		e.meta_override = _meta(int(LATE[id]))
		_to_stage(e)
		assert_str(e.line).is_equal(_row_line(_stage_row(id, int(LATE[id]))))
		var lore: Dictionary = bank.filter(func(l: Dictionary) -> bool: return String(l.id) == String(want[id]))[0]
		if _stage_row(id, int(LATE[id])).get("line_parts") is Array:
			# r4 ТЗ-WR-01: a chorus entry plays its parts first, the story line queues after them
			var first := String(lore.ru) if not lore.get("parts") is Array else StoryRules.chorus_banner(StoryRules.chorus_parts(lore, StoryRules.chorus_cfg())[0])
			assert_bool(first in e.line_queue).override_failure_message(id).is_true()
			_ticks(e, float(e.stat("line_time")) + e.line_gap * float(e.line_queue.find(first)) + 0.2, Vector2(900, G))
			assert_str(e.line).override_failure_message(id).is_equal(first)
			continue
		assert_str(e.stage_line_next).override_failure_message(id).is_equal(String(lore.ru))
		_ticks(e, float(e.stat("line_time")) + 0.1, Vector2(900, G))
		assert_str(e.line).override_failure_message(id).is_equal(String(lore.ru))
		assert_str(e.stage_line_next).is_empty()

func test_koschei_19_says_the_needle_line_on_its_second_stage() -> void:
	var e := _boss("koschei", 19)
	e.meta_override = _meta(19)
	_to_stage(e, 1)
	assert_array(e.stage_said).is_equal(["nv_kos_stage_11a"])
	_ticks(e, 4.0, Vector2(900, G))
	_to_stage(e, 2)
	assert_array(e.stage_said).is_equal(["nv_kos_stage_11a", "nv_kos_stage_15"])

func test_a_once_stage_line_is_said_only_when_it_is_shown() -> void:
	# review3 logic N7: the lore line waits behind the row's own line; a once
	# line marked said at the stage entry was lost when the fight ended first
	var e := _boss("koschei", 11)
	var m := _meta(14)
	m.story.flags["nv_s12_seen"] = true
	e.meta_override = m
	_to_stage(e)
	assert_str(e.stage_line_next_id).is_equal("nv_kos_stage_11")
	assert_bool(m.story.said.has("nv_kos_stage_11")).is_false()
	_ticks(e, float(e.stat("line_time")) + 0.1, Vector2(900, G))
	assert_bool(m.story.said.has("nv_kos_stage_11")).is_true()
	assert_str(e.stage_line_next_id).is_empty()
	# said once: the next fight gets the repeatable line (review3 engagement B2)
	var e2 := _boss("koschei", 11)
	e2.meta_override = m
	_to_stage(e2)
	assert_str(e2.stage_line_next).is_equal(String(NaviStory.boss_lines().filter(func(l: Dictionary) -> bool: return String(l.id) == "nv_kos_stage_11a")[0].ru))

func test_an_unshown_once_stage_line_comes_back_next_fight() -> void:
	var e := _boss("koschei", 11)
	var m := _meta(14)
	m.story.flags["nv_s12_seen"] = true
	e.meta_override = m
	_to_stage(e)
	# the fight ends before the line's turn: nothing is marked
	assert_bool(m.story.said.has("nv_kos_stage_11")).is_false()
	var e2 := _boss("koschei", 11)
	e2.meta_override = m
	_to_stage(e2)
	assert_str(e2.stage_line_next_id).is_equal("nv_kos_stage_11")

func test_morena_death_line_of_vitok_3_still_plays() -> void:
	var e := _boss("morena", 3)
	e.meta_override = _meta(3)
	var bank := NaviStory.boss_lines()
	var l: Dictionary = bank.filter(func(x: Dictionary) -> bool: return String(x.id) == "nv_morena_death_3")[0]
	assert_str(e.story_line("hero_death")).is_equal(String(l.ru))

func test_late_stages_play_all_their_moves_and_no_old_attacks() -> void:
	var cases := [["morena", 7, 1], ["gorynych", 7, 1], ["koschei", 11, 1], ["koschei", 19, 2]]
	for c: Array in cases:
		var e := _boss(String(c[0]), int(c[1]), 11)
		for k in range(1, int(c[2]) + 1):
			_to_stage(e, k)
		e.attack_log.clear()
		var hero := Vector2(900, G)
		for i in roundi(60.0 / DT):
			hero.x = 640.0 + 380.0 * sin(i * DT * 0.7)
			e.think(DT, hero)
		var ids := NaviStage.move_ids(e.stage_row)
		for m in ids:
			assert_bool(m in e.attack_log).override_failure_message("%s never played %s: %s" % [c, m, e.attack_log]).is_true()
		var old: Array = Tune.row("bosses", String(c[0])).get("attacks", [])
		for a in e.attack_log:
			if String(c[0]) == "gorynych" and String(a) in HEAD_BLOWS:
				continue
			assert_bool(String(a) in old or String(a) in ["dash", "teleport", "swap", "douse"]).override_failure_message("%s played an old attack %s" % [c, a]).is_false()

# ---------------- shared ----------------

func test_heal_capped_stays_under_the_stage_mark() -> void:
	assert_float(NaviStage.heal_capped(100.0, 1000.0, 0.02, 0.3)).is_equal_approx(120.0, 0.001)
	assert_float(NaviStage.heal_capped(295.0, 1000.0, 0.02, 0.3)).is_less(300.0)
	assert_float(NaviStage.heal_capped(295.0, 1000.0, 0.02, 0.3)).is_greater(295.0)
	assert_float(NaviStage.heal_capped(310.0, 1000.0, 0.05, 0.3)).is_equal(310.0)

# ---------------- Морена «Зимняя Морена» ----------------

func test_forest_xs_put_the_hero_in_the_middle_gap() -> void:
	var xs := MorenaBoss.forest_xs(1000.0, 6, 200.0, 2200.0, 50.0)
	assert_array(xs).is_equal([500.0, 700.0, 900.0, 1100.0, 1300.0, 1500.0])
	assert_array(MorenaBoss.forest_xs(100.0, 6, 200.0, 2200.0, 50.0)).is_equal([200.0, 400.0, 600.0])

func test_low_sweep_is_jumped_and_band_hits_on_the_floor() -> void:
	assert_bool(MorenaBoss.low_sweep_hits(1000.0, 260.0, 100.0, G, Vector2(1200, G))).is_true()
	assert_bool(MorenaBoss.low_sweep_hits(1000.0, 260.0, 100.0, G, Vector2(1200, G - 120))).is_false()
	assert_bool(MorenaBoss.low_sweep_hits(1000.0, 260.0, 100.0, G, Vector2(1300, G))).is_false()
	assert_bool(MorenaBoss.band_hits(1000.0, 48.0, 110.0, G, Vector2(1050, G))).is_true()
	assert_bool(MorenaBoss.band_hits(1000.0, 48.0, 110.0, G, Vector2(1050, G - 130))).is_false()

func test_glide_goal_passes_the_hero_and_stays_in_the_room() -> void:
	assert_float(MorenaBoss.glide_goal(1300.0, 900.0, 250.0, 2200.0, 100.0)).is_equal(650.0)
	assert_float(MorenaBoss.glide_goal(300.0, 2000.0, 250.0, 2200.0, 100.0)).is_equal(2100.0)
	assert_int(MorenaBoss.path_count(700.0, 120.0, 8)).is_equal(5)
	assert_int(MorenaBoss.path_count(-2000.0, 120.0, 8)).is_equal(8)

func test_ice_forest_pillars_shield_the_hero_who_stands_between_spears() -> void:
	var e := _boss("morena", 7) as MorenaBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(800, G))
	var p := _hero(800.0)
	e.target = p
	e.position.x = 1300.0
	_fire(e, "morena_n_ice_forest", p.position)
	assert_str(e.st).is_equal("nv_forest")
	assert_int(e.nv_xs.size()).is_equal(6)
	var n := 0
	while e.st != "nv_breath" and n < 600:
		e.think(DT, p.position)
		n += 1
	assert_str(e.st).is_equal("nv_breath")
	assert_int(e.nv_pillars.size()).is_equal(6)
	assert_bool(MorenaBoss.pillar_between(e.pillars, e.mouth().x, p.position.x)).is_true()
	while e.st == "nv_breath":
		e.think(DT, p.position)
	assert_float(p.hp).override_failure_message("spears or breath hit him between the pillars").is_equal(500.0)
	# hold her in her pause so the melt is not covered by a new cast's pillars
	# (boss pace 2026-12-02: the longer pause made the rng pick Ледяной лес again)
	e.t = 99.0
	_ticks(e, float(e.nvv("pillar_time", 6.0)) + 0.5, p.position)
	assert_int(e.nv_pillars.size()).is_equal(0)
	for x in e.nv_xs:
		assert_bool(x in e.pillars).is_false()

func test_breath_reach_ends_at_the_nearest_pillar_ahead() -> void:
	var xs: Array[float] = [900.0, 1100.0, 1500.0]
	assert_float(MorenaBoss.breath_reach(Vector2(1300, 500), PI, xs, 620.0)).is_equal_approx(200.0, 0.01)
	assert_float(MorenaBoss.breath_reach(Vector2(1300, 500), 0.0, xs, 620.0)).is_equal_approx(200.0, 0.01)
	assert_float(MorenaBoss.breath_reach(Vector2(1300, 500), 0.0, [] as Array[float], 620.0)).is_equal(620.0)

func test_ice_forest_breath_hits_without_a_pillar() -> void:
	var e := _boss("morena", 7) as MorenaBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(800, G))
	var p := _hero(1000.0)
	e.target = p
	e.position.x = 1300.0
	_fire(e, "morena_n_ice_forest", p.position)
	while e.st != "nv_breath":
		e.think(DT, p.position)
	e.pillars.clear()
	e.nv_pillars.clear()
	while e.st == "nv_breath":
		e.think(DT, p.position)
	assert_float(p.hp).is_less(500.0)

func test_triple_mirror_doubles_sweep_in_turn_then_she_dives() -> void:
	var e := _boss("morena", 7) as MorenaBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(800, G))
	e.position.x = 1300.0
	assert_bool(e.start_stage_move("morena_n_triple_mirror", Vector2(800, G))).is_true()
	var clones := e.nv_hz.filter(func(hz: Dictionary) -> bool: return hz.kind == "nv_clone")
	assert_int(clones.size()).is_equal(2)
	# the far double (away from her) first, a mirror_wind later the near one
	assert_float(float(clones[0].x)).is_equal(600.0)
	assert_float(float(clones[1].x)).is_equal(1000.0)
	assert_float(float(clones[1].warn) - float(clones[0].warn)).is_greater_equal(float(e.stat("min_windup")) - 0.001)
	var seen := {}
	for i in 600:
		e.think(DT, Vector2(800, G))
		seen[e.st] = true
		if e.st == "nv_stuck":
			break
	assert_bool(seen.has("nv_rise") and seen.has("nv_dive") and seen.has("nv_stuck")).override_failure_message(str(seen)).is_true()
	assert_float(e.position.y).is_equal(G)

func test_triple_mirror_dive_hits_a_hero_on_the_shadow() -> void:
	var e := _boss("morena", 7) as MorenaBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(800, G))
	var p := _hero(800.0)
	e.target = p
	assert_bool(e.start_stage_move("morena_n_triple_mirror", p.position)).is_true()
	var hits := 0
	var last := p.hp
	for i in 600:
		p.inv = 0.0
		e.think(DT, p.position)
		if p.hp < last:
			hits += 1
			last = p.hp
		if e.st == "nv_stuck":
			break
	# both low sweeps and the dive land on a hero who stands still
	assert_int(hits).is_equal(3)

func test_frost_ring_glides_through_the_hero_and_lays_an_ice_path() -> void:
	var e := _boss("morena", 7) as MorenaBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(800, G))
	e.position.x = 1300.0
	_fire(e, "morena_n_frost_ring", Vector2(800, G))
	assert_str(e.st).is_equal("nv_glide")
	assert_float(e.nv_x).is_equal(800.0 - float(e.nvv("r")))
	var max_ice := 0
	var glides := 0
	var prev := e.st
	for i in 900:
		e.think(DT, Vector2(800, G))
		max_ice = maxi(max_ice, e.nv_hz.filter(func(hz: Dictionary) -> bool: return hz.kind == "nv_ice").size())
		if e.st == "nv_glide" and prev != "nv_glide":
			glides += 1
		prev = e.st
		if e.st == "idle":
			break
	assert_int(glides).is_equal(1)
	assert_int(max_ice).is_greater(3)
	assert_int(max_ice).is_less_equal(int(e.nvv("path_n")) * 2)

# ---------------- Горыныч «Отрастающие головы» ----------------

func test_head_that_lay_unstruck_regrows_without_healing() -> void:
	# Balance pass 4: regrow.hp_heal 0 — the head comes back, the boss's hp does not.
	var e := _boss("gorynych", 7) as GorynychBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(640, G))
	var hd: Dictionary = e._head(1)
	var before := e.hp
	e._lie(hd)
	assert_float(float(hd.t)).is_equal(3.0)
	_ticks(e, 3.2, Vector2(640, G))
	assert_int(e.regrows).is_equal(1)
	assert_float(e.hp).is_less_equal(before)

func test_struck_head_does_not_regrow() -> void:
	var e := _boss("gorynych", 7) as GorynychBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(640, G))
	var hd: Dictionary = e._head(1)
	e._lie(hd)
	e.hurt(Hit.make(Hit.Kind.STRIKE, 5.0, 600.0, 0.0))
	var after := e.hp
	_ticks(e, 3.2, Vector2(640, G))
	assert_int(e.regrows).is_equal(0)
	assert_float(e.hp).is_equal(after)

func test_vitok_zero_head_does_not_regrow() -> void:
	var e := _boss("gorynych", 0) as GorynychBoss
	var hd: Dictionary = e._head(1)
	e._lie(hd)
	assert_float(float(hd.t)).is_equal(float(e.stat("bite_open")))
	assert_bool(hd.has("struck")).is_false()

func test_triple_cross_stripes_left_low_right_high_top_then_cross() -> void:
	var e := _boss("gorynych", 7) as GorynychBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(640, G))
	_fire(e, "gor_n_triple_cross", Vector2(640, G))
	assert_int(e.combo.size()).is_equal(3)
	assert_array(e.combo.map(func(c: Dictionary) -> int: return int(c.side))).is_equal([-1, 1, 0])
	assert_bool(bool(e.combo[0].low)).is_true()
	assert_bool(bool(e.combo[1].low)).is_false()
	assert_float(float(e.combo[1].t) - float(e.combo[0].t)).is_equal(float(e.nvv("gap")))
	e.head_log.clear()
	_ticks(e, 12.0, Vector2(640, G))
	assert_bool("cross" in e.attack_log).is_true()
	assert_bool(e.head_log.has("-1:bite_w") and e.head_log.has("1:bite_w") and e.head_log.has("0:slam_w")).is_true()

func test_fire_river_tail_then_rain_aimed_at_a_moving_hero() -> void:
	var e := _boss("gorynych", 7) as GorynychBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(640, G))
	_fire(e, "gor_n_fire_river", Vector2(400, G))
	var tails := e.hazards.filter(func(hz: Dictionary) -> bool: return hz.kind == "tail")
	var rain := e.hazards.filter(func(hz: Dictionary) -> bool: return hz.kind == "rain")
	assert_int(tails.size()).is_equal(1)
	assert_int(rain.size()).is_equal(9)
	assert_float(float(rain[0].t)).is_less(0.0)
	# the hero walks: every fireball locks where he is when its shadow shows
	var xs := {}
	var hx := 300.0
	for i in 300:
		hx += 3.0
		e.think(DT, Vector2(hx, G))
		for hz: Dictionary in e.hazards:
			if hz.kind == "rain" and float(hz.t) >= 0.0:
				xs[snappedf(float(hz.x), 1.0)] = true
	var keys := xs.keys()
	keys.sort()
	assert_int(keys.size()).is_equal(9)
	assert_float(float(keys[8]) - float(keys[0])).override_failure_message(str(keys)).is_greater(200.0)

func test_bridge_slam_pushes_toward_the_near_edge_then_the_top_head_bites() -> void:
	var e := _boss("gorynych", 7) as GorynychBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(640, G))
	var p := _hero(700.0)
	e.target = p
	_fire(e, "gor_n_bridge_slam", p.position)
	var v := e.view_rect()
	assert_float(float(e._head(-1).tx)).is_equal(v.position.x + float(e.nvv("edge_in")))
	assert_float(float(e._head(1).tx)).is_equal(v.end.x - float(e.nvv("edge_in")))
	var x0 := p.position.x
	var pushed := false
	for i in 600:
		p.inv = 0.0
		e.think(DT, p.position)
		if e.nv_step == "push":
			pushed = true
		if e.nv_step == "top":
			break
	assert_bool(pushed).is_true()
	assert_int(e.nv_push_dir).is_equal(1)
	assert_float(p.position.x).is_greater(x0 + 100.0)
	# never pushed in under the lying head at the edge
	assert_float(p.position.x).is_less_equal(v.end.x - float(e.nvv("edge_in")) - float(e.stat("head_w")) * 0.62 + 0.01)
	assert_str(String(e._head(0).st)).is_equal("slam_w")

# ---------------- Кощей «Кощеево царство» ----------------

func test_stage_dmg_and_behind_x() -> void:
	assert_float(KoscheiBoss.stage_dmg(30.0, true, false, 1.5)).is_equal(0.0)
	assert_float(KoscheiBoss.stage_dmg(30.0, false, true, 1.5)).is_equal(45.0)
	assert_float(KoscheiBoss.stage_dmg(30.0, false, false, 1.5)).is_equal(30.0)
	assert_float(KoscheiBoss.behind_x(1300.0, 800.0, 260.0, 2200.0, 50.0)).is_equal(540.0)
	assert_float(KoscheiBoss.behind_x(1300.0, 100.0, 260.0, 2200.0, 50.0)).is_equal(360.0)
	assert_float(KoscheiBoss.egg_x(1300.0, 800.0, 440.0, 2200.0, 110.0)).is_equal(360.0)
	assert_float(KoscheiBoss.egg_x(1300.0, 200.0, 440.0, 2200.0, 110.0)).is_equal(420.0)

func test_bone_storm_gathers_behind_the_hero_three_times_and_throws_low() -> void:
	var e := _boss("koschei", 11) as KoscheiBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(800, G))
	e.position.x = 1300.0
	_fire(e, "kos_n_bone_storm", Vector2(800, G))
	assert_str(e.st).is_equal("nv_tele")
	assert_float(e.tele_x).is_equal(540.0)
	assert_float(e.t).is_greater_equal(float(e.stat("min_windup")) - 0.001)
	var teles := 0
	var bones := 0
	var prev := e.st
	for i in 900:
		e.think(DT, Vector2(800, G))
		if e.st == "nv_volley" and prev == "nv_tele":
			teles += 1
			var nb := e.nv_hz.filter(func(hz: Dictionary) -> bool: return hz.kind == "nv_bone" and float(hz.t) <= DT * 1.5)
			bones = maxi(bones, nb.size())
			for b: Dictionary in nb:
				assert_int(int(b.dir)).is_equal(1 if 800.0 >= e.position.x else -1)
				assert_float(float(b.y)).is_equal(G - float(e.stat("p3_bone_y")))
		prev = e.st
		if e.st == "idle":
			break
	assert_int(teles).is_equal(3)
	assert_int(bones).is_greater_equal(2)

func test_close_walls_close_round_the_hero_two_dashes_then_spent() -> void:
	var e := _boss("koschei", 11) as KoscheiBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(800, G))
	_fire(e, "kos_n_close_walls", Vector2(800, G))
	var dashes := 0
	var prev := e.st
	var gap := 0.0
	for i in 1200:
		e.think(DT, Vector2(800, G))
		if e.st == "nv_dash" and prev != "nv_dash":
			dashes += 1
			gap = e.wall_r - e.wall_l
		prev = e.st
		if e.st == "nv_spent":
			break
	assert_int(dashes).is_equal(2)
	assert_float(gap).is_equal_approx(float(e.stat("p3_wall_min")) + float(e.nvv("gap_add")), 1.0)
	assert_float((e.wall_l + e.wall_r) * 0.5).is_equal_approx(800.0, 1.0)
	assert_str(e.st).is_equal("nv_spent")
	assert_float(e.contact_damage()).is_equal(0.0)
	for i in roundi(2.0 / DT):
		e.think(DT, Vector2(800, G))
		if e.st == "nv_w":
			break
	# they draw back: the left one is home, the right one on its way
	assert_float(e.wall_l).is_equal(0.0)
	assert_float(e.wall_r).is_greater(1500.0)

func test_egg_makes_him_immortal_and_a_swing_makes_him_mortal() -> void:
	var e := _boss("koschei", 11) as KoscheiBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(800, G))
	_fire(e, "kos_n_egg", Vector2(800, G))
	assert_str(e.st).is_equal("nv_egg")
	assert_bool(e.nv_immortal).is_true()
	var hp0 := e.hp
	e.hurt(Hit.make(Hit.Kind.STRIKE, 20.0, e.position.x - 50.0, 0.0))
	assert_float(e.hp).is_equal(hp0)
	_ticks(e, 0.3, Vector2(800, G))
	var at := Vector2(float(e.egg.x), float(e.egg.y) + Player.H * 0.5)
	assert_bool(e.nv_swing(at)).is_true()
	assert_bool(e.nv_immortal).is_false()
	assert_float(e.mortal_t).is_equal(float(e.nvv("mortal_t")))
	var hp1 := e.hp
	e.hurt(Hit.make(Hit.Kind.STRIKE, 20.0, e.position.x - 50.0, 0.0))
	assert_float(hp1 - e.hp).is_equal_approx(20.0 * float(e.nvv("mortal_mult")), 0.01)

func test_missed_egg_bounces_three_times_without_healing() -> void:
	# Balance pass 4: heal_if_missed 0 — a missed egg only loses the mortal window.
	var e := _boss("koschei", 11) as KoscheiBoss
	_to_stage(e)
	_ticks(e, 2.0, Vector2(800, G))
	var hp0 := e.hp
	_fire(e, "kos_n_egg", Vector2(800, G))
	var bounce_t := 0.0
	while e.st == "nv_egg" and bounce_t < 10.0:
		e.think(DT, Vector2(800, G))
		bounce_t += DT
	assert_bool("egg_missed" in e.attack_log).is_true()
	assert_bool(e.nv_immortal).is_false()
	assert_float(e.hp).is_less_equal(hp0)
	# the hero has time to reach it: it lands the third time after > 1.2 s
	assert_float(bounce_t).is_greater(1.2)

# ---------------- Кощей «Смерть в игле» ----------------

func test_needle_takes_three_swings_then_he_staggers() -> void:
	var e := _boss("koschei", 19) as KoscheiBoss
	_to_stage(e, 1)
	_ticks(e, 2.0, Vector2(800, G))
	_to_stage(e, 2)
	_ticks(e, 2.0, Vector2(800, G))
	_fire(e, "kos_n2_needle", Vector2(800, G))
	assert_bool(e.nv_immortal).is_true()
	for i in 3:
		_ticks(e, 0.3, Vector2(800, G))
		var at := Vector2(float(e.needle.x), float(e.needle.y) + Player.H * 0.5)
		assert_bool(e.nv_swing(at)).is_true()
	assert_str(e.st).is_equal("nv_stagger")
	assert_float(e.t).is_equal(float(e.nvv("stagger")))
	assert_bool(e.nv_immortal).is_false()

func test_needle_that_flies_away_waits_one_other_move() -> void:
	var e := _boss("koschei", 19) as KoscheiBoss
	_to_stage(e, 1)
	_to_stage(e, 2)
	_ticks(e, 2.0, Vector2(800, G))
	_fire(e, "kos_n2_needle", Vector2(800, G))
	_ticks(e, float(e.nvv("needle_time")) + 0.1, Vector2(800, G))
	assert_bool("needle_gone" in e.attack_log).is_true()
	assert_str(e.nv_no_repeat).is_equal("kos_n2_needle")
	assert_float(float(e._stage_weights()[0])).is_equal(0.0)
	var ids := NaviStage.move_ids(e.stage_row)
	assert_array(KoscheiBoss.weights_without(ids, [10, 10, 8], "kos_n2_needle")).is_equal([0.0, 10, 8])
	assert_array(KoscheiBoss.weights_without(ids, [10, 0, 0], "kos_n2_needle")).is_equal([10, 0, 0])

func test_morena_in_him_double_on_the_far_side_then_breath() -> void:
	var e := _boss("koschei", 19) as KoscheiBoss
	_to_stage(e, 1)
	_to_stage(e, 2)
	_ticks(e, 2.0, Vector2(800, G))
	e.position.x = 1300.0
	assert_bool(e.start_stage_move("kos_n2_morena", Vector2(800, G))).is_true()
	var cl := e.nv_hz.filter(func(hz: Dictionary) -> bool: return hz.kind == "nv_clone")
	assert_int(cl.size()).is_equal(1)
	assert_float(float(cl[0].x)).is_less(800.0)
	var seen := {}
	for i in 600:
		e.think(DT, Vector2(800, G))
		seen[e.st] = true
		if e.st == "idle":
			break
	assert_bool(seen.has("nv_inhale") and seen.has("nv_breath")).override_failure_message(str(seen)).is_true()

func test_last_dash_three_dashes_alternate_then_a_long_opening() -> void:
	var e := _boss("koschei", 19) as KoscheiBoss
	_to_stage(e, 1)
	_to_stage(e, 2)
	_ticks(e, 2.0, Vector2(800, G))
	_fire(e, "kos_n2_last_dash", Vector2(800, G))
	var dirs: Array = []
	var prev := e.st
	for i in 1200:
		e.think(DT, Vector2(800, G))
		if e.st == "nv_dash" and prev != "nv_dash":
			dirs.append(e.face)
		prev = e.st
		if e.st == "nv_spent":
			break
	assert_int(dirs.size()).is_equal(3)
	assert_int(int(dirs[0])).is_equal(-int(dirs[1]))
	assert_int(int(dirs[1])).is_equal(-int(dirs[2]))
	assert_float(e.t).is_equal_approx(float(e.nvv("open")), 0.05)
