## Run-level laws of the витки (design/gdd/navi-turns.md F3-F5, §3.5, laws 6, 9,
## 12, 14 and the boss omen): elite chance by виток, the second mark, the
## reinforce trigger, the light multiplier, the boss hp step. Every rule is
## identity at виток 0. Fixture tables, no file reads.
extends GdUnitTestSuite

const T := {
	"step": { "enemy_hp": 0.06, "boss_hp": 0.03, "windup": -0.008, "windup_floor": 0.88, "boss_wind_total_floor": 0.7 },
	"levels": [
		{ "n": 3, "id": "hozyaeva", "type": "boss", "fx": { "boss_stages": ["kikimora", "likho", "yaga"], "omen": true } },
		{ "n": 6, "id": "otmetiny", "type": "elite", "fx": { "elite": "from_6" } },
		{ "n": 7, "id": "zima", "type": "boss", "fx": { "boss_stages": ["morena", "gorynych"], "omen": true } },
		{ "n": 9, "id": "tma", "type": "world", "fx": { "world": { "amulet_light_mult": 0.85, "brazier_r_mult": 0.85 } } },
		{ "n": 12, "id": "podmoga", "type": "roster", "fx": { "kinds": ["blud"], "reinforce": true } },
		{ "n": 14, "id": "sgovor", "type": "elite", "fx": { "elite": "from_14" } },
		{ "n": 15, "id": "nav", "type": "boss", "fx": { "boss_stages": ["koschei_2"], "omen": true } },
	],
	"reinforce": { "trigger": 1, "min_room": 3, "n": 2, "warn": 0.8, "not_in": ["boss", "mini_boss", "shrine", "first_run"], "loc_keys": { "4": "bridge" } },
	"elite": { "chance_per_level": 0.008, "chance_from_6": 0.06, "chance_cap": 0.4, "from_tier_from_6": 1, "max_add_from_6": 1,
		"first_room_elite_from": 6, "second_mark_from": 14, "second_mark_chance": 0.5, "aura_from": 14, "aura_r": 240, "aura_haste": 1.15, "aura_cd_mult": 0.87 },
	"boss_stages": {
		"kikimora": [{ "from": 3, "id": "kik_navya", "line": "Я теперь сама — вода." }],
		"morena": [{ "from": 7, "id": "mor_navya", "line": "Зима." }],
		"koschei": [{ "from": 11, "id": "k1", "line": "Первая." }, { "from": 15, "id": "k2", "line": "Смерть в игле." }],
	},
	"omen": { "glyphs": { "kikimora": "wave" } },
}
const TUNE := {
	"elite_marks": { "fire": {}, "blink": {}, "blast": {}, "ward": {}, "call": {} },
	"elite_forbid": { "bat": ["fire", "blink", "ward"] },
}

func after_test() -> void:
	Navi.level = 0

# ---------------- elites ----------------

func test_elite_chance_f3_by_vitok_matches_the_gdd() -> void:
	assert_float(NaviRunLaws.elite_chance(0.18, 0, T)).is_equal(0.18)
	assert_float(NaviRunLaws.elite_chance(0.18, 6, T)).is_equal_approx(0.288, 0.0001)
	assert_float(NaviRunLaws.elite_chance(0.18, 15, T)).is_equal_approx(0.36, 0.0001)
	assert_float(NaviRunLaws.elite_chance(0.18, 5, T)).is_equal_approx(0.22, 0.0001)

func test_elite_chance_holds_the_cap() -> void:
	assert_float(NaviRunLaws.elite_chance(0.35, 15, T)).is_equal_approx(0.4, 0.0001)

func test_elite_chance_mult_is_identity_at_zero() -> void:
	assert_float(NaviRunLaws.elite_chance_mult(0.18, 0, T)).is_equal(1.0)
	assert_float(NaviRunLaws.elite_chance_mult(0.18, 6, T)).is_equal_approx(1.6, 0.0001)

func test_from_six_elites_come_from_tier_one_with_one_more_and_first_room() -> void:
	assert_int(NaviRunLaws.elite_from_tier(2, 0, T)).is_equal(2)
	assert_int(NaviRunLaws.elite_from_tier(2, 5, T)).is_equal(2)
	assert_int(NaviRunLaws.elite_from_tier(2, 6, T)).is_equal(1)
	assert_int(NaviRunLaws.elite_max(2, 0, T)).is_equal(2)
	assert_int(NaviRunLaws.elite_max(2, 6, T)).is_equal(3)
	assert_bool(NaviRunLaws.first_room_elite(0, T)).is_false()
	assert_bool(NaviRunLaws.first_room_elite(5, T)).is_false()
	assert_bool(NaviRunLaws.first_room_elite(6, T)).is_true()

func test_elites_ok_keeps_the_old_gate_at_zero() -> void:
	assert_bool(NaviRunLaws.elites_ok(2, 2, 0, 0, T)).is_false()
	assert_bool(NaviRunLaws.elites_ok(2, 2, 1, 0, T)).is_true()
	assert_bool(NaviRunLaws.elites_ok(1, 2, 1, 0, T)).is_false()
	assert_bool(NaviRunLaws.elites_ok(1, 2, 0, 6, T)).is_true()

func test_second_mark_never_below_fourteen_and_never_draws() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var before := rng.state
	assert_str(NaviRunLaws.second_mark(rng, "crawler", "fire", 13, T, TUNE)).is_equal("")
	assert_str(NaviRunLaws.second_mark(rng, "crawler", "fire", 0, T, TUNE)).is_equal("")
	assert_int(rng.state).is_equal(before)

func test_second_mark_is_neither_forbidden_nor_equal() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var got := 0
	for i in 200:
		var m := NaviRunLaws.second_mark(rng, "bat", "blast", 14, T, TUNE)
		if m != "":
			got += 1
			assert_str(m).is_equal("call")
	assert_int(got).is_between(60, 140)

func test_second_pool_drops_the_first_and_forbidden() -> void:
	assert_array(NaviRunLaws.second_pool("bat", "call", TUNE)).contains_exactly(["blast"])
	assert_array(NaviRunLaws.second_pool("bat", "blast", { "elite_marks": { "blast": {} } })).is_empty()

func test_aura_only_from_fourteen() -> void:
	assert_bool(NaviRunLaws.aura(13, T).is_empty()).is_true()
	var a := NaviRunLaws.aura(14, T)
	assert_float(float(a.r)).is_equal(240.0)
	assert_float(float(a.haste)).is_equal(1.15)
	assert_float(float(a.cd_mult)).is_equal(0.87)

# ---------------- reinforcements ----------------

func test_reinforce_trigger_rule() -> void:
	assert_bool(NaviRunLaws.reinforce_due(12, T, false, 3, 1)).is_true()
	assert_bool(NaviRunLaws.reinforce_due(12, T, false, 3, 2)).is_false()
	assert_bool(NaviRunLaws.reinforce_due(12, T, false, 2, 1)).is_false()
	assert_bool(NaviRunLaws.reinforce_due(12, T, true, 5, 1)).is_false()
	assert_bool(NaviRunLaws.reinforce_due(12, T, false, 5, 0)).is_false()
	assert_bool(NaviRunLaws.reinforce_due(11, T, false, 5, 1)).is_false()
	assert_bool(NaviRunLaws.reinforce_due(0, T, false, 5, 1)).is_false()

func test_reinforce_blocked_rooms() -> void:
	assert_bool(NaviRunLaws.reinforce_blocked([], T)).is_false()
	for tag in ["boss", "mini_boss", "shrine", "first_run"]:
		assert_bool(NaviRunLaws.reinforce_blocked([tag], T)).is_true()

func test_reinforce_pool_adds_open_navi_kinds_once() -> void:
	var pool := NaviRunLaws.reinforce_pool(["crawler", "thrower", "crawler"], { "blud": 0.6, "bagnik": 0.9 })
	assert_array(pool).contains_exactly(["crawler", "thrower", "bagnik", "blud"])

func test_location_key_uses_loc_keys_then_lib() -> void:
	assert_str(NaviRunLaws.location_key(1, { "lib": "swamp" }, T)).is_equal("swamp")
	assert_str(NaviRunLaws.location_key(4, { "lib": "swamp" }, T)).is_equal("bridge")

func test_edge_xs_stay_in_the_room() -> void:
	var xs := NaviRunLaws.edge_xs(500.0, 1920.0, 60.0, 60.0, 3000.0)
	assert_float(xs[0]).is_equal(60.0)
	assert_float(xs[1]).is_equal(1400.0)

# ---------------- darkness ----------------

func test_light_mult_from_nine() -> void:
	assert_float(NaviRunLaws.world_mult_at("amulet_light_mult", 0, T)).is_equal(1.0)
	assert_float(NaviRunLaws.world_mult_at("amulet_light_mult", 8, T)).is_equal(1.0)
	assert_float(NaviRunLaws.world_mult_at("amulet_light_mult", 9, T)).is_equal(0.85)
	assert_float(NaviRunLaws.world_mult_at("brazier_r_mult", 15, T)).is_equal(0.85)
	assert_float(NaviRunLaws.world_mult_at("nav_reveal_mult", 15, T)).is_equal(1.0)

func test_light_mult_now_is_identity_at_vitok_zero() -> void:
	Navi.level = 0
	assert_float(NaviRunLaws.light_mult()).is_equal(1.0)

# ---------------- bosses ----------------

func test_boss_hp_step_uses_boss_hp_not_enemy_hp() -> void:
	assert_float(NaviRunLaws.hp_step(true, 0, T)).is_equal(1.0)
	assert_float(NaviRunLaws.hp_step(false, 0, T)).is_equal(1.0)
	assert_float(NaviRunLaws.hp_step(true, 10, T)).is_equal_approx(1.3, 0.0001)
	assert_float(NaviRunLaws.hp_step(false, 10, T)).is_equal_approx(1.6, 0.0001)

func test_boss_wind_k_holds_the_total_floor() -> void:
	# F5 example: ng_wind 0.8 × wind_k 0.88 = 0.704 >= 0.7: kept.
	assert_float(NaviRunLaws.boss_wind_k(0.8, 0.88, T)).is_equal_approx(0.88, 0.0001)
	# faster difficulty: 0.75 × 0.88 = 0.66 -> held at 0.7.
	assert_float(0.75 * NaviRunLaws.boss_wind_k(0.75, 0.88, T)).is_equal_approx(0.7, 0.0001)
	# already under the floor at виток 0: never raised above it.
	assert_float(0.65 * NaviRunLaws.boss_wind_k(0.65, 0.88, T)).is_equal_approx(0.65, 0.0001)
	assert_float(NaviRunLaws.boss_wind_k(0.7, 1.0, T)).is_equal(1.0)

# ---------------- omen ----------------

func test_omen_boss_only_on_the_boss_law_vitok() -> void:
	assert_str(NaviRunLaws.omen_boss(0, T, "kikimora")).is_equal("")
	assert_str(NaviRunLaws.omen_boss(6, T, "kikimora")).is_equal("")
	assert_str(NaviRunLaws.omen_boss(4, T, "kikimora")).is_equal("")
	assert_str(NaviRunLaws.omen_boss(3, T, "kikimora")).is_equal("kikimora")
	assert_str(NaviRunLaws.omen_boss(7, T, "kikimora")).is_equal("morena")
	assert_str(NaviRunLaws.omen_boss(15, T, "kikimora")).is_equal("koschei")

func test_omen_line_prefers_navi_lines_then_the_stage() -> void:
	assert_str(NaviRunLaws.omen_line("kikimora", 3, T, { "omen_kikimora": "Вода помнит." })).is_equal("Вода помнит.")
	assert_str(NaviRunLaws.omen_line("kikimora", 3, T, { "lines": [{ "id": "omen_kikimora", "text": "Строка." }] })).is_equal("Строка.")
	assert_str(NaviRunLaws.omen_line("kikimora", 3, T, { "lines": [] })).is_equal("Я теперь сама — вода.")
	assert_str(NaviRunLaws.omen_line("koschei", 15, T, {})).is_equal("Смерть в игле.")
	assert_str(NaviRunLaws.omen_glyph("kikimora", T)).is_equal("wave")
	assert_str(NaviRunLaws.omen_glyph("likho", T)).is_equal("eye")

func test_hud_tag() -> void:
	assert_str(NaviRunLaws.hud_tag(0)).is_equal("")
	assert_str(NaviRunLaws.hud_tag(6)).is_equal("Виток 6")

# ---------------- --navi=N ----------------

func test_navi_flag_sets_the_vitok_clamped_and_absent_is_minus_one() -> void:
	var game: GDScript = load("res://src/core/game.gd")
	assert_int(game.call("navi_from_args", PackedStringArray(["--fresh"]), 15)).is_equal(-1)
	assert_int(game.call("navi_from_args", PackedStringArray(["--navi=12"]), 15)).is_equal(12)
	assert_int(game.call("navi_from_args", PackedStringArray(["--navi=40"]), 15)).is_equal(15)
	assert_int(game.call("navi_from_args", PackedStringArray(["--navi=-3"]), 15)).is_equal(0)
