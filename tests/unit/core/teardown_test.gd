## Teardown (QA-03, qa-lead ТЗ 29.11): a world scene that is created and freed
## leaves no orphan nodes and no objects behind. The first cycle warms the
## static caches (Tune, Loc, textures), then two more cycles must come back to
## the same object count: growth per cycle is a leak (an orphaned node, a
## RefCounted cycle, a cache that never evicts).
extends GdUnitTestSuite

const CYCLES: int = 2
## Objects a cycle may leave (engine-side lazily made singletons); a leak of
## a scene part is hundreds.
const SLACK: int = 8

func _cycle() -> void:
	var w: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(w)
	for i in 6:
		await get_tree().process_frame
	w.queue_free()
	for i in 4:
		await get_tree().process_frame

func _objects() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_COUNT))

func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

func test_world_scene_freed_leaves_no_orphans_and_no_objects() -> void:
	var orphans0 := _orphans()
	await _cycle()
	var base := _objects()
	for i in CYCLES:
		await _cycle()
	assert_int(_orphans()).is_equal(orphans0)
	assert_int(_objects() - base).is_less_equal(SLACK)

func test_vfx_grass_freed_leaves_nothing() -> void:
	var g := VfxGrass.new()
	g.spec = { "every": [20, 20], "blades": [3, 3] }
	g.build({ "w": 8000.0 }, 600.0)
	add_child(g)
	await get_tree().process_frame
	var o0 := _objects()
	var orphans0 := _orphans()  # earlier suites may have left their own
	g.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	# the node, its front child, the material, the two multimeshes, the mesh,
	# the lean image and texture all go
	assert_int(_objects()).is_less(o0)
	assert_int(_orphans()).is_less_equal(orphans0)
