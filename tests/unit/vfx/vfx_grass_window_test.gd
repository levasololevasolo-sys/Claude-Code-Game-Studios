## VfxGrass camera window (perf ТЗ 29.11, 180 FPS): only the blades around
## the view are sent to the GPU.
extends GdUnitTestSuite

func test_window_snaps_to_steps_with_one_step_margin() -> void:
	var w := VfxGrass.window_for(Rect2(1000, 0, 1920, 1080), 512.0)
	assert_int(w.x).is_equal(0)
	assert_int(w.y).is_equal(3584)

func test_unbounded_view_takes_every_blade() -> void:
	var w := VfxGrass.window_for(Rect2(-1e6, -1e6, 2e6, 2e6))
	var bx := PackedFloat32Array([-50000.0, 0.0, 90000.0])
	assert_object(VfxGrass.blade_range(bx, w)).is_equal(Vector2i(0, 3))

func test_range_keeps_only_blades_inside_the_window() -> void:
	var bx := PackedFloat32Array([10.0, 600.0, 1200.0, 5000.0])
	assert_object(VfxGrass.blade_range(bx, Vector2i(512, 2048))).is_equal(Vector2i(1, 3))

func test_built_grass_draws_fewer_blades_after_a_narrow_view() -> void:
	var g: VfxGrass = auto_free(VfxGrass.new())
	g.spec = { "every": [20, 20], "blades": [3, 3], "front_chance": 0.0 }
	g.build({ "w": 20000.0 }, 600.0)
	var all := g.blade_count()
	assert_int(g.drawn_blades()).is_equal(all)
	g.view = Rect2(4000, 0, 1920, 1080)
	g.update_window()
	assert_int(g.drawn_blades()).is_greater(0)
	assert_int(g.drawn_blades()).is_less(all / 4)
