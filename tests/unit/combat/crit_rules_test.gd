## Crit by condition (overhaul plan Б-3): CritRules.
extends GdUnitTestSuite

func test_windup_crit_holds_only_while_winding() -> void:
	var c := { "when": "windup", "mult": 1.6 }
	assert_float(CritRules.mult(c, { "winding": true })).is_equal(1.6)
	assert_float(CritRules.mult(c, { "winding": false })).is_equal(1.0)

func test_after_dash_uses_its_window() -> void:
	var c := { "when": "after_dash", "mult": 1.6, "window": 0.45 }
	assert_bool(CritRules.holds(c, { "since_dash": 0.4 })).is_true()
	assert_bool(CritRules.holds(c, { "since_dash": 0.5 })).is_false()

func test_low_hp_threshold() -> void:
	var c := { "when": "low_hp", "below": 0.3 }
	assert_bool(CritRules.holds(c, { "hp_k": 0.29 })).is_true()
	assert_bool(CritRules.holds(c, { "hp_k": 0.31 })).is_false()

func test_no_crit_row_never_crits() -> void:
	assert_float(CritRules.mult({}, { "winding": true, "behind": true })).is_equal(1.0)

func test_behind_means_opposite_the_enemy_facing() -> void:
	# enemy at x 100 facing right (+1): the hero at x 50 is at its back
	assert_bool(CritRules.is_behind(50.0, 100.0, 1)).is_true()
	assert_bool(CritRules.is_behind(150.0, 100.0, 1)).is_false()

func test_every_body_has_a_known_crit() -> void:
	var bodies: Dictionary = Tune.table("weapon_bodies")
	for id: String in bodies:
		if id.begins_with("_"):
			continue
		var c: Dictionary = (bodies[id] as Dictionary).get("crit", {})
		assert_bool(CritRules.WHENS.has(String(c.get("when", "")))).override_failure_message("body %s crit %s" % [id, c]).is_true()
		assert_str(CritRules.describe(c)).is_not_empty()

func test_a_mech_that_covers_the_situation_turns_the_body_crit_off() -> void:
	var c := { "when": "after_dash", "mult": 1.6 }
	assert_dict(CritRules.effective(c, "after_dash")).is_empty()
	assert_dict(CritRules.effective({ "when": "airborne" }, "juggle")).is_empty()
	assert_dict(CritRules.effective(c, "rage")).is_equal(c)

func test_frozen_crit_reads_the_held_flag() -> void:
	var c := { "when": "frozen", "mult": 1.7 }
	assert_float(CritRules.mult(c, { "frozen": true })).is_equal(1.7)
	assert_float(CritRules.mult(c, { "frozen": false, "stunned": true })).is_equal(1.0)

func test_wall_crit_holds_inside_its_window_after_the_slam() -> void:
	var c := { "when": "wall", "mult": 1.8, "window": 0.8 }
	assert_bool(CritRules.holds(c, { "since_wall": 0.5 })).is_true()
	assert_bool(CritRules.holds(c, { "since_wall": 0.9 })).is_false()
	assert_bool(CritRules.holds(c, {})).is_false()

func test_ten_predicates_each_with_a_tooltip() -> void:
	assert_int(CritRules.WHENS.size()).is_equal(10)
	for w: String in CritRules.WHENS:
		assert_str(CritRules.describe({ "when": w })).override_failure_message(w).is_not_empty()

func test_every_weapon_row_crit_is_known() -> void:
	var rows: Dictionary = Tune.table("weapons")
	for id: String in rows:
		if id.begins_with("_"):
			continue
		var c := Weapon.make(id).crit()
		if c.is_empty():
			continue
		assert_bool(CritRules.WHENS.has(String(c.get("when", "")))).override_failure_message("weapon %s crit %s" % [id, c]).is_true()

func test_the_wall_boost_mech_turns_a_wall_crit_off() -> void:
	assert_dict(CritRules.effective({ "when": "wall" }, "wall_boost")).is_empty()
