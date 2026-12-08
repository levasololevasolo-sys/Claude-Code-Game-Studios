## «Явь и Навь» (overhaul plan Б-4, Б-10, У-15): NavLight.in_light and the
## Навья flags in the data.
extends GdUnitTestSuite

func test_inside_the_hero_circle_is_lit() -> void:
	var extra: Array[Vector3] = []
	assert_bool(NavLight.in_light(Vector2(100, 0), Vector2.ZERO, 150.0, extra)).is_true()

func test_outside_every_light_is_dark() -> void:
	var extra: Array[Vector3] = [Vector3(1000, 0, 100)]
	assert_bool(NavLight.in_light(Vector2(400, 0), Vector2.ZERO, 150.0, extra)).is_false()

func test_a_spark_or_fire_lights_its_circle() -> void:
	var extra: Array[Vector3] = [Vector3(400, 0, 160)]
	assert_bool(NavLight.in_light(Vector2(500, 0), Vector2.ZERO, 150.0, extra)).is_true()

func test_no_navya_creature_in_the_bog() -> void:
	var enemies: Dictionary = Tune.table("enemies")
	var intro: Dictionary = (Tune.table("locations").get("1", {}) as Dictionary).get("intro", {})
	for k: String in intro:
		assert_bool(bool((enemies.get(k, {}) as Dictionary).get("nav", false))).override_failure_message("%s is nav in the bog" % k).is_false()

func test_every_later_location_has_navya_creatures() -> void:
	var enemies: Dictionary = Tune.table("enemies")
	for loc in ["2", "3", "4", "5"]:
		var intro: Dictionary = (Tune.table("locations").get(loc, {}) as Dictionary).get("intro", {})
		var n := 0
		for k: String in intro:
			if bool((enemies.get(k, {}) as Dictionary).get("nav", false)):
				n += 1
		assert_int(n).override_failure_message("location %s" % loc).is_greater(0)
