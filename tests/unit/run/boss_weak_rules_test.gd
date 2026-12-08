## «Чем светить» for bosses (CD-5 + SD-02, was С-14): card tags, verdicts and
## the shipped boss rules. The window rules are in tests/unit/lore/light_weakness_test.gd.
extends GdUnitTestSuite

const TBL := { "weak_step_t": 0.5, "weak_n_max": 4, "resist_mult": 0.85,
	"bosses": { "kiki": { "against": "Кикиморы", "accus": "Кикимору", "tale": "боится солнца", "weak_tags": ["dazhbog", "wormwood"], "resist": ["kupala"] } } }

func test_rune_tags_take_god_or_duo_gods() -> void:
	assert_array(BossWeakRules.rune_tags({ "god": "perun" })).is_equal(["perun"])
	assert_array(BossWeakRules.rune_tags({ "gods": ["perun", "veles"] })).is_equal(["perun", "veles"])

func test_verdict_weak_beats_resist() -> void:
	var r: Dictionary = TBL.bosses.kiki
	assert_int(BossWeakRules.verdict(["kupala", "dazhbog"], r)).is_equal(1)
	assert_int(BossWeakRules.verdict(["kupala"], r)).is_equal(-1)
	assert_int(BossWeakRules.verdict(["perun"], r)).is_equal(0)

func test_marks_fall_back_to_the_genitive_without_accus() -> void:
	var t := { "bosses": { "x": { "against": "Лиха", "weak_tags": ["salt"] } } }
	assert_str(BossWeakRules.mark(["salt"], "x", t)).is_equal("раскрывает Лиха")
	assert_str(BossWeakRules.mark(["salt"], "nobody", t)).is_equal("")

func test_from_enemies_reads_the_lore_block() -> void:
	var e := { "_lore": { "boss_rules": TBL } }
	assert_dict(BossWeakRules.from_enemies(e)).is_equal(TBL)
	assert_dict(BossWeakRules.from_enemies({})).is_empty()
