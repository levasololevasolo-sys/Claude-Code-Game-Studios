## CD-01 (r4 plan, package 13): the parry spark lights before the parry is
## decided. Geometry half here (pure NavLight rules); the order with a real hero
## and a real Навья in the dark is the `--limb-check` case «parry in the dark».
extends GdUnitTestSuite

const HERO := Vector2(600, 400)

## The spark circles of `nl` (NavLight.circles() also walks the tree's braziers).
func _sparks(nl: NavLight) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s in nl.sparks:
		out.append(Vector3((s.p as Vector2).x, (s.p as Vector2).y, float(s.r)))
	return out

func _spark_point(face: int) -> Vector2:
	return HERO + Vector2(face * 30.0, -Player.H * 0.62)

func test_parry_reveals_is_on_in_shipped_tuning() -> void:
	assert_bool(bool((Tune.data.get("nav_light", {}) as Dictionary).get("parry_reveals", false))).is_true()

func test_spark_covers_an_enemy_at_any_melee_reach() -> void:
	var nl: NavLight = auto_free(NavLight.new())
	nl.cfg = (Tune.data.get("nav_light", NavLight.DEFAULTS) as Dictionary).duplicate()
	nl.spark(_spark_point(1))
	# the longest melee reach in the game is 128 px (r4 prototyper, PT-01)
	for dx: float in [40.0, 70.0, 128.0]:
		var enemy_c := HERO + Vector2(dx, -Player.H / 2.0)
		assert_bool(NavLight.in_light(enemy_c, HERO, 0.0, _sparks(nl))).is_true()

func test_without_spark_the_same_enemy_stays_dark() -> void:
	var nl: NavLight = auto_free(NavLight.new())
	assert_bool(NavLight.in_light(HERO + Vector2(70, -40), HERO, 0.0, _sparks(nl))).is_false()
