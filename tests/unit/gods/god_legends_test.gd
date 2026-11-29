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

func test_eight_gods_have_one_legend_each() -> void:
	var t := Tune.table("runes")
	var n := 0
	for g: String in ["perun", "veles", "stribog", "zhiva", "kupala", "mokosh", "dazhbog", "yarilo"]:
		assert_int(GodLegends.of_god(t, g).size()).is_equal(1)
		n += 1
	assert_int(n).is_equal(8)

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
