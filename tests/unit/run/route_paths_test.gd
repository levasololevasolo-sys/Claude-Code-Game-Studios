## «Тёмная тропа» (ТЗ GD-05; src/run/route_paths.gd, tuning.json route_paths):
## the door shows at the rest stops after Л2-Л4 only, the path's numbers match
## the ТЗ, its darkness never stacks with a room's `dark` mutator (the larger
## counts, also when the mutator is gone), it raises the elite chance and the
## first offer's rarity, wants a second Сурица, and the flag is saved.
extends GdUnitTestSuite

static func _json(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % n))

func _t() -> Dictionary:
	return _json("tuning")

func test_dark_path_numbers_match_the_spec() -> void:
	var c := RoutePaths.cfg(RoutePaths.DARK, _t())
	assert_float(float(c.dark_add)).is_equal(0.15)
	assert_float(float(c.elite_add)).is_equal(0.15)
	assert_int(int(c.rar_bump)).is_equal(1)
	assert_float(float(c.embers_mult)).is_equal(1.4)
	assert_int(int(c.surica_extra)).is_equal(1)
	assert_dict(RoutePaths.cfg("", _t())).is_empty()

func test_door_shows_after_locations_two_to_four_only() -> void:
	var t := _t()
	for tier in range(1, 6):
		assert_bool(RoutePaths.offered(RoutePaths.DARK, tier, t)).override_failure_message("tier %d" % tier).is_equal(tier >= 2 and tier <= 4)

func test_darkness_takes_the_max_with_the_dark_mutator_never_the_sum() -> void:
	var t := _t()
	var path_add := float(RoutePaths.cfg(RoutePaths.DARK, t).dark_add)
	# The room's own dark mutator (0 when another pass removed it from mutators.json).
	var mut_add := float(((_json("mutators").get("mutators", {}) as Dictionary).get("dark", {}) as Dictionary).get("dark_add", 0.0))
	assert_float(RoutePaths.room_dark_add(RoutePaths.DARK, mut_add, t)).is_equal(maxf(path_add, mut_add))
	if mut_add > 0.0:
		assert_float(RoutePaths.room_dark_add(RoutePaths.DARK, mut_add, t)).is_not_equal(path_add + mut_add)
	# Boundary values: a stronger mutator wins, a weaker one is ignored, none = the path alone.
	assert_float(RoutePaths.room_dark_add(RoutePaths.DARK, 0.3, t)).is_equal(0.3)
	assert_float(RoutePaths.room_dark_add(RoutePaths.DARK, 0.05, t)).is_equal(path_add)
	assert_float(RoutePaths.room_dark_add(RoutePaths.DARK, 0.0, t)).is_equal(path_add)
	# The ordinary path: only the mutator's add.
	assert_float(RoutePaths.room_dark_add("", 0.18, t)).is_equal(0.18)
	assert_float(RoutePaths.room_dark_add("", 0.0, t)).is_equal(0.0)

func test_elites_and_embers_rise_on_the_dark_path_only() -> void:
	var t := _t()
	assert_float(RoutePaths.elite_chance(0.18, RoutePaths.DARK, t)).is_equal_approx(0.33, 0.0001)
	assert_float(RoutePaths.elite_chance(0.18, "", t)).is_equal(0.18)
	assert_float(RoutePaths.elite_chance(0.95, RoutePaths.DARK, t)).is_equal(1.0)
	assert_float(RoutePaths.embers_mult("", t)).is_equal(1.0)
	assert_float(RoutePaths.embers_mult(RoutePaths.DARK, t)).is_equal(1.4)

func test_dark_path_guarantees_a_second_surica() -> void:
	var t := _t()
	var need := RoutePaths.surica_need(RoutePaths.DARK, t)
	assert_int(need).is_equal(2)
	assert_int(RoutePaths.surica_need("", t)).is_equal(1)
	assert_bool(DoorRules.surica_due(3, [], t, need)).is_true()
	assert_bool(DoorRules.surica_due(3, [3], t, need)).is_true()
	assert_bool(DoorRules.surica_due(3, [3.0, 3], t, need)).is_false()
	assert_bool(DoorRules.surica_due(3, [3], t)).is_false()

func test_first_offer_goes_one_rarity_step_up_held_at_the_top() -> void:
	var tbl := _json("rune_rarity")
	var b := RoutePaths.bump({ "a": "simple", "b": "gold", "c": "epic" }, RoutePaths.rar_bump(RoutePaths.DARK, _t()), tbl)
	assert_dict(b).is_equal({ "a": "light", "b": "epic", "c": "epic" })
	assert_dict(RoutePaths.bump({ "a": "simple" }, 0, tbl)).is_equal({ "a": "simple" })

func test_path_flag_survives_the_rest_stop_snapshot() -> void:
	var r := RunState.new()
	r.path = RoutePaths.DARK
	r.path_bump = 1
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	assert_str(back.path).is_equal(RoutePaths.DARK)
	assert_int(back.path_bump).is_equal(1)
	assert_str(RunState.from_dict({}).path).is_equal("")

func test_door_carries_two_sign_lines() -> void:
	var row: Dictionary = _json("doors").get("next_dark", {})
	assert_int((row.get("lines", []) as Array).size()).is_equal(2)
	assert_str(String(row.label)).is_not_empty()
