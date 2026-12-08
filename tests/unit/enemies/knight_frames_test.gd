## M7: the Навий витязь plays the animations painted on the PC
## (knight_pc.py): idle, walk, wind-up, lunge, guard, hurt and death.
extends GdUnitTestSuite

func _sheets() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(String(Tune.data.knight_sheets)))

func test_every_knight_anim_has_a_full_sheet() -> void:
	var m := _sheets()
	var dir := String(Tune.data.knight_sheets).get_base_dir() + "/"
	for s: String in ["idle", "walk", "wind", "lunge", "guard", "hurt", "death"]:
		var row: Dictionary = m.anims.get(s, {})
		assert_bool(row.is_empty()).override_failure_message("no anim " + s).is_false()
		var tex: Texture2D = load(dir + String(row.sheet))
		assert_object(tex).override_failure_message(s).is_not_null()
		assert_int(tex.get_width()).is_equal(int(m.cell[0]) * int(row.frames))
		assert_int(tex.get_height()).is_equal(int(m.cell[1]))

func test_the_armless_set_covers_the_fighting_anims() -> void:
	var m := _sheets()
	var dir := String(Tune.data.knight_sheets).get_base_dir() + "/"
	for s: String in ["idle", "walk", "wind", "lunge", "guard"]:
		var row: Dictionary = m.anims[s]
		assert_bool(row.has("bare")).override_failure_message("no armless " + s).is_true()
		var tex: Texture2D = load(dir + String(row.bare))
		assert_object(tex).override_failure_message(s).is_not_null()
		assert_int(tex.get_width()).is_equal(int(m.cell[0]) * int(row.frames))

func test_frame_at_loops_or_holds_the_last_frame() -> void:
	var loop := { "frames": 4, "fps": 10.0, "loop": true }
	var once := { "frames": 4, "fps": 10.0, "loop": false }
	assert_int(Knight.frame_at(loop, 0.0)).is_equal(0)
	assert_int(Knight.frame_at(loop, 0.25)).is_equal(2)
	assert_int(Knight.frame_at(loop, 0.45)).is_equal(0)
	assert_int(Knight.frame_at(once, 0.45)).is_equal(3)
	assert_int(Knight.frame_at(once, -1.0)).is_equal(0)

func test_rest_and_other_states_fall_back_to_idle() -> void:
	var anims := { "walk": {}, "idle": {} }
	assert_str(Knight.anim_for("walk", anims)).is_equal("walk")
	assert_str(Knight.anim_for("rest", anims)).is_equal("idle")

func test_anim_key_plays_death_then_hurt_then_the_state() -> void:
	var anims := { "walk": {}, "idle": {}, "hurt": {}, "death": {} }
	assert_str(Knight.anim_key("walk", anims, true, true)).is_equal("death")
	assert_str(Knight.anim_key("walk", anims, false, true)).is_equal("hurt")
	assert_str(Knight.anim_key("walk", anims, false, false)).is_equal("walk")
	assert_str(Knight.anim_key("walk", { "walk": {}, "idle": {} }, true, true)).is_equal("walk")

func test_a_knight_loads_its_frames() -> void:
	var k: Knight = auto_free(Knight.new())
	k._load_stats()
	assert_bool(k._frames.has("lunge") and k._frames.has("death") and k._frames.has("hurt")).is_true()
	assert_bool(k._frames.has("walk_bare") and k._frames.has("guard_bare")).is_true()
