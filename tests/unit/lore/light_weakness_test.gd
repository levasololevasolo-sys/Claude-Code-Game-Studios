## «Чем светить» (status/tz CD-5 + SD-02): one weakness rule for every enemy
## family and every lair boss: it works only while the target is lit. One table
## (enemies.json _lore families, marks and boss_rules), the boss light window
## and its formula, resist hits, no passive spawn multiplier.
extends GdUnitTestSuite

const EFF := { "stun": 0.0, "time": 3.0, "dmg_mult": 1.3, "break_fill": 15.0, "cd": 8.0 }
const TBL := { "weak_step_t": 0.5, "weak_n_max": 4, "resist_mult": 0.85,
	"bosses": { "kiki": { "against": "Кикиморы", "accus": "Кикимору", "tale": "боится солнца",
		"weak_tags": ["dazhbog", "perun", "wormwood"], "resist": ["kupala"] } } }

# ---------------- one table ----------------

func test_one_table_holds_families_marks_and_bosses() -> void:
	var lt := LoreRule.lore_table(Tune.table("enemies"))
	assert_bool(lt.has("families")).is_true()
	assert_bool(lt.has("marks")).is_true()
	assert_bool(lt.has("boss_rules")).is_true()
	assert_bool(FileAccess.file_exists("res://assets/data/boss_weak.json")).is_false()
	assert_dict(BossWeakRules.table()).is_equal(BossWeakRules.from_enemies(Tune.table("enemies")))

func test_every_location_boss_has_a_light_rule() -> void:
	var t := BossWeakRules.table()
	var locs := Tune.table("locations")
	for k: String in locs:
		if k.begins_with("_"):
			continue
		var row: Dictionary = locs[k]
		var br := BossWeakRules.row(String(row.boss), t)
		assert_dict(br).override_failure_message(String(row.boss)).is_not_empty()
		assert_str(String(br.get("accus", ""))).is_not_empty()
		if row.has("alt_boss"):
			assert_dict(BossWeakRules.row(String(row.alt_boss.boss), t)).is_not_empty()

func test_only_the_light_reveal_mode_is_left() -> void:
	var lt := LoreRule.lore_table(Tune.table("enemies"))
	for grp: String in ["families", "marks"]:
		for id: String in lt[grp]:
			assert_str(String((lt[grp][id] as Dictionary).lore_rule.get("reveal", "light"))).override_failure_message(id).is_equal("light")

func test_boss_open_effect_is_shipped() -> void:
	var e: Dictionary = Tune.data.lore.effects.boss_open
	assert_float(float(e.time)).is_equal(3.0)
	assert_float(float(e.dmg_mult)).is_equal(1.3)
	assert_float(float(e.break_fill)).is_equal(15.0)
	assert_float(float(e.cd)).is_equal(8.0)
	assert_float(float(e.stun)).is_equal(0.0)

# ---------------- the family rule answers only in light ----------------

func test_family_weakness_works_only_in_light() -> void:
	assert_bool(LoreRule.weak_works(true, "salt")).is_true()
	assert_bool(LoreRule.weak_works(false, "salt")).is_false()
	assert_bool(LoreRule.weak_works(false, "flare")).is_true()

# ---------------- the boss window ----------------

func test_boss_window_opens_only_when_lit() -> void:
	var dark := BossLore.decide(false, 1, 0.0, 0.0, EFF, 0.85)
	assert_float(float(dark.mult)).is_equal(1.0)
	assert_bool(dark.open).is_false()
	var lit := BossLore.decide(true, 1, 0.0, 0.0, EFF, 0.85)
	assert_float(float(lit.mult)).is_equal(1.3)
	assert_bool(lit.open).is_true()
	# an open window adds nothing outside light either
	assert_float(float(BossLore.decide(false, 0, 2.0, 5.0, EFF, 0.85).mult)).is_equal(1.0)

func test_window_time_grows_with_weak_runes_capped_at_4() -> void:
	assert_float(BossWeakRules.window_time(0, 3.0, TBL)).is_equal(3.0)
	assert_float(BossWeakRules.window_time(3, 3.0, TBL)).is_equal(4.5)
	assert_float(BossWeakRules.window_time(4, 3.0, TBL)).is_equal(5.0)
	assert_float(BossWeakRules.window_time(12, 3.0, TBL)).is_equal(5.0)

func test_n_weak_counts_runes_the_secondary_and_the_word() -> void:
	var rows := [{ "god": "perun" }, { "god": "dazhbog" }, { "god": "veles" }, { "gods": ["kupala", "perun"] }]
	assert_int(BossWeakRules.n_weak(rows, "", "kiki", TBL)).is_equal(3)
	assert_int(BossWeakRules.n_weak(rows, "wormwood", "kiki", TBL)).is_equal(4)
	assert_int(BossWeakRules.n_weak(rows, "wormwood", "kiki", TBL, true)).is_equal(5)
	assert_int(BossWeakRules.n_weak(rows, "", "nobody", TBL)).is_equal(0)

func test_example_kikimora_three_parts_is_4_5_s() -> void:
	var t := BossWeakRules.table()
	var n := BossWeakRules.n_weak([{ "god": "perun" }, { "god": "dazhbog" }], "wormwood", "kikimora", t)
	assert_int(n).is_equal(3)
	assert_float(BossWeakRules.window_time(n, 3.0, t)).is_equal(4.5)

func test_resist_hit_in_light_is_085_no_window() -> void:
	var d := BossLore.decide(true, -1, 0.0, 0.0, EFF, 0.85)
	assert_float(float(d.mult)).is_equal(0.85)
	assert_bool(d.open).is_false()
	assert_bool(d.resist).is_true()
	assert_float(float(BossLore.decide(false, -1, 0.0, 0.0, EFF, 0.85).mult)).is_equal(1.0)

func test_window_cooldown_8s() -> void:
	# a weak hit during the cooldown (window over) opens nothing
	var d := BossLore.decide(true, 1, 0.0, 6.0, EFF, 0.85)
	assert_bool(d.open).is_false()
	assert_float(float(d.mult)).is_equal(1.0)
	# the mean of the capped window: ×1.11, not the old passive ×1.3
	assert_float(BossWeakRules.mean_mult(5.0, 1.3, 8.0)).is_equal_approx(1.0 + 0.3 * 5.0 / 13.0, 0.0001)
	assert_float(BossWeakRules.mean_mult(5.0, 1.3, 8.0)).is_less(1.12)

func test_boss_weak_spawn_mult_removed() -> void:
	var src := FileAccess.get_file_as_string("res://src/run/run_director.gd")
	assert_bool(src.contains("weak_mult = ")).is_false()
	assert_bool(src.contains("BossWeakRules.dmg_mult")).is_false()
	assert_bool(BossWeakRules.new().has_method("dmg_mult")).is_false()

# ---------------- what a hit carries ----------------

func test_hit_tags_read_statuses_flare_element_and_remedy() -> void:
	var h := Hit.make(Hit.Kind.STRIKE, 1.0, 0.0, 0.0)
	h.shock = 1
	h.timers["blind"] = 2.0
	h.mods["lore_tag"] = "wormwood"
	var tags := BossWeakRules.hit_tags(h)
	assert_array(tags).contains(["perun", "dazhbog", "wormwood"])
	var f := Hit.make(Hit.Kind.FLARE, 1.0, 0.0, 0.0)
	f.mods["flare_element"] = "kupala"
	assert_array(BossWeakRules.hit_tags(f)).contains(["flare", "kupala"])
	assert_array(BossWeakRules.hit_tags(Hit.make(Hit.Kind.STRIKE, 1.0, 0.0, 0.0))).is_empty()

func test_any_flare_opens_a_plain_strike_does_not() -> void:
	var row: Dictionary = TBL.bosses.kiki
	assert_int(BossWeakRules.hit_verdict(Hit.make(Hit.Kind.FLARE, 1.0, 0.0, 0.0), row)).is_equal(1)
	assert_int(BossWeakRules.hit_verdict(Hit.make(Hit.Kind.STRIKE, 1.0, 0.0, 0.0), row)).is_equal(0)
	var w := Hit.make(Hit.Kind.STRIKE, 1.0, 0.0, 0.0)
	w.burn = 1.0
	assert_int(BossWeakRules.hit_verdict(w, row)).is_equal(-1)

# ---------------- words: card mark and Привал ----------------

func test_card_mark_says_what_opens_the_boss() -> void:
	assert_str(BossWeakRules.mark(["dazhbog"], "kiki", TBL)).is_equal("раскрывает Кикимору")
	assert_str(BossWeakRules.mark(["kupala"], "kiki", TBL)).is_equal("не раскрывает Кикимору")
	assert_str(BossWeakRules.mark(["veles"], "kiki", TBL)).is_equal("")

func test_haven_names_the_openers_in_light() -> void:
	var gods := { "dazhbog": { "name": "Дажбог" }, "perun": { "name": "Перун" } }
	var rem := { "wormwood": { "name": "полынь" } }
	var line := BossWeakRules.haven_line("kiki", "Кикимору", TBL, gods, rem)
	assert_str(line).contains("боится солнца")
	assert_str(line).contains("Кикимору раскрывают в свете: Дажбог, Перун, полынь, Вспышка")
	assert_str(BossWeakRules.haven_line("nobody", "x", TBL)).is_equal("")
