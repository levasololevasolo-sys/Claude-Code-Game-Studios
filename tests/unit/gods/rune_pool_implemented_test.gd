## Review P0-4: runes marked "implemented": false never reach an offer. Since
## SD-04 the shipped table has none, so the rule is held on a fixture table.
extends GdUnitTestSuite

const TABLE := {
	"live_p": { "god": "rod", "slot": "passive", "name": "a" },
	"dead_p": { "god": "rod", "slot": "passive", "name": "b", "implemented": false },
	"veles_live": { "god": "veles", "slot": "strike", "name": "c" },
	"veles_dead": { "god": "veles", "slot": "passive", "name": "d", "implemented": false },
}

func test_unimplemented_runes_stay_out_of_every_god_pool() -> void:
	# Arrange
	var b := RunBuild.make(TABLE)
	# Act
	var rod := RuneOffer._pool(b, "rod")
	var veles := RuneOffer._pool(b, "veles")
	# Assert
	assert_array(rod).is_equal(["live_p"])
	assert_array(veles).is_equal(["veles_live"])
