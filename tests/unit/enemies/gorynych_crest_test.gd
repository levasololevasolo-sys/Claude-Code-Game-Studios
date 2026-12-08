## The PC's painted spines ride every Горыныч neck (boss_redraw.py neck_tiles):
## each head form names its crest tile, and the tile ships.
extends GdUnitTestSuite

func test_every_head_form_has_its_painted_crest() -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GorynychBoss.ART_ROOT + "sheets.json"))
	for h in [1, 2, 3]:
		var fm: Dictionary = (meta.forms as Dictionary)["head%d" % h]
		var cp := String(fm.get("crest_tex", ""))
		assert_str(cp).is_equal("crest%d.png" % h)
		assert_bool(ResourceLoader.exists(GorynychBoss.ART_ROOT + cp)).is_true()
	assert_float(float((meta.neck as Dictionary).get("crest", 0.0))).is_greater(0.0)
