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
