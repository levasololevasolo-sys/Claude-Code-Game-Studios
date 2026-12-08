## The comparison card of a sub weapon with the «Двойное» affix (s_twice, "twice":
## 0.14 s) — bot review 2026-11-28: String(0.14) raised a script error, the card
## drew nothing past the title and the hits doubled for no affix row at all.
extends GdUnitTestSuite

func test_card_stats_sling_twice_counts_two_hits() -> void:
	# Arrange
	var one := Weapon.make("sling", Weapon.SUB, 3, "")
	var two := Weapon.make("sling", Weapon.SUB, 3, "s_twice")
	# Act
	var a := one.card_stats()
	var b := two.card_stats()
	# Assert
	assert_bool(b.has("dmg")).is_true()
	assert_float(float(b.dmg)).is_equal_approx(float(a.dmg) * 2.0, 0.001)
