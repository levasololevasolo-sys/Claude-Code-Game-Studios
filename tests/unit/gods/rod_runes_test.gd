## ТЗ SD-04: the five runes that were data only (Навья дань, Тлеющий остаток,
## Эхо Вспышки, Прыжок Финиста, Тяга добычи) through RodRunes, on the shipped
## runes.json rows.
extends GdUnitTestSuite

const TUNE := { "charge_per_hit": 10.0, "over_gain": 0.5, "over_spill": 30.0, "charge_ready": 100.0,
	"c_cap": 150.0, "c_cap_l2": 200.0, "c_cap_first_run": 100.0, "flare_fizzle_time": 0.4 }
const RING := { "name": "Коло", "keeps_ready": true }

func _build(id: String, lvl: int = 1) -> RunBuild:
	var b := RunBuild.make()
	b.take(id)
	for i in lvl - 1:
		b.level_up(id)
	return b

func test_veles_p_wisps_no_chain() -> void:
	# Arrange
	var b := _build("veles_p")
	# Act
	var plain := RodRunes.wisp_count(b, true, false, {}, 0)
	var by_wisp := RodRunes.wisp_count(b, true, false, { "wisp_depth": 1 }, 0)
	# Assert
	assert_int(plain).is_equal(2)
	assert_int(by_wisp).is_equal(0)
	assert_int(RodRunes.wisp_count(b, false, false, {}, 0)).is_equal(0)  # not cursed
	assert_int(RodRunes.wisp_count(b, true, true, {}, 0)).is_equal(0)  # boss

func test_veles_p_alive_cap_8() -> void:
	# Arrange
	var b := _build("veles_p", 3)
	var cap := int(b.row("veles_p").get("wisp_max", 0))
	# Act / Assert
	assert_int(cap).is_equal(8)
	assert_int(RodRunes.wisp_count(b, true, false, {}, 0)).is_equal(4)
	assert_int(RodRunes.wisp_count(b, true, false, {}, cap - 1)).is_equal(1)
	assert_int(RodRunes.wisp_count(b, true, false, {}, cap)).is_equal(0)
	assert_int(RodRunes.wisp_count(b, true, false, {}, cap + 3)).is_equal(0)

func test_linger_keeps_charge_after_flare() -> void:
	# Arrange
	var b := _build("linger")
	var a := Amulet.make("test", TUNE, RING)
	a.charge = 120.0
	# Act
	var p := a.try_fire(RodRunes.linger_keep(b, a.ready_at()))
	# Assert
	assert_float(p).is_greater(0.0)
	assert_float(a.charge).is_equal(25.0)
	assert_bool(a.is_ready()).is_false()
	assert_float(RodRunes.linger_keep(RunBuild.make(), a.ready_at())).is_equal(0.0)

func test_echo_fires_once_after_gap_and_does_not_charge() -> void:
	# Arrange
	var b := _build("echo")
	var q: Array[Dictionary] = []
	var at := Vector2(300, 400)
	# Act
	var queued := RodRunes.echo_schedule(q, b, at, 2.0, "burn", false)
	var early := RodRunes.echo_due(q, 0.5)
	var due := RodRunes.echo_due(q, 0.6)
	var later := RodRunes.echo_due(q, 5.0)
	# Assert
	assert_bool(queued).is_true()
	assert_int(early.size()).is_equal(0)
	assert_int(due.size()).is_equal(1)
	assert_float(float(due[0].p)).is_equal_approx(1.0, 0.0001)
	assert_float(float(due[0].size)).is_equal_approx(0.8, 0.0001)
	assert_str(String(due[0].element)).is_equal("burn")
	assert_that(due[0].at).is_equal(at)
	assert_int(later.size()).is_equal(0)
	assert_bool(RodRunes.echo_schedule(q, b, at, 2.0, "burn", true)).is_false()  # an echo never echoes
	assert_bool(RodRunes.kill_charges({ "echo": true })).is_false()
	assert_bool(RodRunes.kill_charges({})).is_true()

func test_moth_level3_two_air_jumps() -> void:
	# Act / Assert
	assert_int(RodRunes.air_jumps(RunBuild.make())).is_equal(0)
	assert_int(RodRunes.air_jumps(_build("moth", 1))).is_equal(1)
	assert_int(RodRunes.air_jumps(_build("moth", 2))).is_equal(1)
	assert_int(RodRunes.air_jumps(_build("moth", 3))).is_equal(2)

func test_moth_level2_feather_burst() -> void:
	# Arrange
	var b := _build("moth", 2)
	# Act
	var fe := RodRunes.feathers(b)
	# Assert
	assert_bool(RodRunes.feathers_on(_build("moth", 1))).is_false()
	assert_bool(RodRunes.feathers_on(b)).is_true()
	assert_float(float(fe.k)).is_equal_approx(0.25, 0.0001)
	assert_float(float(fe.r)).is_equal(90.0)
	assert_float(float(fe.down)).is_greater(0.0)

func test_magnet_respects_cap_embers() -> void:
	# Arrange
	var b := _build("magnet", 3)
	var t := { "embers_cap": 3.0 }
	# Act
	var capped := Difficulty.cap_embers(2.5 * RodRunes.loot_mult(b), t)
	var low := Difficulty.cap_embers(1.0 * RodRunes.loot_mult(b), t)
	# Assert
	assert_float(capped).is_equal(3.0)
	assert_float(low).is_equal_approx(1.8, 0.0001)
	assert_float(RodRunes.loot_mult(RunBuild.make())).is_equal(1.0)
	assert_float(RodRunes.reach_mult(b)).is_equal(2.0)
	# Rod door only: never a filler card at a god's door.
	var fresh := RunBuild.make()
	assert_bool(RuneOffer._pool(fresh, "rod").has("magnet")).is_true()
	assert_bool(RuneOffer._pool(fresh, "rod", 1 << 30, true).has("magnet")).is_false()

func test_pool_has_no_unimplemented() -> void:
	# Arrange
	var t: Dictionary = Tune.table("runes")
	var dead: Array[String] = []
	# Act
	for id: String in t:
		if not id.begins_with("_") and t[id] is Dictionary and not bool((t[id] as Dictionary).get("implemented", true)):
			dead.append(id)
	# Assert
	assert_array(dead).is_empty()
