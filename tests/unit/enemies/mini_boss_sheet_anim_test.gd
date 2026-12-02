## MiniBoss.sheet_anim: which drawn sheet a хозяин места shows
## (art-director TZ VD-01; sheets idle, move, attack1..3, hurt, death, kneel).
extends GdUnitTestSuite


func test_sheet_anim_dead_waiting_for_finisher_kneels() -> void:
	assert_str(MiniBoss.sheet_anim("idle", "attack1", true, true, false)).is_equal("kneel")


func test_sheet_anim_dead_without_finisher_dies() -> void:
	assert_str(MiniBoss.sheet_anim("idle", "attack1", true, false, false)).is_equal("death")


func test_sheet_anim_move_in_progress_shows_its_attack() -> void:
	assert_str(MiniBoss.sheet_anim("wind", "attack2", false, false, true)).is_equal("attack2")


func test_sheet_anim_idle_walking_shows_move() -> void:
	assert_str(MiniBoss.sheet_anim("idle", "attack1", false, false, true)).is_equal("move")


func test_sheet_anim_idle_standing_shows_idle() -> void:
	assert_str(MiniBoss.sheet_anim("idle", "attack1", false, false, false)).is_equal("idle")


func test_sheet_anim_roar_standing_shows_idle() -> void:
	assert_str(MiniBoss.sheet_anim("roar", "attack3", false, false, false)).is_equal("idle")


func test_sheet_fallback_keeps_anim_the_set_has() -> void:
	var has := func(a: String) -> bool: return a in ["idle", "attack1", "death"]
	assert_str(MiniBoss.sheet_fallback("attack1", has)).is_equal("attack1")


func test_sheet_fallback_death_sinks_to_kneel_when_no_death_sheet() -> void:
	var has := func(a: String) -> bool: return a in ["idle", "kneel"]
	assert_str(MiniBoss.sheet_fallback("death", has)).is_equal("kneel")


func test_sheet_fallback_missing_attack_shows_idle() -> void:
	var has := func(a: String) -> bool: return a in ["idle", "kneel"]
	assert_str(MiniBoss.sheet_fallback("attack2", has)).is_equal("idle")


func test_sheet_fallback_death_without_kneel_shows_idle() -> void:
	var has := func(a: String) -> bool: return a == "idle"
	assert_str(MiniBoss.sheet_fallback("death", has)).is_equal("idle")
