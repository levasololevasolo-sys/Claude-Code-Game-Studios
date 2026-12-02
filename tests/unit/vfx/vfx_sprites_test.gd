## Painted hit / death effects (VfxSprites): a kill leaves its floor mark on
## the floor layer at the floor line, effects expire after their time, and the
## live list never passes the cap.
extends GdUnitTestSuite

const SPEC: Dictionary = { "hit_px": 40, "hit_time": 0.3, "pool_time": 5.0, "puff_time": 0.5, "cap": 3, "pool_min": 48, "pool_k": 1.5 }

func _pair() -> Array:
	var top := VfxSprites.new()
	var low := VfxSprites.new()
	top.spec = SPEC
	low.spec = SPEC
	top.floor_layer = low
	return [auto_free(top), auto_free(low)]

func test_paths_has_flesh_hits_and_pools() -> void:
	assert_bool(VfxSprites.paths("hit", "flesh").is_empty()).is_false()
	assert_bool(VfxSprites.paths("pool", "flesh").is_empty()).is_false()
	assert_bool(VfxSprites.paths("parry").is_empty()).is_false()
	assert_bool(VfxSprites.paths("pool", "no_such").is_empty()).is_true()

func test_death_puts_pool_on_floor_layer() -> void:
	# Arrange
	var p := _pair()
	var top: VfxSprites = p[0]
	var low: VfxSprites = p[1]
	# Act
	top.death("flesh", Vector2(100, 50), 120.0, 40.0)
	# Assert: one floor mark at the floor line, 1.5 x body width wide
	assert_int(low.items.size()).is_equal(1)
	assert_vector(low.items[0][1]).is_equal(Vector2(100, 120))
	assert_float(float(low.items[0][3])).is_equal(60.0)
	assert_int(top.items.size()).is_equal(1)

func test_effects_expire_and_cap() -> void:
	# Arrange
	var p := _pair()
	var top: VfxSprites = p[0]
	for i in 5:
		top.hit("flesh", Vector2.ZERO, Vector2.RIGHT, false)
	# Assert: capped
	assert_int(top.items.size()).is_equal(3)
	# Act: past hit_time
	top.step(0.31)
	assert_int(top.items.size()).is_equal(0)
