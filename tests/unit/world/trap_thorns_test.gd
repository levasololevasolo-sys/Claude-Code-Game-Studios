## Thorns `^` put the hero back out of the bush the way he came, and a jump
## over the bush clears it (balance thread 2026-11-30: honest bots died
## standing in L2 thorns, three hits in 3 s).
extends GdUnitTestSuite

func test_out_x_left_side_is_left_of_the_strip() -> void:
	# Arrange: strip x 100..180, body half width 14
	# Act
	var x := Trap.out_x(-1.0, 100.0, 80.0, 14.0)
	# Assert
	assert_float(x).is_less(100.0 - 14.0)

func test_out_x_right_side_is_right_of_the_strip() -> void:
	assert_float(Trap.out_x(1.0, 100.0, 80.0, 14.0)).is_greater(180.0 + 14.0)

func test_thorn_reach_lets_a_jump_clear_the_bush() -> void:
	# a hero 100 px over the floor (a plain jump peaks far higher) is out of reach
	var reach := Trap.reach_of("thorns")
	assert_float(reach).is_less(100.0)
	assert_bool(Trap.in_strip(140.0, 400.0, 14.0, 100.0, 80.0, 500.0, reach)).is_false()
	assert_bool(Trap.in_strip(140.0, 500.0, 14.0, 100.0, 80.0, 500.0, reach)).is_true()

func test_thorn_hit_puts_the_hero_out_on_the_side_he_came_from() -> void:
	# Arrange: a bush x 100..180 on floor y 500, the hero came in from the left
	# and stands in its middle
	var tr: Trap = auto_free(Trap.new())
	tr.kind = "thorns"
	tr.width = 80.0
	tr.position = Vector2(100, 500)
	var p: Player = auto_free(Player.new())
	add_child(p)
	p.position = Vector2(140, 500)
	tr._hero_side = -1.0
	# Act
	tr._push_out(p)
	# Assert: out of the strip, on the left
	assert_float(p.position.x).is_less(100.0 - Player.W / 2.0)

func test_thorn_hit_from_the_right_puts_the_hero_out_on_the_right() -> void:
	var tr: Trap = auto_free(Trap.new())
	tr.kind = "thorns"
	tr.width = 80.0
	tr.position = Vector2(100, 500)
	var p: Player = auto_free(Player.new())
	add_child(p)
	p.position = Vector2(150, 500)
	tr._hero_side = 1.0
	tr._push_out(p)
	assert_float(p.position.x).is_greater(180.0 + Player.W / 2.0)
