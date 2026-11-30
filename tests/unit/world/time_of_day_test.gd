## TimeOfDay (owner 2026-11-30: day, dusk and night locations instead of one
## dark night): time of a location, `<key>_<time>` twins, the time row laid
## under a style, and the shipped data (every location has a valid time, the
## forest and frost are day, the base is dusk).
extends GdUnitTestSuite

const TOD := {
	"base": "dusk",
	"day": { "sky_body": "sun", "grade": { "bright": 1.3, "sat": 1.1 }, "post": { "sat": 1.2 }, "ambient": "#ffffff" },
	"night": { "sky_body": "moon", "grade": { "haze": 0.4 } },
}

func test_of_loc_reads_time_and_base_and_falls_back_to_night() -> void:
	assert_str(TimeOfDay.of_loc({ "time": "day" }, false, TOD)).is_equal("day")
	assert_str(TimeOfDay.of_loc({ "time": "day" }, true, TOD)).is_equal("dusk")
	assert_str(TimeOfDay.of_loc({}, false, TOD)).is_equal("night")
	assert_str(TimeOfDay.of_loc({ "time": "noon" }, false, TOD)).is_equal("night")

func test_pick_takes_twins_and_drops_them() -> void:
	var d := { "a": 1, "a_day": 2, "a_night": 3, "b": 4, "post_day": 5 }
	assert_dict(TimeOfDay.pick(d, "day")).is_equal({ "a": 2, "b": 4, "post": 5 })
	assert_dict(TimeOfDay.pick(d, "night")).is_equal({ "a": 3, "b": 4 })
	assert_dict(TimeOfDay.pick(d, "dusk")).is_equal({ "a": 1, "b": 4 })

func test_layered_skips_notes() -> void:
	assert_dict(TimeOfDay.layered({ "a": 1 }, { "a": 2, "_note": "x", "b": 3 })).is_equal({ "a": 2, "b": 3 })
	assert_dict(TimeOfDay.layered({ "a": 1 }, null)).is_equal({ "a": 1 })

func test_resolve_layers_row_under_style_and_picks_layers() -> void:
	var vis := {
		"post": { "sat": 1.4 }, "grade_day": { "sat": 1.5 },
		"layers": [{ "tex_list": ["n.png"], "tex_list_day": [] }],
	}
	var r := TimeOfDay.resolve(vis, "day", TOD, { "contrast": 0.9, "bright": 1.0 })
	assert_float(float(r.post.sat)).is_equal(1.4)  # the style's own post wins
	assert_float(float(r.grade.bright)).is_equal(1.3)  # the time row over the global grade
	assert_float(float(r.grade.sat)).is_equal(1.5)  # the style's day grade over the row
	assert_float(float(r.grade.contrast)).is_equal(0.9)  # the global grade stays under
	assert_array(r.layers[0].tex_list).is_empty()
	assert_str(String(r.sky_body)).is_equal("sun")
	assert_str(String(r.ambient)).is_equal("#ffffff")
	assert_str(String(r.time)).is_equal("day")

func test_resolve_keeps_the_style_sky_body() -> void:
	var r := TimeOfDay.resolve({ "sky_body": "none" }, "day", TOD, {})
	assert_str(String(r.sky_body)).is_equal("none")

func test_shipped_locations_have_a_time_and_no_darkness() -> void:
	var locs: Dictionary = Tune.table("locations")
	for k: String in ["1", "2", "3", "4", "5"]:
		var l: Dictionary = locs[k]
		assert_bool(String(l.get("time", "")) in TimeOfDay.TIMES).override_failure_message(k).is_true()
		assert_bool(l.has("darkness")).override_failure_message(k).is_false()
	assert_str(String(locs["2"].time)).is_equal("day")
	assert_str(String(locs["3"].time)).is_equal("day")
	assert_str(String(locs["1"].time)).is_equal("night")

func test_shipped_table_has_every_time_and_a_dusk_base() -> void:
	var t := TimeOfDay.table()
	assert_str(String(t.base)).is_equal("dusk")
	for time: String in TimeOfDay.TIMES:
		assert_bool(TimeOfDay.row(time, t).has("grade")).override_failure_message(time).is_true()
	assert_str(TimeOfDay.sky_body("day")).is_equal("sun")
	assert_str(TimeOfDay.sky_body("night")).is_equal("moon")

func test_day_grade_is_brighter_than_night() -> void:
	var t := TimeOfDay.table()
	var day := float(TimeOfDay.row("day", t).grade.get("bright", 1.0))
	var night := float(TimeOfDay.row("night", t).grade.get("bright", 1.0))
	assert_float(day).is_greater(night)

func test_sun_rays_sit_over_the_far_layers() -> void:
	var layers := [{ "scale": 0.12 }, { "scale": 0.35 }, { "scale": 0.6 }]
	assert_int(SunRays.layer_z(layers, 0.4)).is_equal(2)
	assert_int(SunRays.layer_z(layers, 0.05)).is_equal(0)
	assert_int(SunRays.layer_z([], 0.4)).is_equal(0)

func test_omen_sign_is_a_sun_by_day_except_moon_phases() -> void:
	assert_str(FeaturesOverlay.sign_kind("sorochiy", "day")).is_equal("sun")
	assert_str(FeaturesOverlay.sign_kind("novolunie", "day")).is_equal("sickle")
	assert_str(FeaturesOverlay.sign_kind("polnolunie", "day")).is_equal("full")
	assert_str(FeaturesOverlay.sign_kind("sorochiy", "night")).is_equal("sickle")
	assert_str(FeaturesOverlay.sign_kind("sorochiy", "dusk")).is_equal("sickle")
