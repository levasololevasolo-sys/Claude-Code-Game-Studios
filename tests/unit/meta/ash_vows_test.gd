## Пепел vows (fix-plan P1-9, economy-and-meta §3.9): points, cap, multipliers.
extends GdUnitTestSuite

const T := {
	"cap_per_win": 3, "cap_max": 14, "embers_per_point": 0.1,
	"order": ["hp", "haven", "dark"],
	"vows": {
		"hp": { "max": 3, "weight": 1, "effects": { "enemy_hp": 0.2 } },
		"haven": { "max": 1, "weight": 2, "effects": { "haven_heal": -1.0 } },
		"dark": { "max": 2, "weight": 1, "effects": { "dark": 1 } },
	},
}

func after() -> void:
	Ash.vows = {}

func test_points_sum_weight_times_rank() -> void:
	assert_int(Ash.points_of({ "hp": 2, "haven": 1 }, T)).is_equal(4)

func test_cap_grows_with_wins_up_to_max() -> void:
	assert_int(Ash.cap(0, T)).is_equal(0)
	assert_int(Ash.cap(2, T)).is_equal(6)
	assert_int(Ash.cap(10, T)).is_equal(14)

func test_mult_and_dark_and_embers() -> void:
	var v := { "hp": 3, "haven": 1, "dark": 2 }
	assert_float(Ash.mult_of("enemy_hp", v, T)).is_equal_approx(1.6, 0.0001)
	assert_float(Ash.mult_of("haven_heal", v, T)).is_equal(0.0)
	assert_float(Ash.mult_of("enemy_dmg", v, T)).is_equal(1.0)
	assert_int(Ash.dark_of(v, T)).is_equal(2)
	assert_float(Ash.embers_of(v, T)).is_equal_approx(1.7, 0.0001)

func test_next_rank_cycles_and_respects_the_cap() -> void:
	# one win = 3 points
	assert_int(Ash.next_rank({}, "hp", 1, T)).is_equal(1)
	assert_int(Ash.next_rank({ "hp": 3 }, "hp", 5, T)).is_equal(0)
	assert_int(Ash.next_rank({ "hp": 2 }, "haven", 1, T)).is_equal(0)
	assert_int(Ash.next_rank({}, "hp", 0, T)).is_equal(0)

func test_pick_stores_vows_and_points_in_the_story() -> void:
	var m := MetaState.new()
	m.wins = 1
	assert_int(Ash.pick(m, "haven", T)).is_equal(1)
	assert_int(Ash.pick(m, "hp", T)).is_equal(1)
	assert_dict(m.story.vows).is_equal({ "haven": 1, "hp": 1 })
	assert_int(int(m.story.ash)).is_equal(3)
	assert_int(Ash.pick(m, "haven", T)).is_equal(0)
	assert_int(int(m.story.ash)).is_equal(1)

func test_difficulty_helpers_include_the_vows_in_force() -> void:
	# Arrange: real ash.json, «Живучая нечисть» 2 and «Скупая вода» 1
	Ash.vows = { "hp": 2, "heal": 1 }
	# Act / Assert
	assert_float(Difficulty.f("enemy_hp")).is_equal_approx(Difficulty.value(Difficulty.current, "enemy_hp", Difficulty.table()) * 1.4, 0.0001)
	assert_float(Difficulty.heal(10.0)).is_equal_approx(Difficulty.heal_for(10.0, Difficulty.current, Difficulty.table()) * 0.75, 0.0001)
	assert_float(Ash.embers()).is_equal_approx(1.3, 0.0001)

func test_no_vows_is_identity() -> void:
	Ash.vows = {}
	assert_float(Ash.mult("enemy_dmg")).is_equal(1.0)
	assert_int(Ash.dark()).is_equal(0)
	assert_float(Ash.embers()).is_equal(1.0)

func test_old_save_story_gets_empty_vows() -> void:
	var m := MetaState.from_dict({ "story": { "visits": 3 } })
	assert_dict(m.story.get("vows", null)).is_equal({})
	assert_int(int(m.story.get("ash", -1))).is_equal(0)
