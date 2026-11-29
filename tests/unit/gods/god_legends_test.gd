## «Легенды богов» (redesign-plan С-13): one legend per god, shown at its door
## after 2 runes of that god, and the rule each one changes (GodLegends, RunBuild).
extends GdUnitTestSuite

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func _b(ids: Array) -> RunBuild:
	var b := RunBuild.make()
	for id: String in ids:
		b.take(id)
	return b

func test_every_slot_god_has_one_legend() -> void:
	# ТЗ SD-05: 12 of 12 slot gods (Rod and Svarog hold no slot runes of a god).
	var t := Tune.table("runes")
	var gods := {}
	for id: String in t:
		var r: Variant = t[id]
		if r is Dictionary and String((r as Dictionary).get("slot", "")) == "strike" and String((r as Dictionary).get("god", "rod")) != "rod":
			gods[String(r.god)] = true
	assert_int(gods.size()).is_equal(12)
	for g: String in gods:
		assert_int(GodLegends.of_god(t, g).size()).is_equal(1)

func test_fern_stays_out_of_the_doors() -> void:
	assert_bool("kupala_fern" in GodLegends.of_god(Tune.table("runes"), "kupala")).is_false()

func test_offerable_needs_two_runes_of_the_god() -> void:
	assert_str(GodLegends.offerable(_b(["perun_s"]), "perun")).is_equal("")
	assert_str(GodLegends.offerable(_b(["perun_s", "perun_p"]), "perun")).is_equal("perun_leg")
	assert_str(GodLegends.offerable(_b(["perun_s", "veles_p"]), "perun")).is_equal("")

func test_offerable_never_twice_and_never_rod() -> void:
	assert_str(GodLegends.offerable(_b(["perun_s", "perun_d", "perun_leg"]), "perun")).is_equal("")
	assert_str(GodLegends.offerable(_b(["edge", "arc"]), "rod")).is_equal("")

func test_door_shows_legend_when_the_roll_passes() -> void:
	var b := _b(["veles_s", "veles_d"])
	var tune := { "legend_god_chance": 1.0, "duo_chance": 0.0 }
	var ids := RuneOffer.build_offer("veles", b, _rng(3), tune, 3)
	assert_array(ids).contains(["veles_leg"])
	tune.legend_god_chance = 0.0
	assert_array(RuneOffer.build_offer("veles", b, _rng(3), tune, 3)).not_contains(["veles_leg"])

func test_perun_legend_charges_every_strike_and_jumps_further() -> void:
	var b := _b(["kupala_s", "perun_d", "perun_p"])
	var before := int(b.ctx(Tune.data).jumps_bonus)
	assert_int(int(b.payload("strike", 1.0, Tune.data).get("shock", 0))).is_equal(0)
	b.take("perun_leg")
	assert_int(int(b.payload("strike", 1.0, Tune.data).get("shock", 0))).is_equal(1)
	assert_int(int(b.ctx(Tune.data).jumps_bonus)).is_equal(before + 2)

func test_veles_legend_curses_on_an_empty_dash_slot() -> void:
	var b := _b(["veles_s", "veles_p", "veles_leg"])
	assert_float(float(b.payload("dash", 1.0, Tune.data).get("curse", 0.0))).is_greater(0.0)
	assert_bool(GodLegends.adds(b, "dash").is_empty()).is_false()

func test_stribog_legend_shortens_the_dash() -> void:
	var b := _b(["stribog_s", "stribog_p"])
	var cd := b.dash_cd(Tune.data, 0.1)
	b.take("stribog_leg")
	assert_float(b.dash_cd(Tune.data, 0.1)).is_less(cd)

func test_zhiva_and_mokosh_change_the_context() -> void:
	var b := _b(["zhiva_s", "zhiva_d", "mokosh_s", "mokosh_d"])
	var c0 := b.ctx(Tune.data).duplicate()
	b.take("zhiva_leg")
	b.take("mokosh_leg")
	var c1 := b.ctx(Tune.data)
	assert_float(float(c1.root_mult)).is_equal_approx(float(c0.root_mult) * 2.0, 0.001)
	assert_int(int(c1.thread_max)).is_equal(int(c0.thread_max) + 2)
	assert_float(float(c1.thread_share)).is_equal_approx(float(c0.thread_share) * 2.0, 0.001)

func test_yarilo_legend_spreads_rage_to_every_slot() -> void:
	var b := _b(["yarilo_s", "yarilo_p", "perun_d"])
	assert_float(b.yar_mult("dash", 10.0, 100.0)).is_equal(1.0)
	b.take("yarilo_leg")
	assert_float(b.yar_mult("dash", 10.0, 100.0)).is_greater(1.5)
	assert_float(b.yar_mult("dash", 100.0, 100.0)).is_equal(1.0)

func test_legends_survive_the_save() -> void:
	var b := _b(["dazhbog_s", "dazhbog_p", "dazhbog_leg"])
	var c := RunBuild.from_dict(b.to_dict())
	assert_bool(c.has("dazhbog_leg")).is_true()
	assert_float(float(c.payload("strike", 1.0, Tune.data).get("blind", 0.0))).is_greater(0.0)

func test_khors_leg_ring_on_any_flare() -> void:
	var b := _b(["khors_s", "khors_p", "perun_f"])
	assert_int(int(GodLegends.flare_ring(b).n)).is_equal(0)
	assert_int(GodLegends.orbit_plus(b)).is_equal(0)
	b.take("khors_leg")
	var row := b.row("khors_leg")
	var ring := GodLegends.flare_ring(b)
	assert_int(int(ring.n)).is_equal(int(row.ring_plus))
	assert_float(float(ring.k)).is_equal_approx(float(row.ring_k), 0.0001)
	assert_int(GodLegends.orbit_plus(b)).is_equal(1)
	# The Flare carries the halo whatever rune (here Perun's) sits in the slot.
	assert_float(float(b.payload("flare", 1.0, Tune.data).get("halo", 0.0))).is_greater(0.0)

func test_chernobog_leg_heal_capped() -> void:
	var b := _b(["chernobog_s", "chernobog_p"])
	assert_float(GodLegends.gloom_heal(b, 5, 0.0)).is_equal(0.0)
	assert_float(b.hurt_mult()).is_equal_approx(1.15, 0.0001)
	b.take("chernobog_leg")
	assert_float(GodLegends.gloom_heal(b, 5, 0.0)).is_equal_approx(5.0, 0.0001)
	assert_float(GodLegends.gloom_heal(b, 20, 0.0)).is_equal_approx(12.0, 0.0001)
	assert_float(GodLegends.gloom_heal(b, 5, 10.0)).is_equal_approx(2.0, 0.0001)
	assert_float(GodLegends.gloom_heal(b, 5, 12.0)).is_equal(0.0)
	# The price is set, not stacked: 1.25 instead of 1.15.
	assert_float(b.hurt_mult()).is_equal_approx(1.25, 0.0001)
	# Every dash casts gloom, even with an empty dash slot.
	assert_float(float(b.payload("dash", 1.0, Tune.data).get("gloom", 0.0))).is_greater(0.0)

func test_semargl_leg_two_dogs() -> void:
	var b := _b(["semargl_s", "semargl_p"])
	var burning := StatusSet.new()
	burning.add_burn(2.0)
	assert_int(GodLegends.dog_count(b)).is_equal(1)
	assert_bool(GodLegends.dog_prey(b, burning)).is_false()
	b.take("semargl_leg")
	assert_int(GodLegends.dog_count(b)).is_equal(2)
	assert_bool(GodLegends.dog_prey(b, burning)).is_true()
	assert_bool(GodLegends.dog_prey(b, StatusSet.new())).is_false()

func test_svyatovit_leg_finisher_cross() -> void:
	var b := _b(["svyatovit_s", "svyatovit_p"])
	assert_bool(GodLegends.finisher_cross(b).is_empty()).is_true()
	b.take("svyatovit_leg")
	var fc := GodLegends.finisher_cross(b)
	assert_float(float(fc.k)).is_equal_approx(1.0, 0.0001)
	assert_float(float(fc.reach)).is_equal_approx(110.0, 0.0001)
	# Every Strike exposes the enemy.
	var c := _b(["kupala_s", "svyatovit_p", "svyatovit_leg"])
	assert_float(float(c.payload("strike", 1.0, Tune.data).get("expose", 0.0))).is_greater(0.0)
