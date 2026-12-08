## The boss's own phase-change motif (src/enemies/phase_fx.gd,
## assets/data/phase_fx.json): every lair boss and mini-boss has its own style,
## rows merge over the defaults, an unknown style falls back to the bare ring.
extends GdUnitTestSuite

func _tbl() -> Dictionary:
	return Tune.table(PhaseFx.TABLE)

## Every boss with phases: bosses.json rows with phase_marks, mini-bosses of the pool.
func _ids() -> Array[String]:
	var out: Array[String] = []
	var b := Tune.table("bosses")
	for id: String in b:
		if b[id] is Dictionary and (b[id] as Dictionary).has("phase_marks"):
			out.append(id)
	for t in range(1, 6):
		out.append(MiniBossRules.id_for_tier(Tune.table(MiniBossRules.TABLE), t))
	return out

func test_every_boss_has_its_own_motif() -> void:
	var seen: Dictionary = {}
	for id in _ids():
		var row := PhaseFx.row_for(_tbl(), id)
		var style := String(row.style)
		assert_str(style).override_failure_message(id + " has no motif").is_not_equal("ring")
		assert_bool(seen.has(style)).override_failure_message("%s shares «%s» with %s" % [id, style, seen.get(style, "")]).is_false()
		seen[style] = id
		assert_str(String(row.colour)).override_failure_message(id + " has no colour").is_not_empty()

func test_row_merges_over_defaults() -> void:
	var tbl := { "defaults": { "style": "ring", "n": 8, "spin": 0.3 }, "a": { "style": "fire", "n": 3 } }
	var r := PhaseFx.row_for(tbl, "a")
	assert_str(String(r.style)).is_equal("fire")
	assert_int(int(r.n)).is_equal(3)
	assert_float(float(r.spin)).is_equal(0.3)
	assert_str(String(PhaseFx.row_for(tbl, "nobody").style)).is_equal("ring")

func test_unknown_style_falls_back_to_the_ring() -> void:
	var r := PhaseFx.row_for({ "x": { "style": "glitter" } }, "x")
	assert_str(String(r.style)).is_equal("ring")

func test_ring_colour_is_the_row_colour_else_the_fallback() -> void:
	assert_that(PhaseFx.ring_colour({ "colour": "#ff0000" }, Color.WHITE)).is_equal(Color("#ff0000"))
	assert_that(PhaseFx.ring_colour({ "colour": "" }, Color.BLUE)).is_equal(Color.BLUE)

func test_burst_runs_zero_to_one_over_burst_s() -> void:
	var r := { "burst_s": 0.5 }
	assert_float(PhaseFx.burst_q(r, 0.0)).is_equal(0.0)
	assert_float(PhaseFx.burst_q(r, 0.25)).is_equal_approx(0.5, 0.001)
	assert_float(PhaseFx.burst_q(r, 3.0)).is_equal(1.0)

func test_poly_area_of_a_collapsed_shard_is_zero() -> void:
	# the frost shard at the start of the shift: length 0, both sides on one line
	var b := Vector2(100.0, 50.0)
	var shard := PackedVector2Array([b + Vector2(0, 9), b, b - Vector2(0, 9)])
	assert_float(PhaseFx.poly_area(shard)).is_equal(0.0)

func test_poly_area_of_a_grown_shard() -> void:
	var shard := PackedVector2Array([Vector2(0, 9), Vector2(10, 0), Vector2(0, -9)])
	assert_float(PhaseFx.poly_area(shard)).is_equal_approx(90.0, 0.001)

func test_eye_uv_centre_is_half_and_edge_is_outside() -> void:
	# Arrange
	var centre := Vector2(100, 50)
	# Act / Assert
	assert_vector(PhaseFx.eye_uv(centre, centre, 20.0)).is_equal(Vector2(0.5, 0.5))
	assert_vector(PhaseFx.eye_uv(centre + Vector2(20, 0), centre, 20.0)).is_equal(Vector2(1.0, 0.5))
	assert_float(PhaseFx.eye_uv(centre + Vector2(0, -30), centre, 20.0).y).is_less(0.0)

func test_eye_open_opens_over_the_burst_and_blinks_shut() -> void:
	# Arrange: period 2.6 s, blink 0.18 s (the blink's middle at 0.09 s)
	# Act / Assert
	assert_float(PhaseFx.eye_open(0.0, 1.0)).is_equal(0.0)
	assert_float(PhaseFx.eye_open(1.0, 1.0)).is_greater(0.8)
	assert_float(PhaseFx.eye_open(1.0, 2.6 + 0.09)).is_less(0.01)
