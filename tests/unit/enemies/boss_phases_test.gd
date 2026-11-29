## Redesign БС-2 / БС-3 / З-8: boss phases from data (own hp marks per boss,
## 3 phases with an arena each, 8-10 moves, a drawn scale of 2.5-4 hero
## heights), the phase arena and banner helpers (BossArena), the lubok ink kit
## (LubokInk), the poster skip, and the finisher's silence plan.
extends GdUnitTestSuite

const BOSSES: Array[String] = ["kikimora", "likho", "morena", "gorynych", "koschei"]
const ARENA_KINDS: Array[String] = ["mist", "flood", "threads", "dark", "eye", "snow", "frost", "cracks", "embers", "glow_low", "ash", "chains", "ribs"]

static func phases() -> Array:
	return [{ "name": "A" }, { "name": "B", "enter": 0.7, "arena": { "wash_a": 0.2 } }, { "name": "C", "enter": 0.36 }]

func test_marks_of_reads_enter_of_later_phases() -> void:
	assert_array(BossArena.marks_of(phases())).is_equal([0.7, 0.36])

func test_marks_of_appended_stage_adds_a_mark() -> void:
	var rows := phases()
	rows.append({ "name": "D", "enter": 0.1 })
	assert_array(BossArena.marks_of(rows)).is_equal([0.7, 0.36, 0.1])
	assert_int(LairBoss.phase_for(0.05, BossArena.marks_of(rows))).is_equal(4)

func test_marks_of_single_phase_is_empty() -> void:
	assert_array(BossArena.marks_of([{ "name": "A" }])).is_empty()

func test_blend_k_eases_from_zero_to_one() -> void:
	assert_float(BossArena.blend_k(0.0, 1.4)).is_equal(0.0)
	assert_float(BossArena.blend_k(0.7, 1.4)).is_equal_approx(0.5, 0.001)
	assert_float(BossArena.blend_k(5.0, 1.4)).is_equal(1.0)

func test_arena_of_past_the_end_uses_last_phase() -> void:
	assert_float(float(BossArena.arena_of(phases(), 2).wash_a)).is_equal(0.2)
	assert_dict(BossArena.arena_of(phases(), 3)).is_empty()
	assert_dict(BossArena.arena_of([], 1)).is_empty()

func test_banner_text_has_roman_number_and_name() -> void:
	assert_str(BossArena.banner_text(phases(), 2)).is_equal("II · B")
	assert_str(BossArena.banner_text([{}], 1)).is_equal("I")

func test_banner_a_fades_in_and_out() -> void:
	assert_float(BossArena.banner_a(-0.1, 1.8)).is_equal(0.0)
	assert_float(BossArena.banner_a(0.1, 1.8)).is_equal_approx(0.5, 0.001)
	assert_float(BossArena.banner_a(1.0, 1.8)).is_equal(1.0)
	assert_float(BossArena.banner_a(1.8, 1.8)).is_equal(0.0)

func test_every_location_boss_has_three_phases_with_arena() -> void:
	for id in BOSSES:
		var rows: Array = Tune.row("bosses", id).get("phases", [])
		assert_int(rows.size()).override_failure_message(id).is_equal(3)
		for r: Dictionary in rows:
			assert_str(String(r.get("name", ""))).override_failure_message(id).is_not_empty()
			for l: Dictionary in (r.get("arena", {}) as Dictionary).get("layers", []):
				assert_bool(String(l.kind) in ARENA_KINDS).override_failure_message("%s %s" % [id, l.kind]).is_true()

func test_bosses_have_their_own_falling_phase_marks() -> void:
	var seen := {}
	for id in BOSSES:
		var m := BossArena.marks_of(Tune.row("bosses", id).phases)
		assert_int(m.size()).is_equal(2)
		assert_float(float(m[0])).override_failure_message(id).is_greater(float(m[1]))
		seen[str(m)] = true
	assert_int(seen.size()).is_equal(BOSSES.size())

func test_first_summon_comes_before_or_with_the_phase_it_needs() -> void:
	# The boss check expects the first summon mark above the phase-2 mark
	# (Горыныч summons later, by design: his first summon is in phase 2).
	for id: String in ["kikimora", "likho", "morena", "koschei"]:
		var row := Tune.row("bosses", id)
		var sm: Array = row.get("summon_marks", [])
		assert_float(float(sm[0])).override_failure_message(id).is_greater(float(BossArena.marks_of(row.phases)[0]))

func test_every_boss_has_eight_to_ten_moves() -> void:
	for id in BOSSES:
		var mv: Array = Tune.row("bosses", id).get("moves", [])
		assert_int(mv.size()).override_failure_message(id).is_between(8, 10)
		var ph := {}
		for m: Dictionary in mv:
			ph[int(m.from)] = true
		assert_bool(ph.has(2) or ph.has(3)).override_failure_message(id).is_true()

func test_drawn_scale_is_at_least_two_and_half_hero_heights() -> void:
	var hero_h := float(Tune.table("enemy_scale").get("hero_h", 107))
	for id: String in ["kikimora", "likho", "morena", "koschei"]:
		var row := Tune.row("bosses", id)
		var k := float(row.get("h", 200)) * float(row.get("vis_scale", 1.0)) / hero_h
		assert_float(k).override_failure_message(id).is_between(2.5, 4.0)

func test_scaled_box_grows_from_the_feet() -> void:
	var r := LairBoss.scaled_box(Vector2(100, 600), 120, 200, 1.5)
	assert_float(r.size.y).is_equal(300.0)
	assert_float(r.end.y).is_equal(600.0)
	assert_float(r.get_center().x).is_equal(100.0)
	assert_float(LairBoss.scaled_box(Vector2.ZERO, 120, 200, 0.5).size.y).is_equal(200.0)

func test_halftone_dots_grow_toward_the_edges() -> void:
	var r := Rect2(0, 0, 400, 200)
	assert_float(LubokInk.dot_r(Vector2(200, 100), r, 10.0)).is_equal(0.0)
	assert_float(LubokInk.dot_r(Vector2(0, 0), r, 10.0)).is_equal(10.0)
	assert_object(LubokInk.dot_grid(Vector2(400, 200), 26.0)).is_equal(Vector2i(16, 8))

func test_poster_skip_jumps_to_fade_out_never_back() -> void:
	assert_float(BossPoster.skip_to(0.5, 1.5)).is_equal_approx(1.5 - BossPoster.OUT_TIME, 0.001)
	assert_float(BossPoster.skip_to(1.4, 1.5)).is_equal(1.4)

func test_poster_is_about_one_and_half_seconds() -> void:
	assert_float(Tune.f("boss_poster_time")).is_between(1.2, 1.8)

func test_silence_plan_ducks_all_but_master_and_brings_back_all_but_music() -> void:
	var plan := BossFinisher.silence_plan(["Master", "SFX", "Music", "UI", "Amb"])
	assert_array(plan.duck).is_equal(["SFX", "Music", "UI", "Amb"])
	assert_array(plan.back_on_hit).is_equal(["SFX", "UI", "Amb"])
