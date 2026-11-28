## Review P0-4: runes marked "implemented": false never reach an offer.
extends GdUnitTestSuite

func test_unimplemented_runes_stay_out_of_every_god_pool() -> void:
	# Arrange
	var dead: Array[String] = []
	var t: Dictionary = Tune.table("runes")
	for id: String in t:
		if not id.begins_with("_") and t[id] is Dictionary and not bool((t[id] as Dictionary).get("implemented", true)):
			dead.append(id)
	var gods: Array[String] = []
	for id: String in t:
		if not id.begins_with("_") and t[id] is Dictionary:
			var g := String((t[id] as Dictionary).get("god", ""))
			if g != "" and not g in gods:
				gods.append(g)
	var b := RunBuild.make()
	# Act / Assert
	for g in gods:
		var pool := RuneOffer._pool(b, g)
		for id in dead:
			assert_bool(pool.has(id)).override_failure_message("%s offered by %s" % [id, g]).is_false()
