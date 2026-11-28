## Review P1-3: every telegraph timer of the data is scaled by the difficulty's
## windup multiplier — no key is missed.
extends GdUnitTestSuite

## Name parts that mark a telegraph (time the player gets to read a blow).
const TELL_PARTS: Array[String] = ["wind", "warn", "aim", "appear", "call", "crouch", "fuse"]
## Keys that contain a tell part but are not timers.
const NOT_TIMERS: Array[String] = ["min_windup", "windup_min", "wind_glow", "warn_colour", "warn_color", "wind_damp", "wind_rise", "aim_dy"]

func _tells(table: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: Variant in table:
		var row: Variant = table[id]
		if not row is Dictionary:
			continue
		for k: String in row:
			if not (row[k] is float or row[k] is int) or k in NOT_TIMERS:
				continue
			for part in TELL_PARTS:
				if k == part or k.begins_with(part + "_") or k.ends_with("_" + part):
					out.append("%s.%s" % [id, k])
					break
	return out

func test_every_telegraph_key_is_a_windup_key() -> void:
	var t := Tune.table("difficulty")
	var missed: Array[String] = []
	for name in ["enemies", "bosses"]:
		for k in _tells(Tune.table(name)):
			if not Difficulty.is_windup_key(k.get_slice(".", 1), t):
				missed.append(k)
	assert_array(missed).is_empty()

func test_warn_suffix_scaled() -> void:
	var t := { "windup_keys": ["wind"], "windup_suffixes": ["_wind", "_warn"] }
	assert_bool(Difficulty.is_windup_key("pend_warn", t)).is_true()
	assert_bool(Difficulty.is_windup_key("speed", t)).is_false()
