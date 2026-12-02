## Кощей's bone teleport has its own drawn sheet (boss-redraw): while the bones
## glow (tele_t > 0) in "idle" the skin shows "teleport"; other states keep st.
extends GdUnitTestSuite

func _k() -> KoscheiBoss:
	return auto_free(LairBoss.make("koschei")) as KoscheiBoss

func test_teleport_shows_while_the_bones_glow() -> void:
	var k := _k()
	k.st = "idle"
	k.tele_t = 0.5
	assert_str(k.skin_st()).is_equal("teleport")

func test_idle_without_teleport_stays_idle() -> void:
	var k := _k()
	k.st = "idle"
	k.tele_t = 0.0
	assert_str(k.skin_st()).is_equal("idle")

func test_other_states_win_over_the_teleport() -> void:
	var k := _k()
	k.st = "dash_w"
	k.tele_t = 0.5
	assert_str(k.skin_st()).is_equal("dash_w")

func test_registry_has_the_teleport_row_and_sheet() -> void:
	var reg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/sprites/enemies_drawn/enemies_drawn_koschei.json"))
	var row: Dictionary = reg.kinds.koschei
	assert_bool((row.anims as Dictionary).has("teleport")).is_true()
	assert_str(String((row.states.teleport as Dictionary).anim)).is_equal("teleport")
	assert_bool(ResourceLoader.exists("res://assets/art/sprites/enemies_drawn/koschei/koschei_teleport.png")).is_true()
