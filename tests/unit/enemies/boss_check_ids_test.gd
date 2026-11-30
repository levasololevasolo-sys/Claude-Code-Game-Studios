## QL-03: the boss check knows exactly the bosses of bosses.json and never
## falls back to another boss's script for an unknown id.
extends GdUnitTestSuite

const DRIVER := "res://tests/integration/enemies/boss_check_driver.gd"

func _data_ids() -> Array:
	var ids: Array = []
	for k: String in Tune.table("bosses").keys():
		if not k.begins_with("_"):
			ids.append(k)
	ids.sort()
	return ids

func test_scenarios_match_bosses_json() -> void:
	var sc: Array = Array((load(DRIVER) as GDScript).get_script_constant_map()["SCENARIOS"]).duplicate()
	sc.sort()
	assert_array(sc).is_equal(_data_ids())

func test_known_id_is_strict() -> void:
	var d: GDScript = load(DRIVER)
	assert_bool(d.call("is_known_id", "yaga")).is_true()
	assert_bool(d.call("is_known_id", "Yaga")).is_false()
	assert_bool(d.call("is_known_id", "")).is_false()
	assert_bool(d.call("is_known_id", "nobody")).is_false()
