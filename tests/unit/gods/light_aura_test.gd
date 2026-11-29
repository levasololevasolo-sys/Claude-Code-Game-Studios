## «Сияние» (redesign-plan С-5): the aura slot of RunBuild and the pure rules
## of LightAura. Reads the shipped runes.json.
extends GdUnitTestSuite

func test_aura_slot_holds_one_rune_and_replaces() -> void:
	var b := RunBuild.from_arg("perun_a")
	assert_str(String(b.slots.aura)).is_equal("perun_a")
	assert_str(b.take("zhiva_a")).is_equal("perun_a")
	assert_bool(b.has("perun_a")).is_false()
	assert_bool(b.held().has("zhiva_a")).is_true()
	assert_int(b.slot_gods()).is_equal(0)

func test_aura_survives_the_save_trip() -> void:
	var b := RunBuild.from_arg("kupala_a:2")
	var c := RunBuild.from_dict(b.to_dict())
	assert_str(String(c.slots.aura)).is_equal("kupala_a")
	assert_int(c.level("kupala_a")).is_equal(2)
	var old := RunBuild.from_dict({ "slots": { "strike": "perun_s" } })
	assert_str(String(old.slots.aura)).is_equal("")

func test_five_gods_have_an_aura_rune_and_doors_offer_them() -> void:
	var b := RunBuild.make()
	for g in ["perun", "zhiva", "veles", "stribog", "kupala"]:
		assert_str(b.slot_of(g + "_a")).is_equal("aura")
		assert_bool(RuneOffer._pool(b, g).has(g + "_a")).override_failure_message(g).is_true()
	assert_bool(RuneOffer._pool(b, "kupala").has("kupala_fern")).is_false()

func test_active_ids_take_the_slot_and_the_fern() -> void:
	var b := RunBuild.from_arg("veles_a,kupala_fern")
	assert_array(LightAura.active_ids(b)).is_equal(["veles_a", "kupala_fern"])
	assert_array(LightAura.active_ids(RunBuild.make())).is_empty()

func test_lit_is_the_light_circle() -> void:
	assert_bool(LightAura.lit(Vector2(300, 0), Vector2.ZERO, 360.0)).is_true()
	assert_bool(LightAura.lit(Vector2(400, 0), Vector2.ZERO, 360.0)).is_false()
	assert_bool(LightAura.lit(Vector2.ZERO, Vector2.ZERO, 0.0)).is_false()

func test_timer_fires_each_period() -> void:
	var st := LightAura.step_timer(0.2, 0.5, 1.0)
	assert_bool(bool(st[0])).is_true()
	assert_float(float(st[1])).is_equal_approx(0.7, 0.0001)
	st = LightAura.step_timer(0.7, 0.5, 1.0)
	assert_bool(bool(st[0])).is_false()
	assert_bool(bool(LightAura.step_timer(0.0, 0.016, 0.0)[0])).is_true()

func test_zhiva_heals_only_when_quiet_and_never_past_max() -> void:
	assert_float(LightAura.zhiva_heal(1.0, 0.5, 1.0, 2.0, 1.0, 50.0, 100.0)).is_equal(0.0)
	assert_float(LightAura.zhiva_heal(1.0, 1.5, 1.0, 2.0, 2.0, 50.0, 100.0)).is_equal(4.0)
	assert_float(LightAura.zhiva_heal(1.0, 1.5, 1.0, 2.0, 1.0, 99.0, 100.0)).is_equal(1.0)

func test_stribog_pushes_shots_away_inside_the_light_only() -> void:
	var v := LightAura.push_shot(Vector2(-300, 0), Vector2(100, 0), Vector2.ZERO, 360.0, 1000.0, 1.0, 0.1)
	assert_float(v.x).is_equal_approx(-200.0, 0.001)
	var far := LightAura.push_shot(Vector2(-300, 0), Vector2(500, 0), Vector2.ZERO, 360.0, 1000.0, 1.0, 0.1)
	assert_float(far.x).is_equal(-300.0)

func test_glow_doubles_perun_stacks() -> void:
	assert_int(LightAura.shock_stacks(1.0, 1.0)).is_equal(1)
	assert_int(LightAura.shock_stacks(1.0, 2.0)).is_equal(2)
