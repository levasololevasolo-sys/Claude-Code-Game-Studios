## Ф3: the «Лампа» meeting draws the painted чур-лампа (meeting_lamp.py) —
## lit, dying below LAMP_DYING_AT of the чур's hp, out once drained — and
## all three states ship at one size so they swap in place.
extends GdUnitTestSuite

func test_lamp_state_follows_hp_and_out() -> void:
	assert_str(EncounterSite.lamp_art_path(1.0, false)).ends_with("_lit.webp")
	assert_str(EncounterSite.lamp_art_path(EncounterSite.LAMP_DYING_AT - 0.01, false)).ends_with("_dying.webp")
	assert_str(EncounterSite.lamp_art_path(1.0, true)).ends_with("_out.webp")

func test_three_lamp_states_ship_at_one_size() -> void:
	var size := Vector2.ZERO
	for st: String in ["lit", "dying", "out"]:
		var p := EncounterSite.LAMP_ART % st
		assert_bool(ResourceLoader.exists(p)).override_failure_message(p).is_true()
		var tex: Texture2D = load(p)
		if size == Vector2.ZERO:
			size = tex.get_size()
		assert_vector(tex.get_size()).is_equal(size)
