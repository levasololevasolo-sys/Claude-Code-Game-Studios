## ForegroundBand builds each chunk of silhouettes once and reuses it while the
## camera moves (180 FPS work: the per-frame rebuild was ~4-6 ms of script).
extends GdUnitTestSuite

func _band() -> ForegroundBand:
	var b: ForegroundBand = auto_free(ForegroundBand.new())
	b.spec = { "reeds": 22.0, "reed_h": [40, 120], "kinds": { "swamp": ["reed", "cattail", "tuft", "stump", "snag"] } }
	b.dress = "swamp"
	b.seed_i = 3
	return b

func test_chunk_mesh_is_built_once_and_reused() -> void:
	# Arrange
	var b := _band()
	b._check_cache()
	# Act
	var m1: ArrayMesh = b._chunk(2)
	var m2: ArrayMesh = b._chunk(2)
	# Assert
	assert_bool(is_same(m1, m2)).is_true()
	assert_int(m1.get_surface_count()).is_equal(1)
	assert_int(b.cached_chunks()).is_equal(1)

func test_new_seed_drops_the_cache() -> void:
	# Arrange
	var b := _band()
	b._check_cache()
	var m1: ArrayMesh = b._chunk(0)
	# Act
	b.seed_i = 4
	b._check_cache()
	# Assert
	assert_int(b.cached_chunks()).is_equal(0)
	assert_bool(is_same(m1, b._chunk(0))).is_false()

func test_cache_keeps_at_most_cache_max_chunks_nearest_first() -> void:
	# Arrange
	var b := _band()
	b._check_cache()
	for ch in ForegroundBand.CACHE_MAX + 4:
		b._chunk(ch)
	# Act
	b._trim_cache(ForegroundBand.CACHE_MAX + 3)
	# Assert
	assert_int(b.cached_chunks()).is_equal(ForegroundBand.CACHE_MAX)
	assert_bool(b._meshes.has(0)).is_false()
	assert_bool(b._meshes.has(ForegroundBand.CACHE_MAX + 3)).is_true()
