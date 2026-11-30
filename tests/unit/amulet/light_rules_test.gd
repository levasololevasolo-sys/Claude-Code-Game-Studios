## What is left of «Свет — это правило» (CD-1, CD-3) after the darkness was
## removed (owner 2026-11-30): the ward radii, the unseen-hit rule, the rim
## hierarchy of veiled enemies, Новолуние and the open-sky flag.
extends GdUnitTestSuite

func test_shipped_radii_are_210_375_540_600() -> void:
	var t := Tune.data
	assert_float(AmuletRules.light_min(t)).is_equal(185.0)
	assert_float(AmuletRules.light_radius(0.0, t)).is_equal_approx(210.0, 0.5)
	assert_float(AmuletRules.light_radius(50.0, t)).is_equal_approx(375.0, 0.5)
	assert_float(AmuletRules.light_radius(100.0, t)).is_equal_approx(540.0, 0.5)
	assert_float(AmuletRules.light_radius(150.0, t)).is_equal_approx(600.0, 0.5)

func test_empty_amulet_lights_a_third_of_the_screen_width() -> void:
	# camera_zoom 1.5 at 1920 px shows 1280 px of the world.
	var seen := 1920.0 / float(Tune.data.get("camera_zoom", 1.5))
	assert_float(2.0 * AmuletRules.light_radius(0.0, Tune.data) / seen).is_less(0.35)

func test_dark_mutator_is_gone_and_novolunie_dims_the_light_base() -> void:
	var muts: Dictionary = Tune.table("mutators").get("mutators", {})
	assert_bool(muts.has("dark")).is_false()
	assert_bool(RoomMutators.IDS.has("dark")).is_false()
	var nov: Dictionary = {}
	for o: Dictionary in Tune.table("omens").get("omens", []):
		if String(o.get("id", "")) == "novolunie":
			nov = o
	assert_dict(nov).is_not_empty()
	assert_float(Omens.num(nov, "light_base_mult", 1.0)).is_equal(0.8)
	assert_float(Omens.num(nov, "dark_add", 0.0)).is_equal(0.0)
	assert_float(Omens.mut_w(nov, "dark")).is_equal(1.0)

func test_omen_light_scales_the_amulet_radius() -> void:
	var a := Amulet.make("ring", Tune.data, { "name": "Коло" })
	var r0 := a.light_radius()
	a.omen_light = 0.8
	assert_float(a.light_radius()).is_less(r0)

func test_unseen_hit_rule() -> void:
	assert_bool(LightRules.unseen(Hit.Kind.CONTACT, false, 0.0)).is_true()
	assert_bool(LightRules.unseen(Hit.Kind.STRIKE, false, 0.3)).is_false()
	assert_bool(LightRules.unseen(Hit.Kind.STRIKE, true, 0.0)).is_false()
	assert_bool(LightRules.unseen(Hit.Kind.PROJECTILE, false, 0.0)).is_false()

func test_floor_zone_tick_is_never_unseen() -> void:
	# a zone or status tick lands where the hero stands, inside his own light
	assert_bool(LightRules.unseen(Hit.Kind.TICK, false, 0.0)).is_false()

func test_nav_silhouette_is_dimmer() -> void:
	assert_float(float((Tune.data.nav_light as Dictionary).silhouette_a)).is_equal(0.3)

func test_rim_hierarchy_lit_dark_nav() -> void:
	var rest := { "col": Color.BLACK, "alpha": 0.8, "width": 2.4, "back": 0.34 }
	var edge := Color("#4f6d5c")
	var lit := DrawnEnemyVisual.light_rim("lit", rest, edge, 0.45)
	assert_float(float(lit.alpha)).is_equal(0.8)
	var dark := DrawnEnemyVisual.light_rim("dark", rest, edge, 0.45)
	assert_object(dark.col).is_equal(edge)
	assert_float(float(dark.alpha)).is_equal(0.45)
	assert_float(float(dark.back)).is_equal(0.0)
	var nav := DrawnEnemyVisual.light_rim("nav", rest, edge, 0.45)
	assert_float(float(nav.alpha)).is_equal(0.0)

func test_open_sky_follows_the_sky_flag_else_band_zero() -> void:
	assert_bool(LevelFlow.open_sky({ "band": 0 })).is_true()
	assert_bool(LevelFlow.open_sky({ "band": 1 })).is_false()
	assert_bool(LevelFlow.open_sky({ "band": 0, "sky": false })).is_false()
	assert_bool(LevelFlow.open_sky({ "band": 2, "sky": true })).is_true()
