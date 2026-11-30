## The font task (2026-11-30): UiFont gives PT Serif Bold for text and Ruslan
## Display for headings, both with the bundled DejaVu symbols as fallback.
extends GdUnitTestSuite

func test_text_font_is_pt_serif_with_symbols() -> void:
	# Arrange / Act
	var f := UiFont.get_font()
	# Assert
	assert_str(f.resource_path).is_equal(UiFont.PATH)
	assert_bool(f.fallbacks.has(load(UiFont.SYMBOLS))).is_true()

func test_get_font_returns_one_cached_instance() -> void:
	assert_object(UiFont.get_font()).is_same(UiFont.get_font())

func test_title_is_ruslan_falling_back_to_text_then_symbols() -> void:
	# Act
	var t := UiFont.title()
	# Assert
	assert_str(t.resource_path).is_equal(UiFont.PATH_TITLE)
	assert_int(t.fallbacks.find(UiFont.get_font())).is_less(t.fallbacks.find(load(UiFont.SYMBOLS)))
	assert_object(UiFont.title()).is_same(t)

func test_fonts_cover_cyrillic_latin_digits() -> void:
	var sample := "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдеёжзийклмнопрстуфхцчшщъыьэюяABCXYZabcxyz0123456789%«»—"
	for f: Font in [UiFont.get_font(), UiFont.title(), UiFont.variant(UiFont.PATH_ITALIC)]:
		var missing := ""
		for ch in sample:
			if not f.has_char(ch.unicode_at(0)):
				missing += ch
		assert_str(missing).override_failure_message("%s lacks %s" % [f.resource_path, missing]).is_empty()

func test_symbols_reach_through_fallback() -> void:
	# «← ★ ●» are not in PT Serif; the DejaVu subset carries them
	var sym := load(UiFont.SYMBOLS) as Font
	for ch in "←★●▲":
		assert_bool(sym.has_char(ch.unicode_at(0))).override_failure_message(ch).is_true()

func test_with_fallbacks_appends_once_and_skips_self_and_null() -> void:
	# Arrange
	var a := FontVariation.new()
	var b := FontVariation.new()
	# Act
	UiFont.with_fallbacks(a, [b, null, a])
	UiFont.with_fallbacks(a, [b])
	# Assert
	assert_int(a.fallbacks.size()).is_equal(1)
	assert_object(a.fallbacks[0]).is_same(b)

func test_title_to_sets_the_heading_font_on_a_control() -> void:
	var l := auto_free(Label.new()) as Label
	UiFont.title_to(l)
	assert_object(l.get_theme_font("font")).is_same(UiFont.title())

func test_variant_falls_back_to_text_font_when_missing() -> void:
	assert_object(UiFont.variant("res://nope.ttf")).is_same(UiFont.get_font())

func test_px_unchanged() -> void:
	assert_int(UiFont.px_at(18, 1.5)).is_equal(27)
	assert_int(UiFont.px_at(14, 1.0)).is_equal(14)
