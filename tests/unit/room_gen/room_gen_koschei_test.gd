## Koschei chunk library (GD-06; LD-2 legend Y, Q, T, M): every swamp library
## rule re-run on assets/data/chunks_koschei.json, plus the koschei's own: the
## legacy `rooms` mode on tier 5 builds from it, every light grate guards a
## side pocket next to a svetets that opens it, Истуканы stand in arenas in a
## svetets' light, and bone towers stand as solids.
extends "res://tests/unit/room_gen/room_gen_chunks_test.gd"

const BridgeSuite := preload("res://tests/unit/room_gen/room_gen_bridge_test.gd")

func _lib() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/chunks_koschei.json"))

func _svetets_r() -> float:
	return float(_t().level.svetets_r)

## Light circles of the Y letters of hazards `hz` (Svetets.light_circle).
func _lights(hz: Array) -> Array:
	var out: Array = []
	for h: Dictionary in hz:
		if h.ch == "Y":
			out.append(Vector3(h.x, h.y - 30.0, _svetets_r()))
	return out

func test_every_id_has_its_prefix_and_fallback_exists() -> void:
	var ids := {}
	for c: Dictionary in _lib().chunks:
		assert_str(String(c.id)).starts_with("koschei_")
		ids[c.id] = true
	for id: String in _lib().fallback:
		assert_bool(ids.has(id)).is_true()

func test_rooms_mode_on_tier_5_builds_from_the_koschei_chunks() -> void:
	var lib_id := String(BridgeSuite._locs()["5"].lib)
	assert_str(String(RoomGen.library(lib_id).get("loc", ""))).is_equal("koschei")
	for s in 30:
		for k in range(1, 5):
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			var r := RoomGen.generate(rng, k, 5, _t(), true, { "loc": lib_id })
			assert_bool((r.chunks as Array).all(func(c: Dictionary) -> bool: return String(c.id).begins_with("koschei_"))).is_true()

func test_half_of_the_fight_chunks_carry_koschei_letters_and_safe_chunks_none() -> void:
	var fight := 0
	var marked := 0
	for c: Dictionary in _lib().chunks:
		match String(c.kind):
			"exit", "secret":
				assert_bool(BridgeSuite._has_letter(c, ["Y", "Q", "T", "M"])).override_failure_message(String(c.id)).is_false()
			"entry":
				# light only: nothing that hurts or blocks at the door
				assert_bool(BridgeSuite._has_letter(c, ["Q", "T", "M"])).override_failure_message(String(c.id)).is_false()
			_:
				fight += 1
				if BridgeSuite._has_letter(c, ["Y", "Q", "T", "M"]):
					marked += 1
		# no bridge letters in the koschei
		assert_bool(BridgeSuite._has_letter(c, ["R", "f", "j"])).is_false()
	assert_int(marked * 2).is_greater_equal(fight)

func test_koschei_rooms_carry_every_letter_inside_the_room() -> void:
	var seen := {}
	for s in 60:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var r := RoomGen.generate(rng, 3, 5, _t(), true, { "lib": _lib() })
		for hz: Dictionary in r.hazards:
			seen[hz.ch] = true
			assert_float(float(hz.x)).is_between(0.0, float(r.w))
	for l: String in ["Y", "Q", "T", "M"]:
		assert_bool(seen.has(l)).override_failure_message("no %s in 60 rooms" % l).is_true()

func test_hazards_of_lays_koschei_letters_in_world_px() -> void:
	var c := { "Y": [[2, 3]], "Q": [[6, 6, 3]], "T": [[12, 0]], "M": [[8, 9]] }
	var hz := RoomGen.hazards_of(c, 0.0, 640.0, 40.0)
	assert_array(hz).has_size(4)
	assert_dict(hz[0]).is_equal({ "ch": "Y", "x": 100.0, "y": 520.0 })
	assert_dict(hz[1]).is_equal({ "ch": "T", "x": 500.0, "y": 640.0 })
	assert_dict(hz[2]).is_equal({ "ch": "M", "x": 340.0, "y": 280.0 })
	assert_dict(hz[3]).is_equal({ "ch": "Q", "x": 240.0, "y": 280.0, "w": 40.0, "h": 120.0 })

func test_every_grate_opens_from_a_svetets_of_its_chunk_and_guards_a_chest() -> void:
	var n := 0
	for c: Dictionary in _lib().chunks:
		if not c.has("Q"):
			continue
		assert_bool(c.has("C")).override_failure_message(String(c.id)).is_true()
		var hz := RoomGen.hazards_of(c, 0.0, 640.0, 40.0)
		for h: Dictionary in hz:
			if h.ch != "Q":
				continue
			n += 1
			var grate := Rect2(h.x, h.y, h.w, h.h)
			# lit, the svetets opens it; dark, it stays shut
			assert_bool(LightGrate.open_in(grate, _lights(hz))).is_true()
			assert_bool(LightGrate.open_in(grate, [])).is_false()
	assert_int(n).is_greater_equal(1)

func test_istukan_spots_only_in_arenas_in_a_svetets_light() -> void:
	var n := 0
	for c: Dictionary in _lib().chunks:
		if not c.has("T"):
			continue
		assert_str(String(c.kind)).is_equal("arena")
		var hz := RoomGen.hazards_of(c, 0.0, 640.0, 40.0)
		for h: Dictionary in hz:
			if h.ch == "T":
				n += 1
				assert_bool(KoscheiLights.frozen(Vector2(h.x, h.y - 30.0), _lights(hz))).override_failure_message(String(c.id)).is_true()
				assert_bool(KoscheiLights.frozen(Vector2(h.x, h.y - 30.0), [])).is_false()
	assert_int(n).is_greater_equal(2)

func test_koschei_has_bone_towers_as_solids() -> void:
	var towers := (_lib().chunks as Array).filter(func(c: Dictionary) -> bool:
		return (c.get("solids", []) as Array).any(func(s: Array) -> bool: return int(s[3]) >= 7 and int(s[2]) <= 6))
	assert_int(towers.size()).is_greater_equal(5)
