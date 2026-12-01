## Bug 2026-12-01 (a ~15 s freeze behind the haven door): the haven prebuilds
## the level of every next_loc door with level_params(..., loc_key, path) while
## the run is still on the old tier. The request must equal the one the door
## makes after the route, tier and path change, or the prebuilt level is
## discarded and built in place again.
extends GdUnitTestSuite

var _old_active: Array

func before_test() -> void:
	_old_active = RunRoute.active

func after_test() -> void:
	RunRoute.active = _old_active

func _director(route: Array) -> RunDirector:
	var d: RunDirector = auto_free(RunDirector.new())
	d.game = Engine.get_main_loop().root.get_node("/root/Game")
	var r := RunState.new()
	r.run_seed = 808583795
	r.tier = 1
	r.route = route
	d.run = r
	RunRoute.bind(r)
	return d

## The request the door makes: what enter_door changes, then _enter_level's call.
func _door_request(d: RunDirector, k: String, path: String, unl: Dictionary) -> Dictionary:
	d.run.route = RunRoute.pick(d.run.route, d.run.tier + 1, k, Tune.data)
	RunRoute.bind(d.run)
	d.run.tier += 1
	d.run.path = path
	var lib := String(RunRoute.row(d.run.tier).get("lib", "swamp"))
	return d.level_params(d.run.run_seed, d.run.tier, lib, unl)

func _haven_request(d: RunDirector, k: String, path: String, unl: Dictionary) -> Dictionary:
	var lib := String((Tune.table("locations").get(k, {}) as Dictionary).get("lib", "swamp"))
	return d.level_params(d.run.run_seed, d.run.tier + 1, lib, unl, false, k, path)

func test_haven_request_for_the_linear_next_location_matches_the_door() -> void:
	var d := _director([])
	var unl := DoorRules.unlocks(3, 1, ["kupala", "perun"], Tune.data)
	var pre := _haven_request(d, "2", "", unl)
	var door := _door_request(d, "2", "", unl)
	assert_int(RunDirector.level_key(pre)).is_equal(RunDirector.level_key(door))

func test_haven_request_for_a_swapped_location_matches_the_door() -> void:
	var d := _director([])
	var unl := DoorRules.unlocks(3, 1, ["kupala"], Tune.data)
	var pre := _haven_request(d, "3", "", unl)  # Царство Морены at tier 2
	var door := _door_request(d, "3", "", unl)
	assert_str(String(door.lib_id)).is_equal("frost")
	assert_int(RunDirector.level_key(pre)).is_equal(RunDirector.level_key(door))

func test_haven_request_for_the_dark_path_matches_the_door() -> void:
	var d := _director([])
	var unl := DoorRules.unlocks(3, 1, ["kupala"], Tune.data)
	var pre := _haven_request(d, "2", RoutePaths.DARK, unl)
	var door := _door_request(d, "2", RoutePaths.DARK, unl)
	assert_int(RunDirector.level_key(pre)).is_equal(RunDirector.level_key(door))

func test_prebuilt_level_is_taken_for_its_door_and_others_dropped() -> void:
	var d := _director([])
	var unl := DoorRules.unlocks(3, 1, ["kupala"], Tune.data)
	var a := _haven_request(d, "2", "", unl)
	var b := _haven_request(d, "3", "", unl)
	assert_bool(d.prebuild_params(a)).is_true()
	assert_bool(d.prebuild_params(b)).is_true()
	assert_bool(d.prebuild_params(a)).is_false()  # one build per request
	var lv: Dictionary = d._take_prebuilt(b)
	assert_int((lv.get("rooms", []) as Array).size()).is_greater(0)
	assert_bool(d._pres.is_empty()).is_true()

func test_manifest_lists_every_graph_location_and_its_paths_exist() -> void:
	var m := LevelPreload.manifest()
	for k: String in Tune.table("locations"):
		if not k.is_valid_int() or not LevelMode.graph_for(String((Tune.table("locations")[k] as Dictionary).get("lib", ""))):
			continue
		var paths := LevelPreload.paths_for(k, m)
		assert_int(paths.size()).override_failure_message("no preload list for location " + k).is_greater(20)
		for p in paths:
			assert_bool(ResourceLoader.exists(p)).override_failure_message("missing " + p).is_true()

func test_preload_request_loads_in_the_background_and_holds_until_release() -> void:
	var pre := LevelPreload.new()
	var m := { "x": ["res://assets/data/../art/ui/does_not_exist.png", "not a path"] }
	assert_int(pre.request("x", m)).is_equal(0)  # missing and malformed paths are skipped
	assert_int(pre.request("x", m)).is_equal(0)  # one request per key
	assert_bool(pre.done()).is_true()
	pre.release()
	assert_bool(pre.keys.is_empty()).is_true()
