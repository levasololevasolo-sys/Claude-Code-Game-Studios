## Station.npc_scale (lobby fix 2026-11-30): base.json "npc_scale" sizes a drawn
## NPC, 1 when unset.
extends GdUnitTestSuite

func test_scale_from_the_table() -> void:
	assert_float(Station.npc_scale("dolya", { "npc_scale": { "dolya": 1.2 } })).is_equal(1.2)

func test_unset_is_one() -> void:
	assert_float(Station.npc_scale("bayun", { "npc_scale": { "dolya": 1.2 } })).is_equal(1.0)
	assert_float(Station.npc_scale("bayun", {})).is_equal(1.0)
