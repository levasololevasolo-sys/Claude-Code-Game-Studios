## Bridge chunk library (GD-06; LD-1 legend R, f, j): every swamp library rule
## re-run on assets/data/chunks_bridge.json, plus the bridge's own: the legacy
## `rooms` mode on tier 4 builds from it (not the Forest's chunks), hazards land
## where the chunk says, safe chunks stay safe, fire strips are jumpable.
extends "res://tests/unit/room_gen/room_gen_chunks_test.gd"

func _lib() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/chunks_bridge.json"))

static func _locs() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/locations.json"))

static func _has_letter(c: Dictionary, letters: Array) -> bool:
	return letters.any(func(l: String) -> bool: return not (c.get(l, []) as Array).is_empty())

## Builds 30 seeds x rooms 1-4 of `tier` in rooms mode the way the run asks
## (RunDirector.room_opts passes locations.json lib as "loc") and checks every
## room is a real chain of `prefix` chunks.
func _check_rooms_mode(tier: int, prefix: String) -> void:
	var lib_id := String(_locs()[str(tier)].lib)
	assert_str(String(RoomGen.library(lib_id).get("loc", ""))).is_equal(prefix.trim_suffix("_"))
	for s in 30:
		for k in range(1, 5):
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			var r := RoomGen.generate(rng, k, tier, _t(), true, { "loc": lib_id })
			assert_bool((r.chunks as Array).all(func(c: Dictionary) -> bool: return String(c.id).begins_with(prefix))) \
				.override_failure_message("seed %d room %d: %s" % [s, k, str(r.chunks)]).is_true()

func test_every_id_has_its_prefix_and_fallback_exists() -> void:
	var ids := {}
	for c: Dictionary in _lib().chunks:
		assert_str(String(c.id)).starts_with("bridge_")
		ids[c.id] = true
	for id: String in _lib().fallback:
		assert_bool(ids.has(id)).is_true()

func test_rooms_mode_on_tier_4_builds_from_the_bridge_chunks() -> void:
	_check_rooms_mode(4, "bridge_")

func test_half_of_the_fight_chunks_carry_bridge_letters_and_safe_chunks_none() -> void:
	var letters := ["R", "f", "j"]
	var fight := 0
	var marked := 0
	for c: Dictionary in _lib().chunks:
		if String(c.kind) in ["entry", "exit", "secret"]:
			assert_bool(_has_letter(c, letters)).override_failure_message(String(c.id)).is_false()
		else:
			fight += 1
			if _has_letter(c, letters):
				marked += 1
	assert_int(marked * 2).is_greater_equal(fight)

func test_bridge_rooms_carry_every_letter_inside_the_room() -> void:
	var seen := {}
	for s in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var r := RoomGen.generate(rng, 3, 4, _t(), true, { "lib": _lib() })
		for hz: Dictionary in r.hazards:
			seen[hz.ch] = true
			assert_float(float(hz.x)).is_between(0.0, float(r.w))
			assert_float(float(hz.y)).is_less_equal(float(_t().ground_y))
	for l: String in ["R", "f", "j"]:
		assert_bool(seen.has(l)).override_failure_message("no %s in 40 rooms" % l).is_true()

func test_hazards_of_lays_bridge_letters_in_world_px() -> void:
	# Arrange: one chunk at x0 = 640 with one of each bridge letter.
	var c := { "R": [[6, 3, 4]], "f": [[6, 4]], "j": [[5, 0]] }
	# Act
	var hz := RoomGen.hazards_of(c, 640.0, 640.0, 40.0)
	# Assert
	assert_array(hz).has_size(3)
	assert_dict(hz[0]).is_equal({ "ch": "R", "x": 880.0, "y": 520.0, "w": 160.0 })
	assert_dict(hz[1]).is_equal({ "ch": "f", "x": 880.0, "y": 600.0, "w": 160.0, "h": 44.0 })
	assert_dict(hz[2]).is_equal({ "ch": "j", "x": 860.0, "y": 640.0 })

func test_bridge_fire_strips_are_jumpable_and_spanned() -> void:
	var gap := int(_t().level.gap_cells)
	var n := 0
	for c: Dictionary in _lib().chunks:
		for f: Array in c.get("f", []):
			n += 1
			assert_int(int(f[1])).is_less(gap)
			var over := ((c.get("plats", []) as Array) + (c.get("R", []) as Array)).any(func(p: Array) -> bool:
				return int(p[0]) < int(f[0]) + int(f[1]) and int(p[0]) + int(p[2]) > int(f[0]))
			assert_bool(over).override_failure_message(String(c.id)).is_true()
	assert_int(n).is_greater_equal(4)

func test_rooms_mode_fire_safe_spot_is_away_from_the_fire() -> void:
	var fire := [Rect2(400, 600, 160, 44)]
	assert_bool(SmorodinaFire.safe_spot(Vector2(200, 640), fire, 40.0)).is_true()
	assert_bool(SmorodinaFire.safe_spot(Vector2(480, 640), fire, 40.0)).is_false()
	assert_bool(SmorodinaFire.safe_spot(Vector2(380, 640), fire, 40.0)).is_false()
