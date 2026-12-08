## GD-04 «Своя связка»: a weapons.json row's `moves` laid over its body by
## Weapon.body() (shallow), unknown keys caught, the six signature weapons
## each differ from their body, the own hold row and its Горн bonus.
extends GdUnitTestSuite

const SIX: Array[String] = ["perunsword", "thunderpike", "marascythe", "whirlsickles", "jumphammer", "oslop"]
const FIELDS: Array[String] = ["times", "box", "fin", "hold"]

## Fixture tables (the merge rule is tested, not the shipped numbers).
func _tables(moves: Variant) -> Dictionary:
	var row := { "name": "T", "body": "blade", "dmg": 1.0, "spd": 1.0, "reach": 1.0 }
	if moves != null:
		row["moves"] = moves
	return {
		"weapons": { "t": row },
		"weapon_bodies": { "blade": { "times": [0.24, 0.24, 0.32], "mult": [1.0, 1.0, 1.8], "win": [0.25, 0.7],
			"lunge": 120, "reach": 78, "box": "side", "crit": { "when": "windup", "mult": 1.6 } } },
		"affixes": {}, "tune": {},
	}

func test_body_without_moves_is_the_body_row() -> void:
	var w := Weapon.make("t", Weapon.ARM, 1, "", _tables(null))
	assert_array(w.body().times).is_equal([0.24, 0.24, 0.32])
	assert_bool(w.own_moves()).is_false()

func test_moves_merge_over_body_shallow() -> void:
	var w := Weapon.make("t", Weapon.ARM, 1, "", _tables({ "times": [0.3], "mult": [1.5], "box": "high" }))
	var b := w.body()
	assert_array(b.times).is_equal([0.3])
	assert_array(b.mult).is_equal([1.5])
	assert_str(String(b.box)).is_equal("high")
	# untouched keys stay the body's
	assert_float(float(b.lunge)).is_equal(120.0)
	assert_dict(b.crit).is_equal({ "when": "windup", "mult": 1.6 })
	assert_bool(w.own_moves()).is_true()
	# the times of the weapon follow the merged body
	assert_array(w.times()).is_equal([0.3])

func test_merge_moves_skips_unknown_keys() -> void:
	var out := Weapon.merge_moves({ "box": "side" }, { "box": "line", "dmg": 9.0 })
	assert_str(String(out.box)).is_equal("line")
	assert_bool(out.has("dmg")).is_false()

func test_bad_move_keys_catches_unknown_key() -> void:
	assert_array(Weapon.bad_move_keys({ "times": [0.2], "speedy": 1, "_note": "x" })).is_equal(["speedy"])
	assert_array(Weapon.bad_move_keys({ "times": [0.2], "fin": {}, "hold": {} })).is_empty()

func test_shipped_moves_have_no_unknown_keys() -> void:
	var t: Dictionary = Tune.table("weapons")
	for id: String in t:
		if id.begins_with("_") or not (t[id] is Dictionary):
			continue
		var mv: Variant = (t[id] as Dictionary).get("moves")
		if mv is Dictionary:
			assert_array(Weapon.bad_move_keys(mv)).override_failure_message(id).is_empty()

func test_six_weapons_differ_from_body_in_two_fields() -> void:
	var bodies: Dictionary = Tune.table("weapon_bodies")
	for id in SIX:
		var w := Weapon.make(id)
		assert_bool(w.own_moves()).override_failure_message(id).is_true()
		var base: Dictionary = bodies[w.body_id()]
		var merged := w.body()
		var n := 0
		for f in FIELDS:
			if merged.has(f) and (not base.has(f) or var_to_str(base[f]) != var_to_str(merged[f])):
				n += 1
		assert_int(n).override_failure_message("%s differs in %d" % [id, n]).is_greater_equal(2)

func test_plain_weapon_plays_its_body() -> void:
	var w := Weapon.make("blade")
	assert_bool(w.own_moves()).is_false()
	assert_dict(w.body()).is_equal(Tune.table("weapon_bodies").blade)

func test_fin_type_reads_the_fin_row() -> void:
	assert_str(Weapon.fin_type({ "fin": { "type": "reap" } })).is_equal("reap")
	assert_str(Weapon.fin_type({})).is_equal("")
	assert_str(Weapon.fin_type(Weapon.make("perunsword").body())).is_equal("dash_slash")
	assert_str(Weapon.fin_type(Weapon.make("marascythe").body())).is_equal("reap")

func test_hold_row_maps_own_hold() -> void:
	var h := Weapon.hold_row({ "hold": { "t": 0.45, "mult": 2.4, "reach_px": 200, "box": "line", "pierce": true } }, {}, 1.25)
	assert_float(float(h.hold)).is_equal_approx(0.45, 0.0001)
	assert_float(float(h.mult)).is_equal_approx(2.4, 0.0001)
	assert_str(String(h.box)).is_equal("line")
	assert_bool(bool(h.pierce)).is_true()

func test_hold_row_forge_charged_multiplies_mult() -> void:
	var h := Weapon.hold_row({ "hold": { "t": 0.45, "mult": 2.4 } }, { "hold": 0.5, "mult": 3.2 }, 1.25)
	assert_float(float(h.mult)).is_equal_approx(3.0, 0.0001)

func test_hold_row_spin_k_multiplied_by_forge() -> void:
	var h := Weapon.hold_row({ "hold": { "type": "spin", "t": 0.45, "dur": 1.2, "tick": 0.15, "k": 0.4 } }, { "mult": 1.2 }, 1.25)
	assert_float(float(h.k)).is_equal_approx(0.5, 0.0001)
	assert_float(float(h.time)).is_equal_approx(1.2, 0.0001)

func test_hold_row_none_without_hold() -> void:
	assert_dict(Weapon.hold_row({ "times": [0.3] }, { "mult": 2.0 }, 1.25)).is_empty()
