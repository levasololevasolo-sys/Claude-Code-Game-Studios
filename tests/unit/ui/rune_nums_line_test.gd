## Review P1-4: rune cards show their numbers and what the next level gives.
extends GdUnitTestSuite

const CFG := { "max": 2, "labels": { "amount": "сила", "jumps": "прыжков" } }

func test_new_rune_shows_level_one_numbers() -> void:
	assert_str(RuneOfferScreen.nums_line({ "amount": [2, 3, 4], "desc": "x" }, 0, CFG)).is_equal("сила 2")

func test_level_up_shows_arrow() -> void:
	assert_str(RuneOfferScreen.nums_line({ "amount": [2, 3, 4], "jumps": [0, 1, 2] }, 1, CFG)).is_equal("сила 2 → 3, прыжков 0 → 1")

func test_unlabelled_fields_hidden() -> void:
	assert_str(RuneOfferScreen.nums_line({ "secret": [1, 2] }, 0, CFG)).is_equal("")

func test_fraction_formatting() -> void:
	assert_str(RuneOfferScreen.nums_line({ "amount": [0.25, 0.5] }, 1, CFG)).is_equal("сила 0.25 → 0.5")

func test_zero_on_new_rune_hidden() -> void:
	assert_str(RuneOfferScreen.nums_line({ "jumps": [0, 1, 2] }, 0, CFG)).is_equal("")

# Review r2 D22: game words and units instead of «сила 1».
const WORDS := {
	"max": 2,
	"formats": { "heat": { "fmt": "урон по горящим {v}", "as": "pct" }, "cd": { "fmt": "перезарядка {v}", "as": "less" },
		"dash_dmg": { "fmt": "урон рывка {v}", "as": "x" }, "amount": { "fmt": "сила {v}", "as": "plain" } },
	"status": { "burn": { "fmt": "горение {v}", "as": "sec", "time": true }, "shock": { "fmt": "зарядов: {v}", "as": "ceil" } },
	"rune": { "moth": { "jumps": { "fmt": "прыжков: +{v}", "as": "plain" } } },
}

func test_multiplier_reads_as_percent() -> void:
	assert_str(RuneOfferScreen.nums_line({ "heat": [1.3, 1.45, 1.6] }, 0, WORDS)).is_equal("урон по горящим +30%")

func test_level_up_shows_both_values_with_units() -> void:
	assert_str(RuneOfferScreen.nums_line({ "heat": [1.3, 1.45, 1.6] }, 1, WORDS)).is_equal("урон по горящим +30% → +45%")

func test_status_amount_reads_as_seconds() -> void:
	var row := { "status": "burn", "amount": [1, 1.5, 2] }
	assert_str(RuneOfferScreen.nums_line(row, 0, WORDS, { "burn_time": 3.0 })).is_equal("горение 3 с")

func test_status_without_time_is_hidden() -> void:
	assert_str(RuneOfferScreen.nums_line({ "status": "burn", "amount": [1] }, 0, WORDS, {})).is_equal("")

func test_stack_status_counts_up() -> void:
	assert_str(RuneOfferScreen.nums_line({ "status": "shock", "amount": [1, 1, 2] }, 2, WORDS)).is_equal("зарядов: 1 → 2")

func test_less_and_times_modes_read_as_words() -> void:
	assert_str(RuneOfferScreen.nums_line({ "cd": [0.55], "dash_dmg": [3] }, 0, WORDS)).is_equal("перезарядка −45%, урон рывка ×3")

func test_per_rune_override_wins() -> void:
	assert_str(RuneOfferScreen.nums_line({ "jumps": [1, 1, 2] }, 0, WORDS, {}, "moth")).is_equal("прыжков: +1")

func test_level_text_matches_summary_levels() -> void:
	assert_str(RuneOfferScreen.level_text(0)).is_equal("ур. 1")
	assert_str(RuneOfferScreen.level_text(1)).is_equal("ур. 1 → 2")
	assert_str(RuneOfferScreen.level_text(3)).is_equal("ур. 3")

# Review r2 D26: a card of the title's god does not repeat the god.
func test_card_head_skips_title_god() -> void:
	var nm := func(g: String) -> String: return g.to_upper()
	assert_str(RuneOfferScreen.card_head(["perun"], "perun", "take", 0, nm)).is_equal("ур. 1")
	assert_str(RuneOfferScreen.card_head(["perun", "veles"], "perun", "take", 0, nm)).is_equal("PERUN + VELES · ур. 1")
	assert_str(RuneOfferScreen.card_head(["svarog"], "", "forge", -1, nm)).is_equal("")

# ТЗ SD-01: a duo's single numbers show when the duo has its own words.
func test_duo_single_number_reads_with_per_rune_words() -> void:
	var cfg := { "max": 2, "formats": { "jumps": { "fmt": "ещё {v}", "as": "plain" } },
		"rune": { "duo_x": { "bounce": { "fmt": "отскоков: {v}", "as": "plain" } } } }
	assert_str(RuneOfferScreen.nums_line({ "blind": 0.5, "bounce": 2, "jumps": 1 }, 0, cfg, {}, "duo_x")).is_equal("отскоков: 2")
	assert_str(RuneOfferScreen.nums_line({ "bounce": 2, "jumps": 1 }, 0, cfg, {}, "duo_y")).is_equal("")
