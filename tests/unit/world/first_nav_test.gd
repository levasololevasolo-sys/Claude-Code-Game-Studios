## CD-4 «Первый забег показывает правило» (status/tz creative-director): the
## first run's 3rd fight room in the Топь holds one scripted Навий that holds
## at 1 hp until a Flare or a parry spark has lit it.
extends GdUnitTestSuite

func test_shipped_first_nav_row() -> void:
	var c: Dictionary = Tune.table("encounters").get("first_nav", {})
	assert_int(int(c.tier)).is_equal(1)
	assert_int(int(c.room_n)).is_equal(3)
	assert_float(float(c.hp_mult)).is_equal(0.5)
	assert_bool(Tune.table("enemies").has(String(c.kind))).is_true()
	assert_str(String(c.hint)).contains("Засвети")

func test_third_fight_room_in_level_order() -> void:
	assert_int(World.first_nav_room({ 7: 0, 2: 1, 4: 2, 9: 3 }, 3)).is_equal(7)
	assert_int(World.first_nav_room({ 2: 1, 4: 2 }, 3)).is_equal(-1)
	assert_int(World.first_nav_room({}, 1)).is_equal(-1)

func test_holds_at_one_hp_until_lit_once() -> void:
	assert_float(Enemy.first_nav_dmg(50.0, 17.0, false)).is_equal(16.0)
	assert_float(Enemy.first_nav_dmg(5.0, 17.0, false)).is_equal(5.0)
	assert_float(Enemy.first_nav_dmg(0.0, 1.0, false)).is_equal(0.0)
	assert_float(Enemy.first_nav_dmg(50.0, 17.0, true)).is_equal(50.0)

func test_lit_by_flare_or_spark_not_by_brazier_or_circle() -> void:
	var nl: NavLight = auto_free(NavLight.new())
	assert_bool(nl.lit_by_flare_or_spark(Vector2.ZERO)).is_false()
	nl.spark(Vector2(100, 0), 160.0)
	assert_bool(nl.lit_by_flare_or_spark(Vector2(150, 0))).is_true()
	assert_bool(nl.lit_by_flare_or_spark(Vector2(600, 0))).is_false()
	nl.reveal_t = 1.0
	assert_bool(nl.lit_by_flare_or_spark(Vector2(600, 0))).is_true()
