## Danger telegraphs (fix-plan P1-2 (2)-(3)): one threat colour from the
## settings, zone fill 0.15 -> 0.5, white in the last blink, thick rim on the
## drawn enemy while it winds up.
extends GdUnitTestSuite

func after_test() -> void:
	GameSettings.threat_index = 0

func test_zone_fill_grows_from_015_to_05() -> void:
	assert_float(LairBoss.zone_fill(0.0)).is_equal_approx(0.15, 0.0001)
	assert_float(LairBoss.zone_fill(1.0)).is_equal_approx(0.5, 0.0001)
	assert_float(LairBoss.zone_fill(2.0)).is_equal_approx(0.5, 0.0001)

func test_threat_col_is_the_settings_colour_then_white_at_the_end() -> void:
	# Arrange
	GameSettings.threat_index = 2
	# Act / Assert
	assert_object(LairBoss.threat_col(1.0)).is_equal(GameSettings.THREATS[2])
	assert_float(LairBoss.threat_col(0.0).g).is_greater(0.9)

func test_drawn_rim_turns_threat_and_thick_while_winding() -> void:
	# Arrange
	var rest := Color("#120d12")
	# Act
	var idle := DrawnEnemyVisual.threat_rim(false, false, Color.RED, rest, 0.8, 2.4)
	var wind := DrawnEnemyVisual.threat_rim(true, false, Color.RED, rest, 0.8, 2.4)
	var last := DrawnEnemyVisual.threat_rim(true, true, Color.RED, rest, 0.8, 2.4)
	# Assert
	assert_object(idle.col).is_equal(rest)
	assert_object(wind.col).is_equal(Color.RED)
	assert_float(float(wind.alpha)).is_equal(1.0)
	assert_float(float(wind.width)).is_greater(2.4)
	assert_float((last.col as Color).b).is_greater(0.9)
