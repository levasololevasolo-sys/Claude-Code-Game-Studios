extends GdUnitTestSuite

## TerrainArt.edge_set: painted floor edge strips from a level_backdrop.json block.

func test_edge_set_without_strips_is_empty() -> void:
	assert_dict(TerrainArt.edge_set({})).is_empty()
	assert_dict(TerrainArt.edge_set({"edge_tex": ["res://nope.webp"]})).is_empty()

func test_edge_set_loads_existing_strips_with_surface_and_scale() -> void:
	# Arrange
	var spec := {"edge_tex": ["res://assets/art/backgrounds/sun.webp", "res://nope.webp"], "edge_surface": 64, "edge_scale": 0.4}
	# Act
	var e := TerrainArt.edge_set(spec)
	# Assert
	assert_int((e.tex as Array).size()).is_equal(1)
	assert_float(float(e.surface)).is_equal(64.0)
	assert_float(float(e.scale)).is_equal(0.4)
