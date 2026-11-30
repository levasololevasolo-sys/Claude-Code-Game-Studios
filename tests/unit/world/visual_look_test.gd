## VisualLook (visuals.json "looks"): picking a look, laying it over a location
## block, and the backdrop haze by layer depth.
extends GdUnitTestSuite

func after_test() -> void:
	VisualLook.use("")

func test_name_from_reads_the_look_flag_else_the_fallback() -> void:
	assert_str(VisualLook.name_from(PackedStringArray(["--fresh", "--look=moon"]), "")).is_equal("moon")
	assert_str(VisualLook.name_from(PackedStringArray(["--fresh"]), "dark")).is_equal("dark")

func test_merged_lays_over_keys_and_skips_notes() -> void:
	var out := VisualLook.merged({ "sat": 0.9, "glow": 0.8 }, { "sat": 1.2, "_note": "x" })
	assert_float(float(out.sat)).is_equal(1.2)
	assert_float(float(out.glow)).is_equal(0.8)
	assert_bool(out.has("_note")).is_false()

func test_no_look_changes_nothing() -> void:
	VisualLook.use("")
	assert_float(VisualLook.dk_mult()).is_equal(1.0)
	assert_dict(VisualLook.post({ "sat": 1.1 })).is_equal({ "sat": 1.1 })

func test_moon_look_brightens_the_grade_and_leaves_cave_darkness_alone() -> void:
	VisualLook.use("moon")
	# the surface darkness is tuning surface_dark_mult; the look must not dim caves too
	assert_float(VisualLook.dk_mult()).is_equal(1.0)
	assert_float(float(VisualLook.grade({}).get("bright", 1.0))).is_greater(1.0)

func test_moon_is_the_default_look() -> void:
	assert_str(String(ProjectSettings.get_setting(VisualLook.SETTING, ""))).is_equal("moon")

func test_far_layers_take_more_haze() -> void:
	assert_float(Backdrop.haze_for(0.45, 0.1)).is_greater(Backdrop.haze_for(0.45, 0.6))
	assert_float(Backdrop.haze_for(0.45, 1.0)).is_equal(0.0)
