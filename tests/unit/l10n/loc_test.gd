## Loc (redesign-plan Т-12): Russian is the source and passes through; under
## English a row without en falls back to the Russian; keys, exact text and
## %d / %s / {name} templates (with translated captures) resolve.
extends GdUnitTestSuite

## Fixture rows (not the shipped csv).
func _rows() -> Array:
	return [
		PackedStringArray(["key", "ru", "en", "context"]),
		PackedStringArray(["DLG_A", "Ждан вернулся.", "Zhdan is back.", "dialogue.json:lines[a]"]),
		PackedStringArray(["gods.json:perun/name", "Перун", "Perun", "gods.json"]),
		PackedStringArray(["gd:1", "Дар бога: %s — выбери руну", "Gift of %s: pick a rune", "rune_offer"]),
		PackedStringArray(["gd:2", "Слот %d · Пусто", "Slot %d · Empty", "main_menu"]),
		PackedStringArray(["gd:3", "Здравствуй, {hero}.", "Hail, {hero}.", "dialogue"]),
		PackedStringArray(["gd:4", "Нет перевода", "", "untranslated"]),
	]

func before_test() -> void:
	Loc.load_rows(_rows())

func after_test() -> void:
	Loc.reset()
	Loc.lang = "ru"
	TranslationServer.set_locale("ru")

func test_russian_passes_through_untouched() -> void:
	Loc.lang = "ru"
	assert_str(Loc.t("Перун")).is_equal("Перун")
	assert_str(Loc.key("DLG_A", "Ждан вернулся.")).is_equal("Ждан вернулся.")

func test_missing_en_falls_back_to_ru() -> void:
	Loc.lang = "en"
	assert_str(Loc.t("Нет перевода")).is_equal("Нет перевода")
	assert_str(Loc.t("Совсем неизвестная строка")).is_equal("Совсем неизвестная строка")
	assert_str(Loc.key("DLG_NONE", "Запасная строка")).is_equal("Запасная строка")

func test_exact_and_keyed_hits() -> void:
	Loc.lang = "en"
	assert_str(Loc.t("Перун")).is_equal("Perun")
	assert_str(Loc.t("DLG_A")).is_equal("Zhdan is back.")
	assert_str(Loc.key("DLG_A", "другой русский текст")).is_equal("Zhdan is back.")
	assert_str(Loc.t("  Перун")).is_equal("  Perun")

func test_templates_fill_and_translate_captures() -> void:
	Loc.lang = "en"
	assert_str(Loc.t("Слот 3 · Пусто")).is_equal("Slot 3 · Empty")
	assert_str(Loc.t("Дар бога: Перун — выбери руну")).is_equal("Gift of Perun: pick a rune")
	assert_str(Loc.t("Здравствуй, Ждан.")).is_equal("Hail, Ждан.")

func test_template_needs_cyrillic_fixed_text() -> void:
	assert_bool(Loc.make_template("%s %s", "%s %s").is_empty()).is_true()
	assert_bool(Loc.make_template("Без подстановок", "No slots").is_empty()).is_true()
	assert_bool(Loc.make_template("ур. %d", "lv. %d").is_empty()).is_false()

func test_unknown_language_falls_back_to_ru() -> void:
	Loc.set_lang("xx")
	assert_str(Loc.lang).is_equal("ru")
	assert_str(Loc.t("Перун")).is_equal("Перун")

func test_shipped_csv_parses_with_header() -> void:
	var rows := Loc.read_csv(Loc.CSV_PATH)
	assert_bool(rows.size() > 1).is_true()
	assert_str(String((rows[0] as PackedStringArray)[0])).is_equal("key")

func test_prefix_rows_translate_concatenations() -> void:
	Loc.load_rows([PackedStringArray(["key", "ru", "en", "context"]),
		PackedStringArray(["gd:p", "против ", "vs ", "boss_weak"]),
		PackedStringArray(["bw", "Кикиморы", "Kikimora", "boss_weak.json"])])
	Loc.lang = "en"
	assert_str(Loc.t("против Кикиморы")).is_equal("vs Kikimora")
	assert_str(Loc.t("против Лиха")).is_equal("vs Лиха")
