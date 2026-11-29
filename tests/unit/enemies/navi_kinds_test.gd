## The six Витки Нави kinds (design/gdd/navi-turns.md §3.3-3.4, navi.json "kinds"):
## enemies.json rows with "base", roster from their виток in their land only, the
## first meeting in room 1, the flag-gated behaviours, the placeholder look.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const KINDS: Dictionary = { "bagnik": "crawler", "yrka": "wolf", "vyuzhnitsa": "snezhnitsa",
	"blud": "ringer", "veshtitsa": "bat", "znamenosets": "sentry" }
const BEHAVIOUR: Dictionary = { "bagnik": "charge_leap", "yrka": "behind_hop", "vyuzhnitsa": "fan_needles",
	"blud": "double_call", "veshtitsa": "swoop_spit", "znamenosets": "shield_wall" }

func after_test() -> void:
	Navi.level = 0

func _make(kind: String, seed_v: int = 7) -> Enemy:
	var e: Enemy = auto_free(EnemyRoster.make(kind))
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = seed_v
	e.setup()
	return e

func _free_shots(e: Enemy) -> void:
	for s in e.orphan_shots:
		s.free()
	e.orphan_shots.clear()

# ---------------- rows ----------------

func test_rows_resolve_with_their_base() -> void:
	var table: Dictionary = Tune.table("enemies")
	for id: String in KINDS:
		var row: Dictionary = table[id]
		assert_str(String(row.get("base", ""))).override_failure_message(id).is_equal(KINDS[id])
		assert_str(EnemyRoster.base_of(id, table)).is_equal(KINDS[id])
		assert_bool(EnemyRoster.KINDS.has(KINDS[id])).is_true()
		# Base fields filled in by Tune.resolve_bases, own colours kept.
		assert_bool(row.has("hp") and row.has("pack_role")).override_failure_message(id).is_true()
		assert_str(String(row.get("color", ""))).is_equal(String((Navi.table().kinds[id] as Dictionary).colour))

func test_make_runs_the_base_script_under_the_new_id() -> void:
	for id: String in KINDS:
		var e := _make(id)
		assert_object(e).is_instanceof(EnemyRoster.KINDS[KINDS[id]] as GDScript)
		assert_str(e.kind_id).is_equal(id)

func test_navi_json_kinds_match_enemies_json() -> void:
	var nk: Dictionary = Navi.table().kinds
	for id: String in nk:
		if id.begins_with("_"):
			continue
		assert_bool(Tune.table("enemies").has(id)).override_failure_message(id).is_true()
		assert_str(EnemyRoster.base_of(id, Tune.table("enemies"))).is_equal(String((nk[id] as Dictionary).base))

func test_lore_families_list_the_new_kinds() -> void:
	var fam: Dictionary = (Tune.table("enemies")._lore as Dictionary).families
	var want := { "bagnik": "drowned", "yrka": "zver", "vyuzhnitsa": "stuzha", "blud": "churki",
		"veshtitsa": "zver", "znamenosets": "upyr" }
	for id: String in want:
		assert_bool(((fam[want[id]] as Dictionary).kinds as Array).has(id)).override_failure_message(id).is_true()

func test_nav_kinds_are_navi_creatures() -> void:
	for id in ["yrka", "vyuzhnitsa", "blud"]:
		assert_bool(bool((Tune.table("enemies")[id] as Dictionary).get("nav", false))).override_failure_message(id).is_true()

# ---------------- roster ----------------

func test_for_tier_at_navi_0_is_the_location_row_itself() -> void:
	var locs: Dictionary = Tune.table("locations")
	for tier in range(1, 6):
		var r := EnemyRoster.for_tier(tier, locs, Tune.data, 0)
		assert_array(r.roster as Array).is_equal((locs[str(tier)] as Dictionary).roster)
		assert_dict(r.intro as Dictionary).is_equal((locs[str(tier)] as Dictionary).intro)

func test_roster_offers_each_kind_only_from_its_level_and_only_in_its_land() -> void:
	var locs: Dictionary = Tune.table("locations")
	var home := { "bagnik": 1, "yrka": 2, "vyuzhnitsa": 3, "blud": 2, "veshtitsa": 4, "znamenosets": 5 }
	for id: String in home:
		var from := int((Navi.table().kinds[id] as Dictionary).from)
		for tier in range(1, 6):
			var before := EnemyRoster.for_tier(tier, locs, Tune.data, from - 1)
			var at := EnemyRoster.for_tier(tier, locs, Tune.data, from)
			assert_bool((before.roster as Array).has(id)).override_failure_message("%s tier %d before" % [id, tier]).is_false()
			var here: bool = tier == int(home[id])
			assert_bool((at.roster as Array).has(id)).override_failure_message("%s tier %d" % [id, tier]).is_equal(here)
			assert_bool((at.intro as Dictionary).has(id)).is_equal(here)
			if here:
				assert_int(int((at.intro as Dictionary)[id])).is_equal(1)

func test_for_tier_does_not_touch_the_cached_table() -> void:
	var locs: Dictionary = Tune.table("locations")
	EnemyRoster.for_tier(1, locs, Tune.data, 15)
	assert_bool(((locs["1"] as Dictionary).roster as Array).has("bagnik")).is_false()
	assert_bool(((locs["1"] as Dictionary).intro as Dictionary).has("bagnik")).is_false()

func test_navi_first_only_on_the_arrival_level() -> void:
	var locs: Dictionary = Tune.table("locations")
	var nt := Navi.table()
	assert_array(EnemyRoster.navi_first(1, locs, 5, nt)).is_equal(["bagnik"])
	assert_array(EnemyRoster.navi_first(1, locs, 6, nt)).is_empty()
	assert_array(EnemyRoster.navi_first(2, locs, 12, nt)).is_equal(["blud"])
	assert_array(EnemyRoster.navi_first(2, locs, 0, nt)).is_empty()

func test_first_meeting_leads_pack_0_of_room_1() -> void:
	var locs: Dictionary = Tune.table("locations")
	var nt := Navi.table()
	var intro: Dictionary = EnemyRoster.for_tier(1, locs, Tune.data, 5).intro
	var ctx := { "w": EnemyRoster.navi_kinds(1, locs, 5, nt), "first": EnemyRoster.navi_first(1, locs, 5, nt) }
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var kinds := EnemyRoster.pack_kinds_intro(rng, 3, 0, 1, 1, intro, Tune.table("enemies"), Tune.data, true, ctx)
	assert_str(kinds[0]).is_equal("bagnik")

func test_pack_draws_at_navi_0_are_the_old_ones() -> void:
	var intro: Dictionary = (Tune.table("locations")["2"] as Dictionary).intro
	for seed_v in [1, 2, 3, 4, 5]:
		var a := RandomNumberGenerator.new()
		a.seed = seed_v
		var b := RandomNumberGenerator.new()
		b.seed = seed_v
		var old := EnemyRoster.pack_kinds_intro(a, 4, 1, 3, 2, intro, Tune.table("enemies"), Tune.data, true, { "w": {}, "first": [] })
		Navi.level = 0
		var now := EnemyRoster.pack_kinds_intro(b, 4, 1, 3, 2, intro, Tune.table("enemies"), Tune.data)
		assert_array(now).is_equal(old)
		assert_int(b.state).is_equal(a.state)

func test_navi_keep_uses_the_weight() -> void:
	var w := { "bagnik": 0.9 }
	assert_bool(EnemyRoster.navi_keep("bagnik", w, 0.5)).is_true()
	assert_bool(EnemyRoster.navi_keep("bagnik", w, 0.95)).is_false()
	assert_bool(EnemyRoster.navi_keep("crawler", w, 0.99)).is_true()

func test_land_of_each_location() -> void:
	var locs: Dictionary = Tune.table("locations")
	assert_array([1, 2, 3, 4, 5].map(func(t: int) -> String: return EnemyRoster.land_of(t, locs))) \
		.is_equal(["swamp", "forest", "frost", "bridge", "koschei"])

# ---------------- behaviours ----------------

func test_behaviours_on_only_from_their_level_and_only_for_their_kind() -> void:
	for id: String in BEHAVIOUR:
		var from := int(Navi.behaviour(BEHAVIOUR[id]).from)
		Navi.level = from - 1
		assert_bool(Navi.has(id, BEHAVIOUR[id])).override_failure_message(id).is_false()
		Navi.level = from
		assert_bool(Navi.has(id, BEHAVIOUR[id])).override_failure_message(id).is_true()
		Navi.level = 15
		assert_bool(Navi.has(KINDS[id], BEHAVIOUR[id])).override_failure_message(KINDS[id]).is_false()

func test_bagnik_charge_ends_in_leap_by_chance() -> void:
	Navi.level = 5
	var e := _make("bagnik", 11)
	var roll := RandomNumberGenerator.new()
	roll.seed = 11
	roll.state = e.rng.state
	var leaps := roll.randf() < float(Navi.behaviour("charge_leap").chance)
	e.st = "charge"
	e.t = 0.0
	e.think(DT, e.position + Vector2(200, 0))
	assert_str(e.st).is_equal("crouch" if leaps else "recover")
	assert_bool((e as Crawler).mud_leap).is_equal(leaps)

func test_bagnik_at_navi_0_recovers_after_charge() -> void:
	var e := _make("bagnik")
	var before := e.rng.state
	e.st = "charge"
	e.t = 0.0
	e.think(DT, e.position + Vector2(200, 0))
	assert_str(e.st).is_equal("recover")
	assert_int(e.rng.state).is_equal(before)

func test_yrka_hops_over_the_hero() -> void:
	Navi.level = 5
	var e := _make("yrka")
	e.position = Vector2(400, 0)
	e.st = "run"
	e.cd = 0.0
	var hp := Vector2(500, 0)
	e.think(DT, hp)
	assert_str(e.st).is_equal("crouch")
	assert_bool((e as Wolf).over).is_true()
	e.t = 0.0
	e.think(DT, hp)
	assert_str(e.st).is_equal("over")
	assert_float(e.vel.y).is_less(0.0)
	assert_float(e.vel.x).is_greater(0.0)
	assert_float(e.contact_damage()).is_equal(0.0)

func test_yrka_at_level_4_bites_forward() -> void:
	Navi.level = 4
	var e := _make("yrka")
	e.st = "run"
	e.cd = 0.0
	e.think(DT, e.position + Vector2(100, 0))
	e.t = 0.0
	e.think(DT, e.position + Vector2(100, 0))
	assert_str(e.st).is_equal("bite")

func test_vyuzhnitsa_fires_a_fan_with_a_stop_needle() -> void:
	Navi.level = 5
	var e := _make("vyuzhnitsa")
	e.st = "cast"
	e.t = 0.0
	e.think(DT, e.position + Vector2(400, 0))
	var b := Navi.behaviour("fan_needles")
	assert_int(e.orphan_shots.size()).is_equal(int(b.needles))
	var stops := e.orphan_shots.filter(func(s: EnemyShot) -> bool: return (s as FrostNeedle).stop_in > 0.0)
	assert_int(stops.size()).is_equal(int(b.stop_needle))
	assert_str(e.st).is_equal("walk")
	_free_shots(e)

func test_vyuzhnitsa_at_navi_0_casts_the_volley() -> void:
	var e := _make("vyuzhnitsa")
	e.st = "cast"
	e.t = 0.0
	e.think(DT, e.position + Vector2(400, 0))
	assert_str(e.st).is_equal("volley")
	_free_shots(e)

func test_stop_needle_hangs_then_flies_on() -> void:
	var s: FrostNeedle = auto_free(FrostNeedle.new())
	s.vel = Vector2(100, 0)
	s.life = 5.0
	s.stop_in = 0.05
	s.stop_hold = 0.1
	s._stop_tick(0.06)
	assert_vector(s.vel).is_equal(Vector2.ZERO)
	s._stop_tick(0.11)
	assert_vector(s.vel).is_equal(Vector2(100, 0))

func test_blud_steps_out_a_second_time_in_front() -> void:
	Navi.level = 12
	var e := _make("blud")
	e.position = Vector2(600, 0)  # first exit, behind a hero at 500
	e.st = "swipe"
	e.t = 0.0
	e.think(DT, Vector2(500, 0))
	assert_str(e.st).is_equal("gone")
	assert_bool((e as Ringer).second).is_true()
	assert_float((e as Ringer).dest_x).is_less(500.0)
	assert_float(e.t).is_equal_approx(float(Navi.behaviour("double_call").second_gap), 0.001)
	# After the second swipe it recovers.
	e.st = "swipe"
	e.t = 0.0
	e.think(DT, Vector2(500, 0))
	assert_str(e.st).is_equal("recover")
	assert_bool((e as Ringer).second).is_false()

func test_blud_at_level_11_recovers_after_one_swipe() -> void:
	Navi.level = 11
	var e := _make("blud")
	e.st = "swipe"
	e.t = 0.0
	e.think(DT, e.position + Vector2(100, 0))
	assert_str(e.st).is_equal("recover")

func test_veshtitsa_spits_at_the_bottom_of_the_swoop_once() -> void:
	Navi.level = 12
	var e := _make("veshtitsa")
	e.position = Vector2(300, e.ground() - 20.0)
	e.st = "swoop"
	e.t = 0.5
	e.think(DT, Vector2(500, e.ground()))
	assert_int(e.orphan_shots.size()).is_equal(int(Navi.behaviour("swoop_spit").spit_count))
	e.st = "swoop"
	e.t = 0.5
	e.think(DT, Vector2(500, e.ground()))
	assert_int(e.orphan_shots.size()).is_equal(int(Navi.behaviour("swoop_spit").spit_count))
	_free_shots(e)

func test_veshtitsa_at_navi_0_does_not_spit() -> void:
	var e := _make("veshtitsa")
	e.position = Vector2(300, e.ground() - 20.0)
	e.st = "swoop"
	e.t = 0.5
	e.think(DT, Vector2(500, e.ground()))
	assert_int(e.orphan_shots.size()).is_equal(0)

func test_znamenosets_wall_slows_the_walk() -> void:
	Navi.level = 12
	var e := _make("znamenosets") as Sentry
	assert_float(e._navi_wall_k()).is_equal(1.0)
	e.wall_t = 0.1
	assert_float(e._navi_wall_k()).is_equal(float(Navi.behaviour("shield_wall").wall_speed_mult))

func test_znamenosets_banner_links_shields_and_hastes_others() -> void:
	Navi.level = 12
	var b := _make("znamenosets") as Sentry
	var shield := _make("sentry") as Sentry
	var other := _make("crawler")
	b.position = Vector2(500, 0)
	shield.position = Vector2(560, 0)
	other.position = Vector2(680, 0)
	add_child(b)
	add_child(shield)
	add_child(other)
	b._navi_shield_wall(DT)
	assert_float(shield.wall_t).is_greater(0.0)
	assert_float(b.wall_t).is_greater(0.0)
	assert_float(other.haste_t).is_greater(0.0)
	assert_float(other.haste_mult).is_equal(float(Navi.behaviour("shield_wall").banner_haste_mult))

func test_sentry_at_navi_15_carries_no_banner() -> void:
	Navi.level = 15
	var s := _make("sentry") as Sentry
	var other := _make("crawler")
	s.position = Vector2(500, 0)
	other.position = Vector2(560, 0)
	add_child(s)
	add_child(other)
	s._navi_shield_wall(DT)
	assert_float(other.haste_t).is_equal(0.0)

# ---------------- pure helpers ----------------

func test_over_x_lands_past_the_hero_or_on_the_near_side_in_a_corner() -> void:
	assert_float(NaviKindRules.over_x(400, 500, 150, 0, 0)).is_equal(650.0)
	assert_float(NaviKindRules.over_x(600, 500, 150, 0, 0)).is_equal(350.0)
	assert_float(NaviKindRules.over_x(400, 900, 150, 1000, 40)).is_equal(750.0)

func test_hop_vx_covers_the_distance_in_the_air_time() -> void:
	var vx := NaviKindRules.hop_vx(300.0, 500.0, 2000.0)
	assert_float(vx * 2.0 * 500.0 / 2000.0).is_equal_approx(300.0, 0.001)

func test_fan_angles_are_centred() -> void:
	var a := NaviKindRules.fan_angles(1.0, 5, 0.22)
	assert_int(a.size()).is_equal(5)
	assert_float(a[2]).is_equal_approx(1.0, 0.0001)
	assert_float(a[4] - a[0]).is_equal_approx(0.88, 0.0001)

func test_stop_indices_from_the_middle() -> void:
	assert_array(NaviKindRules.stop_indices(5, 1)).is_equal([2])
	assert_array(NaviKindRules.stop_indices(5, 3)).is_equal([2, 3, 1])
	assert_array(NaviKindRules.stop_indices(3, 0)).is_empty()

func test_second_x_front_is_the_other_side() -> void:
	assert_float(NaviKindRules.second_x(630, 500, 130, "front", 0, 0)).is_equal(370.0)
	assert_float(NaviKindRules.second_x(370, 500, 130, "front", 0, 0)).is_equal(630.0)
	assert_float(NaviKindRules.second_x(370, 500, 130, "back", 0, 0)).is_equal(370.0)

func test_banner_effect_by_distance() -> void:
	assert_str(NaviKindRules.banner_effect(Vector2.ZERO, Vector2(100, 0), true, 120, 220)).is_equal("wall")
	assert_str(NaviKindRules.banner_effect(Vector2.ZERO, Vector2(100, 0), false, 120, 220)).is_equal("haste")
	assert_str(NaviKindRules.banner_effect(Vector2.ZERO, Vector2(200, 0), true, 120, 220)).is_equal("haste")
	assert_str(NaviKindRules.banner_effect(Vector2.ZERO, Vector2(300, 0), false, 120, 220)).is_equal("")

# ---------------- look ----------------

func test_each_kind_has_its_own_feature_and_draws_on_base_sheets() -> void:
	var seen := {}
	for id: String in KINDS:
		var f := NaviKindLook.feature_of(id, Tune.table("enemies"))
		assert_str(f).override_failure_message(id).is_not_empty()
		assert_bool(seen.has(f)).is_false()
		seen[f] = true
		assert_str(DrawnEnemyVisual.sheet_kind(id)).is_equal(KINDS[id])
		assert_bool(DrawnEnemyVisual.has_kind(id)).is_true()
	assert_str(DrawnEnemyVisual.sheet_kind("polkan")).is_equal("polkan")

func test_size_k_stretches_to_the_kind_size_without_the_legs() -> void:
	var k := NaviKindLook.size_k({ "w": 56, "h": 52, "look": { "lift": 14 } }, { "w": 62, "h": 38 })
	assert_float(k.x).is_equal_approx(56.0 / 62.0, 0.0001)
	assert_float(k.y).is_equal_approx(1.0, 0.0001)

func test_accent_prefers_the_look_accent() -> void:
	assert_str(NaviKindLook.accent_of({ "color": "#000000", "look": { "accent": "#ff0000" }, "mane": "#00ff00" }).to_html(false)).is_equal("ff0000")
	assert_str(NaviKindLook.accent_of({ "color": "#000000", "dress": "#0000ff" }).to_html(false)).is_equal("0000ff")
