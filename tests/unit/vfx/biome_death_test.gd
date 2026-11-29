## А-3 lite: VfxRules.biome_death picks the location's death matter.
extends GdUnitTestSuite

func _vfx() -> Dictionary:
	return { "style_alias": { "bridge": "ruins" },
		"biome_death": { "ruins": [{ "shape": "drop" }], "frost": [{ "shape": "shard" }, { "shape": "mist" }] } }

func test_own_block() -> void:
	assert_int(VfxRules.biome_death("frost", _vfx()).size()).is_equal(2)

func test_alias_borrows_its_block() -> void:
	assert_str(String((VfxRules.biome_death("bridge", _vfx())[0] as Dictionary).shape)).is_equal("drop")

func test_unknown_style_has_none() -> void:
	assert_int(VfxRules.biome_death("base", _vfx()).size()).is_equal(0)
	assert_int(VfxRules.biome_death("ruins", {}).size()).is_equal(0)
