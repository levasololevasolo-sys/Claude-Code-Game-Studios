## QA-03: a cut part spawned by an enemy outside a world (unit tests) is freed
## with the enemy, so a random death cut leaves no orphan node (lore_rule_test
## gave gdUnit rc=101 on 3 of 5 runs).
extends GdUnitTestSuite

func test_freeing_the_enemy_frees_its_orphan_cut_part() -> void:
	# Arrange: an enemy with limb zones, not in a world
	var e: Enemy = EnemyRoster.make("thrower")
	e.setup()
	var part := e._spawn_part(LimbRules.ARM, e.limb_row(), 1)
	assert_bool(part.is_inside_tree()).is_false()
	# Act
	e.free()
	# Assert
	assert_bool(is_instance_valid(part)).is_false()

func test_a_part_the_test_freed_itself_is_not_freed_twice() -> void:
	var e: Enemy = EnemyRoster.make("thrower")
	e.setup()
	var part := e._spawn_part(LimbRules.ARM, e.limb_row(), 1)
	part.free()
	e.free()  # must not touch the freed part
	assert_bool(is_instance_valid(e)).is_false()
