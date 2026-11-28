## The drawn hero's near-fist overlay (developer report 2026-11-28: the sword
## sat in front of the hand): every look and every animation has a fist sheet
## the same size as its body sheet, so HeroSprite can draw it over the weapon.
extends GdUnitTestSuite

const DIR: String = "res://assets/art/sprites/hero_drawn/"

func test_every_look_has_fist_sheets_matching_its_body_sheets() -> void:
	# Arrange
	var meta := HeroSprite.load_meta(DIR + "hero_drawn_sheets.json")
	var missing: Array[String] = []
	# Act
	for t in range(1, 9):
		for a: String in meta.anims:
			var body := DIR + "t%d/hero_%s.png" % [t, a]
			var fist := DIR + "t%d/hero_%s_fist.png" % [t, a]
			if not ResourceLoader.exists(fist):
				missing.append(fist)
			elif (load(fist) as Texture2D).get_size() != (load(body) as Texture2D).get_size():
				missing.append(fist + " (size)")
	# Assert
	assert_array(missing).is_empty()
