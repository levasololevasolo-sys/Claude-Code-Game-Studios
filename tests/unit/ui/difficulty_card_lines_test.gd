## Review r2 D23: every difficulty card lists the same six lines in words.
extends GdUnitTestSuite

const T := { "levels": {
	"easy": { "enemy_dmg": 0.6, "enemy_hp": 1.0, "heal": 1.5, "embers": 1.0, "windup": 1.2, "revives": 1 },
	"plain": { "enemy_dmg": 1.0, "enemy_hp": 1.0, "heal": 1.0, "embers": 1.0, "windup": 1.0, "revives": 0 },
	"hard": { "enemy_dmg": 1.3, "enemy_hp": 1.0, "heal": 1.0, "embers": 1.0, "windup": 0.88, "revives": 0 },
} }

func test_designed_level_lists_all_lines() -> void:
	var lines := DifficultyChoiceScreen.card_lines("plain", T)
	assert_int(lines.size()).is_equal(6)
	assert_str(lines[0]).is_equal("Урон врагов: как задумано")
	assert_str(lines[5]).is_equal("Узелок Пряхи: нет")

func test_changed_values_read_as_percent_words() -> void:
	var easy := DifficultyChoiceScreen.card_lines("easy", T)
	assert_str(easy[0]).is_equal("Урон врагов: −40%")
	assert_str(easy[4]).is_equal("Замах врагов: дольше на 20%")
	assert_str(easy[5]).is_equal("Узелок Пряхи: 1 за забег")
	var hard := DifficultyChoiceScreen.card_lines("hard", T)
	assert_str(hard[0]).is_equal("Урон врагов: +30%")
	assert_str(hard[4]).is_equal("Замах врагов: быстрее на 12%")

func test_every_card_has_the_same_line_count() -> void:
	assert_int(DifficultyChoiceScreen.card_lines("easy", T).size()).is_equal(DifficultyChoiceScreen.card_lines("hard", T).size())
