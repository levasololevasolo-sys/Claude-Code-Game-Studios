## The painted Flare ring (PLACEHOLDERS: fx_vspyshka_wave was on disk but never
## loaded): its data row points at the shipped sheet, the frames step through
## the run in order and the ring grows from the light radius outwards.
extends GdUnitTestSuite

func _spec() -> Dictionary:
	return Tune.table("vfx").get("flare_wave", {})

func test_the_sheet_ships_and_matches_its_row() -> void:
	var s := _spec()
	assert_bool(ResourceLoader.exists(String(s.get("file", "")))).is_true()
	var tex := load(String(s.file)) as Texture2D
	assert_float(tex.get_size().x).is_equal(float(s.cell) * float(s.frames))
	assert_int((s.ring_r as Array).size()).is_equal(int(s.frames))

func test_frames_step_in_order() -> void:
	assert_int(FlareWave.frame_at(0.0, 6)).is_equal(0)
	assert_int(FlareWave.frame_at(0.5, 6)).is_equal(3)
	assert_int(FlareWave.frame_at(1.0, 6)).is_equal(5)
	assert_int(FlareWave.frame_at(-1.0, 6)).is_equal(0)

func test_ring_grows_from_the_light_out() -> void:
	assert_float(FlareWave.radius_at(0.0, 200.0, 1100.0)).is_equal(200.0)
	assert_float(FlareWave.radius_at(1.0, 200.0, 1100.0)).is_equal(1100.0)
	assert_float(FlareWave.radius_at(0.5, 200.0, 1100.0)).is_greater(650.0)

func test_fire_runs_once_and_stops() -> void:
	var fw: FlareWave = auto_free(FlareWave.new())
	fw.hero_of = func() -> Vector2: return Vector2.ZERO
	add_child(fw)
	fw.fire(300.0)
	assert_float(fw.t).is_equal(0.0)
	assert_float(fw.r0).is_equal(300.0)
	fw._process(float(_spec().get("time", 0.55)) + 0.01)
	assert_float(fw.t).is_equal(-1.0)

func test_darkness_owns_a_flare_wave() -> void:
	var src := FileAccess.get_file_as_string("res://src/amulet/darkness.gd")
	assert_bool(src.contains("FlareWave.new()") and src.contains("flare_wave.fire(")).is_true()
