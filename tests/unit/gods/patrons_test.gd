## Run patrons and duo pity (redesign-plan С-2), the guaranteed Горн Сварога and
## its paid third reforge (С-4), and Рогатина Громовника's last two gods (С-16).
extends GdUnitTestSuite

const PAIRS := [["a", "b"], ["c", "d"], ["e", "f"]]

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func test_duo_pairs_from_the_shipped_runes() -> void:
	var pairs := Patrons.duo_pairs(Tune.table("runes"))
	assert_bool(["kupala", "perun"] in pairs).is_true()
	for p: Array in pairs:
		assert_int(p.size()).is_equal(2)
		assert_bool(String(p[0]) <= String(p[1])).is_true()

func test_pick_holds_at_least_min_pairs_for_many_seeds() -> void:
	var open := ["a", "b", "c", "d", "e", "f", "g", "h"]
	for s in 40:
		var got := Patrons.pick(_rng(s), open, PAIRS, 4, 2)
		assert_int(got.size()).is_equal(4)
		assert_int(Patrons.pairs_in(got, PAIRS)).is_greater_equal(2)

func test_pick_is_deterministic_for_a_seed() -> void:
	var open := ["a", "b", "c", "d", "e", "f", "g", "h"]
	assert_array(Patrons.pick(_rng(11), open, PAIRS, 4, 2)).is_equal(Patrons.pick(_rng(11), open, PAIRS, 4, 2))

func test_pick_takes_all_when_few_gods_open() -> void:
	assert_array(Patrons.pick(_rng(1), ["kupala"], PAIRS, 4, 2)).is_equal(["kupala"])
	assert_array(Patrons.pick(_rng(1), ["d", "a", "c"], PAIRS, 4, 2)).is_equal(["a", "c", "d"])

func test_pick_falls_back_to_the_most_pairs() -> void:
	var got := Patrons.pick(_rng(5), ["a", "b", "x", "y", "z"], PAIRS, 4, 2)
	assert_array(got).contains(["a", "b"])

func test_shipped_gods_reach_two_duo_pairs() -> void:
	var open := DoorRules.gods_open(Tune.table("gods"), { "runs": 9, "bosses": 9, "boss_kinds": 9, "wins": 9 })
	var pairs := Patrons.duo_pairs(Tune.table("runes"))
	for s in 20:
		var got := Patrons.pick(_rng(s), open, pairs, int(Tune.f("patrons_n")), int(Tune.f("patrons_min_duos")))
		assert_int(Patrons.pairs_in(got, pairs)).is_greater_equal(int(Tune.f("patrons_min_duos")))

func test_restore_keeps_open_saved_patrons() -> void:
	assert_array(Patrons.restore(["a", "b", "q"], ["a", "b", "c"])).is_equal(["a", "b"])
	assert_array(Patrons.restore([], ["a"])).is_empty()

func test_duo_pity_forces_the_third_window() -> void:
	var dry := 0
	assert_bool(Patrons.duo_forced(dry, 3)).is_false()
	dry = Patrons.next_dry(dry, true, false)
	assert_bool(Patrons.duo_forced(dry, 3)).is_false()
	dry = Patrons.next_dry(dry, false, false)  # no duo possible: not a window
	dry = Patrons.next_dry(dry, true, false)
	assert_bool(Patrons.duo_forced(dry, 3)).is_true()
	assert_int(Patrons.next_dry(dry, true, true)).is_equal(0)
	assert_bool(Patrons.duo_forced(9, 0)).is_false()

func test_forced_offer_shows_an_available_duo() -> void:
	var b := RunBuild.from_arg("kupala_s,perun_d")
	var t := { "duo_chance": 0.0 }
	var plain := RuneOffer.build_offer("perun", b, _rng(2), t, 3, {})
	assert_bool(RuneOffer.has_duo(plain, b)).is_false()
	var forced := RuneOffer.build_offer("perun", b, _rng(2), t, 3, { "duo_force": true })
	assert_bool(RuneOffer.has_duo(forced, b)).is_true()

# ---------------- С-4 Горн Сварога ----------------

func test_svarog_due_in_listed_locations_once() -> void:
	var t := { "svarog_locs": [2, 4] }
	assert_bool(DoorRules.svarog_due(1, [], t)).is_false()
	assert_bool(DoorRules.svarog_due(2, [], t)).is_true()
	assert_bool(DoorRules.svarog_due(2, [2], t)).is_false()
	assert_bool(DoorRules.svarog_due(4, [2], t)).is_true()
	assert_bool(DoorRules.svarog_due(3, [], t)).is_false()

func test_due_forge_shows_without_a_roll() -> void:
	var t := { "svarog_chance": 0.0, "fork_three": 0.0 }
	for s in 10:
		var doors := DoorRules.make_fork(_rng(s), { "types": ["loot", "heal"], "svarog_ok": true, "svarog_due": true }, t)
		assert_bool(doors.any(func(d: Dictionary) -> bool: return d.type == "svarog")).is_true()
		var none := DoorRules.make_fork(_rng(s), { "types": ["loot", "heal"], "svarog_ok": true, "svarog_due": false }, t)
		assert_bool(none.any(func(d: Dictionary) -> bool: return d.type == "svarog")).is_false()

func test_third_reforge_after_the_free_ones_costs_a_quarter_hp() -> void:
	var t := { "svarog_per_run": 2, "svarog_third_hp": 0.25 }
	assert_bool(DoorRules.svarog_third_ok(1, false, t)).is_false()
	assert_bool(DoorRules.svarog_third_ok(2, false, t)).is_true()
	assert_bool(DoorRules.svarog_third_ok(2, true, t)).is_false()
	assert_bool(DoorRules.svarog_third_ok(2, false, { "svarog_per_run": 2, "svarog_third_hp": 0.0 })).is_false()
	assert_int(DoorRules.svarog_third_cost(100.0, t)).is_equal(25)
	assert_int(DoorRules.svarog_third_cost(130.0, t)).is_equal(33)

func test_shipped_svarog_keys() -> void:
	assert_array((Tune.data.get("svarog_locs", []) as Array).map(func(x: Variant) -> int: return int(x))).is_equal([2, 4])
	assert_float(Tune.f("svarog_third_hp")).is_equal_approx(0.25, 0.0001)

func test_run_state_keeps_patrons_and_forge_fields() -> void:
	var r := RunState.new()
	r.patrons = ["perun", "kupala"]
	r.duo_dry = 2
	r.forge_shown = [2]
	r.forge_paid = true
	var back := RunState.from_dict(r.to_dict())
	assert_array(back.patrons).is_equal(["perun", "kupala"])
	assert_int(back.duo_dry).is_equal(2)
	assert_array(back.forge_shown).is_equal([2])
	assert_bool(back.forge_paid).is_true()

# ---------------- С-16 Рогатина Громовника ----------------

func test_recent_gods_are_the_last_two_held_rune_gods() -> void:
	var b := RunBuild.from_arg("kupala_s,perun_d,veles_p,edge")
	assert_array(b.recent_gods(2)).is_equal(["veles", "perun"])
	b.take("zhiva_d")  # replaces perun_d
	assert_array(b.recent_gods(2)).is_equal(["zhiva", "veles"])
	assert_array(RunBuild.from_dict(b.to_dict()).recent_gods(2)).is_equal(["zhiva", "veles"])

func test_thunderpike_data_has_no_all_gods() -> void:
	var w: Dictionary = Tune.table("weapons").get("thunderpike", {})
	assert_str(String(w.get("mech", ""))).is_equal("last_gods")
	assert_int(int(w.get("gods_n", 0))).is_equal(2)
