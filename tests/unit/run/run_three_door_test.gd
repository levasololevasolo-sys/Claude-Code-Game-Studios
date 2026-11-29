## GD-03: a fork of three gates at god time holds exactly one god door, at
## least one power door (surica / svarog / arms / rod) and at most one heal
## (DoorRules.three_door, applied by RunDirector._set_fork).
extends GdUnitTestSuite

const GODS: Array[String] = ["kupala", "perun", "stribog", "veles", "zhiva"]
const ALL_TYPES: Array[String] = ["god", "loot", "heal", "rod", "arms", "surica"]

func _t() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func _ctx(god_time: bool, types: Array = ALL_TYPES, can_surica: bool = true) -> Dictionary:
	return { "god_time": god_time, "gods": GODS, "types": types, "can_surica": can_surica }

func _count(doors: Array, kinds: Array) -> int:
	return doors.filter(func(d: Dictionary) -> bool: return String(d.type) in kinds).size()

func _d(type: String, god: String = "") -> Dictionary:
	return { "type": type, "god": god }

func test_three_door_two_gods_two_heals_become_one_god_one_power_one_heal() -> void:
	# Arrange
	var doors: Array[Dictionary] = [_d("god", "perun"), _d("god", "veles"), _d("heal")]
	# Act
	DoorRules.three_door(doors, _ctx(true), _rng(1), _t())
	# Assert
	assert_int(_count(doors, ["god"])).is_equal(1)
	assert_int(_count(doors, DoorRules.POWER_TYPES)).is_greater_equal(1)
	assert_int(_count(doors, ["heal"])).is_less_equal(1)
	assert_str(String(doors[0].god)).is_equal("perun")

func test_three_door_no_god_gets_a_god_on_a_plain_door() -> void:
	var doors: Array[Dictionary] = [_d("heal"), _d("heal"), _d("loot")]
	DoorRules.three_door(doors, _ctx(true), _rng(2), _t())
	assert_int(_count(doors, ["god"])).is_equal(1)
	assert_int(_count(doors, ["heal"])).is_equal(1)
	assert_int(_count(doors, DoorRules.POWER_TYPES)).is_equal(1)

func test_three_door_keeps_miniboss_and_meet_doors() -> void:
	var doors: Array[Dictionary] = [_d("miniboss"), _d("loot"), _d("meet")]
	DoorRules.three_door(doors, _ctx(true), _rng(3), _t())
	assert_str(String(doors[0].type)).is_equal("miniboss")
	assert_str(String(doors[2].type)).is_equal("meet")
	assert_str(String(doors[1].type)).is_equal("god")

func test_three_door_without_surica_power_is_rod() -> void:
	var doors: Array[Dictionary] = [_d("god", "zhiva"), _d("loot"), _d("heal")]
	DoorRules.three_door(doors, _ctx(true, ALL_TYPES, false), _rng(4), _t())
	assert_int(_count(doors, ["rod"])).is_equal(1)
	assert_int(_count(doors, ["heal"])).is_equal(1)

func test_three_door_not_god_time_or_two_doors_unchanged() -> void:
	var a: Array[Dictionary] = [_d("heal"), _d("heal"), _d("loot")]
	DoorRules.three_door(a, _ctx(false), _rng(5), _t())
	assert_array(a).is_equal([_d("heal"), _d("heal"), _d("loot")])
	var b: Array[Dictionary] = [_d("god", "perun"), _d("god", "veles")]
	DoorRules.three_door(b, _ctx(true), _rng(5), _t())
	assert_int(_count(b, ["god"])).is_equal(2)

func test_three_door_every_god_time_fork_of_three_meets_the_rule() -> void:
	# Arrange: forks as RunDirector._set_fork builds them (make_fork, padded to 3).
	var t := _t()
	var r := _rng(7)
	var ctx := _ctx(true)
	for i in 400:
		var doors := DoorRules.make_fork(r, ctx, t)
		while doors.size() < 3:
			doors.append(DoorRules.ordinary(r, doors, ALL_TYPES, t))
		doors.resize(3)
		DoorRules.ensure_surica(doors, ctx, ALL_TYPES)
		# Act
		DoorRules.three_door(doors, ctx, r, t)
		# Assert
		assert_int(_count(doors, ["god"])).is_equal(1)
		assert_int(_count(doors, DoorRules.POWER_TYPES)).is_greater_equal(1)
		assert_int(_count(doors, ["heal"])).is_less_equal(1)
