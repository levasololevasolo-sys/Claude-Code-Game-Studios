## Рецепты стай (redesign plan У-3; src/enemies/pack_recipes.gd, packs.json):
## 10+ recipes per location, each valid by the pack rules (≤2 flyers, role caps,
## a front row plus a ranged or nuisance member, answers filled), open only
## where every member is open, formation rows in place, and support threads
## drawn only from a support to a buffed ally of its pack.
extends GdUnitTestSuite

static func _json(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % n))

func _enemies() -> Dictionary:
	return Tune.resolve_bases(_json("enemies"))

func test_ten_or_more_recipes_per_location() -> void:
	var per := {}
	for r: Dictionary in _json("packs").recipes:
		per[int(r.loc)] = int(per.get(int(r.loc), 0)) + 1
	for tier in range(1, 6):
		assert_int(int(per.get(tier, 0))).override_failure_message("loc %d" % tier).is_greater_equal(10)

func test_every_recipe_keeps_the_pack_rules() -> void:
	var tune := _json("tuning")
	var table := _enemies()
	var ids := {}
	for r: Dictionary in _json("packs").recipes:
		assert_bool(ids.has(String(r.id))).override_failure_message("dup " + String(r.id)).is_false()
		ids[String(r.id)] = true
		var p := PackRecipes.problems(r, table, tune)
		assert_array(p).override_failure_message(str(p)).is_empty()

func test_every_recipe_uses_its_locations_roster() -> void:
	var locs := _json("locations")
	for r: Dictionary in _json("packs").recipes:
		var intro: Dictionary = (locs[str(int(r.loc))] as Dictionary).intro
		for m: Dictionary in r.members:
			assert_bool(intro.has(String(m.kind))).override_failure_message("%s: %s" % [r.id, m.kind]).is_true()

func test_problems_catch_a_bad_recipe() -> void:
	var tune := _json("tuning")
	var bad := { "id": "bad", "loc": 1, "members": [{ "kind": "bloat", "slot": "high" }, { "kind": "bloat", "slot": "high" }, { "kind": "bat", "slot": "high" }], "answers": { "parry": "", "dodge": "x", "punish": "x" } }
	var p := PackRecipes.problems(bad, _enemies(), tune)
	assert_bool(str(p).contains("3 flyers")).is_true()
	assert_bool(str(p).contains("no front")).is_true()
	assert_bool(str(p).contains("answers.parry")).is_true()

func test_open_only_when_every_member_is_open() -> void:
	var recs: Array = _json("packs").recipes
	var intro: Dictionary = (_json("locations")["1"] as Dictionary).intro
	for r: Dictionary in PackRecipes.open_for(recs, 1, 1, 8, intro):
		for m: Dictionary in r.members:
			assert_int(int(intro[String(m.kind)])).is_less_equal(1)
	assert_int(PackRecipes.open_for(recs, 1, 1, 8, intro).size()).is_greater(0)
	assert_int(PackRecipes.open_for(recs, 1, 3, 8, intro).size()).is_greater(PackRecipes.open_for(recs, 1, 1, 8, intro).size())
	assert_array(PackRecipes.open_for(recs, 1, 3, 1, intro)).is_empty()

func test_pick_is_deterministic_and_fits_the_size() -> void:
	var recs: Array = _json("packs").recipes
	var locs := _json("locations")
	var c := PackRecipes.config(_json("tuning"))
	c.share = 1.0
	for tier in range(1, 6):
		var intro: Dictionary = (locs[str(tier)] as Dictionary).intro
		for s in 40:
			var a := RandomNumberGenerator.new()
			a.seed = s
			var b := RandomNumberGenerator.new()
			b.seed = s
			var ra := PackRecipes.pick(a, recs, tier, 3, 4, intro, c)
			var rb := PackRecipes.pick(b, recs, tier, 3, 4, intro, c)
			assert_str(str(ra)).is_equal(str(rb))
			assert_bool(ra.is_empty()).is_false()
			assert_int((ra.kinds as Array).size()).is_less_equal(4)
			assert_int((ra.kinds as Array).size()).is_equal((ra.slots as Array).size())

func test_share_zero_leaves_the_old_quotas() -> void:
	var c := PackRecipes.config({ "recipes": { "share": 0.0 } })
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	assert_bool(PackRecipes.pick(rng, _json("packs").recipes, 1, 3, 4, (_json("locations")["1"] as Dictionary).intro, c).is_empty()).is_true()

func test_formation_back_row_behind_front_and_high_above() -> void:
	var c := PackRecipes.config({})
	var slots: Array[String] = ["front", "front", "back", "high"]
	var f0 := PackRecipes.slot_offset(slots, 0, 1, 70.0, c)
	var f1 := PackRecipes.slot_offset(slots, 1, 1, 70.0, c)
	var bk := PackRecipes.slot_offset(slots, 2, 1, 70.0, c)
	var hi := PackRecipes.slot_offset(slots, 3, 1, 70.0, c)
	assert_float(f0.x + f1.x).is_equal_approx(0.0, 0.001)
	assert_float(bk.x).is_equal_approx(float(c.back_dx), 0.001)
	assert_float(PackRecipes.slot_offset(slots, 2, -1, 70.0, c).x).is_equal_approx(-float(c.back_dx), 0.001)
	assert_float(hi.y).is_less(0.0)
	assert_float(bk.y).is_equal(0.0)

func test_support_threads_only_to_buffed_allies_of_its_pack() -> void:
	var sup := [{ "pos": Vector2(0, 0), "pack": 1 }]
	var al := [
		{ "pos": Vector2(100, 0), "pack": 1, "buff": "tina" },
		{ "pos": Vector2(120, 0), "pack": 1, "buff": "" },
		{ "pos": Vector2(90, 0), "pack": 2, "buff": "tina" },
		{ "pos": Vector2(900, 0), "pack": 1, "buff": "haste" },
	]
	var l := SupportLinks.links(sup, al, 520.0)
	assert_int(l.size()).is_equal(1)
	assert_str(String(l[0][2])).is_equal("tina")
	assert_vector(l[0][1]).is_equal(Vector2(100, 0))
