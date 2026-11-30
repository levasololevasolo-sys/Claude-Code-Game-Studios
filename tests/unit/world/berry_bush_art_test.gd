## The berry bush of an overgrown room is painted (berry_bush.py), not drawn
## from circles: full until hit, then the picked bush, both shipped.
extends GdUnitTestSuite

func test_bush_shows_berries_then_the_picked_bush() -> void:
	var b: BerryBush = auto_free(BerryBush.new())
	b._load_stats()
	assert_object(b.art()).is_not_null()
	assert_str(b.art().resource_path).is_equal(BerryBush.ART_FULL)
	b.picked = true
	assert_str(b.art().resource_path).is_equal(BerryBush.ART_PICKED)
