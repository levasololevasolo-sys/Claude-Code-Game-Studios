## BossIntro pure rules (src/enemies/boss_intro.gd): who closes the box on
## its own, how a line becomes box parts, and which portrait is used.
extends GdUnitTestSuite

func test_auto_close_for_real_player_waits_for_key() -> void:
	# Arrange / Act
	var auto := BossIntro.auto_close_for(false, PackedStringArray(["--fresh", "--seed=3", "--qa-out=/tmp/q"]), true, World.LEGACY_FLAGS)
	# Assert
	assert_bool(auto).is_false()

func test_auto_close_for_scripted_hero_closes_itself() -> void:
	assert_bool(BossIntro.auto_close_for(true, PackedStringArray(), false)).is_true()

func test_auto_close_for_check_run_closes_itself() -> void:
	assert_bool(BossIntro.auto_close_for(false, PackedStringArray(["--miniboss-check=/tmp/x"]), true)).is_true()

func test_auto_close_for_bot_flag_closes_itself() -> void:
	assert_bool(BossIntro.auto_close_for(false, PackedStringArray(["--boss-fight=kikimora"]), true, World.LEGACY_FLAGS)).is_true()

func test_auto_close_for_intro_check_keeps_real_box() -> void:
	assert_bool(BossIntro.auto_close_for(false, PackedStringArray(["--boss-intro-check=/tmp/x"]), false, World.LEGACY_FLAGS)).is_false()

func test_parts_of_plain_line_one_part_with_name() -> void:
	# Act
	var parts := BossIntro.parts_of("Поднимите мне веки...", [], "Вий", Color.GOLD)
	# Assert
	assert_int(parts.size()).is_equal(1)
	assert_str(String(parts[0].name)).is_equal("Вий")
	assert_str(String(parts[0].text)).is_equal("Поднимите мне веки...")

func test_parts_of_empty_line_no_box() -> void:
	assert_array(BossIntro.parts_of("  ", [], "Вий", Color.GOLD)).is_empty()

func test_parts_of_chorus_one_part_per_head() -> void:
	# Arrange
	var chorus := [{ "name": "Левая", "text": "Раз.", "colour": Color.RED }, { "name": "Средняя", "text": "Два.", "colour": Color.GREEN }, { "name": "Правая", "text": "", "colour": Color.BLUE }]
	# Act
	var parts := BossIntro.parts_of("Раз. Два.", chorus, "Змей Горыныч", Color.GOLD)
	# Assert: the empty head is skipped, each head keeps its name and colour
	assert_int(parts.size()).is_equal(2)
	assert_str(String(parts[1].name)).is_equal("Средняя")
	assert_that(parts[0].colour).is_equal(Color.RED)

func test_portrait_source_prefers_painted_then_poster_then_sheet() -> void:
	assert_str(BossIntro.portrait_source(true, true, true)).is_equal("painted")
	assert_str(BossIntro.portrait_source(false, true, true)).is_equal("poster")
	assert_str(BossIntro.portrait_source(false, false, true)).is_equal("sheet")
	assert_str(BossIntro.portrait_source(false, false, false)).is_equal("")
