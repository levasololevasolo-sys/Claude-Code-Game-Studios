## Ритм локации (redesign plan У-1) and встречи (У-2) over 105 seeds of all
## five locations: every level builds, every room has a stage role, the main
## path reads «вход → заслон → … → развилка → … → элитный заслон → логово»,
## the first заслон and the elite arena hold an encounter, a trail holds at
## most one, encounters never change the layout or the packs, and every
## encounter's waves resolve inside the room's threat budget.
extends GdUnitTestSuite

const SEEDS: int = 105
## Seeds also built without encounters to compare layouts (builds take ~0.6 s).
const PLAIN_SEEDS: int = 10
const STAGES: Array[String] = ["entry", "zaslon", "elite", "fight", "fork", "shrine", "transit", "lair", "side"]

static func _json(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % n))

static var _cache: Dictionary = {}

## Levels of seed s (tier 1 + s % 5) with and without encounters.
static func _levels() -> Array:
	if _cache.has("l"):
		return _cache.l
	var tune := _json("tuning")
	var arts := _json("artifacts")
	var enc := EncounterRunner.for_runs(_json("encounters"), 0)  # a fresh save: no trail encounters in Л1 (GD-08)
	var locs := _json("locations")
	var out: Array = []
	for s in SEEDS:
		var tier := 1 + s % 5
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_seals(LevelGen.tuning_for(tune), arts, tier)
		var seed_value := LevelGen.level_seed(9000 + s, tier)
		var with := LevelGen.build(seed_value, tier, lib, LevelGen.with_encounters(t, enc), { "elites_ok": true })
		var plain: Dictionary = LevelGen.build(seed_value, tier, lib, t, { "elites_ok": true }) if s < PLAIN_SEEDS else {}
		out.append({ "tier": tier, "lv": with, "plain": plain })
	_cache.l = out
	return out

func test_every_seed_builds_with_a_stage_on_every_room() -> void:
	for e: Dictionary in _levels():
		var lv: Dictionary = e.lv
		assert_bool(bool(lv.ok)).is_true()
		var count := {}
		for r: Dictionary in lv.rooms:
			assert_bool(STAGES.has(String(r.get("stage", "")))).override_failure_message(str(r)).is_true()
			count[r.stage] = int(count.get(r.stage, 0)) + 1
		assert_int(int(count.get("entry", 0))).is_equal(1)
		assert_int(int(count.get("lair", 0))).is_equal(1)
		assert_int(int(count.get("fork", 0))).is_greater_equal((lv.forks as Array).size())

func test_main_path_opens_with_a_zaslon_and_closes_with_the_elite_arena() -> void:
	var elites := 0
	for e: Dictionary in _levels():
		var lv: Dictionary = e.lv
		var sec0 := false
		var elite_sec := -1
		for r: Dictionary in lv.rooms:
			if String(r.stage) == "zaslon" and String(r.path) == "main":
				assert_int(int(r.sec)).is_equal(0)
				sec0 = true
			if String(r.stage) == "elite":
				elite_sec = int(r.sec)
				assert_str(String(r.path)).is_equal("main")
		assert_bool(sec0).override_failure_message("seed tier %d" % e.tier).is_true()
		if elite_sec >= 0:
			elites += 1
			assert_int(elite_sec).is_equal((lv.forks as Array).size())
	# The last stretch's fight room may be missing on a rare layout (shaft only).
	assert_int(elites).is_greater_equal(int(SEEDS * 0.9))

func test_zaslon_and_elite_hold_encounters_a_trail_at_most_one() -> void:
	var enc := _json("encounters")
	for e: Dictionary in _levels():
		var lv: Dictionary = e.lv
		var by_room := {}
		for en: Dictionary in lv.encounters:
			by_room[int(en.room)] = en
			var room: Dictionary = lv.rooms[int(en.room)]
			assert_str(String(en.stage)).is_equal(String(room.stage))
			var row := EncounterRunner.row(enc, String(en.id))
			assert_bool((row.stages as Array).has(String(en.stage))).is_true()
			assert_int(int(row.get("tier_min", 1))).is_less_equal(int(e.tier))
		var per_trail := {}
		for r: Dictionary in lv.rooms:
			var st := String(r.stage)
			if (st == "elite" or (st == "zaslon" and String(r.path) == "main")):
				assert_bool(by_room.has(int(r.i))).override_failure_message("room %d %s" % [r.i, st]).is_true()
			if by_room.has(int(r.i)) and String(r.path) == "trail":
				per_trail[str(r.trail)] = int(per_trail.get(str(r.trail), 0)) + 1
		for key: String in per_trail:
			assert_int(int(per_trail[key])).is_less_equal(1)
		# On one walk through: section 1, the elite arena, one trail per fork.
		assert_int((lv.encounters as Array).size()).is_less_equal(2 + 3 * (lv.forks as Array).size())

func test_tier_one_has_no_trail_encounters() -> void:
	for e: Dictionary in _levels():
		if int(e.tier) != 1:
			continue
		for en: Dictionary in e.lv.encounters:
			assert_str(String((e.lv.rooms[int(en.room)] as Dictionary).path)).is_equal("main")

func test_encounters_do_not_change_layout_or_packs() -> void:
	for e: Dictionary in _levels():
		if (e.plain as Dictionary).is_empty():
			continue
		assert_bool(e.lv.grid == e.plain.grid).is_true()
		assert_str(str(e.lv.packs)).is_equal(str(e.plain.packs))
		assert_array(e.plain.encounters).is_empty()

func test_encounter_rooms_have_spawn_marks() -> void:
	for e: Dictionary in _levels():
		for en: Dictionary in e.lv.encounters:
			assert_int((en.marks as Array).size()).is_greater(0)
			assert_int(int(en.k)).is_greater_equal(1)

func test_encounter_waves_of_every_seed_fit_the_room_budget() -> void:
	var enc := _json("encounters")
	var tune := _json("tuning")
	var table := Tune.resolve_bases(_json("enemies"))
	var locs := _json("locations")
	var recipes: Array = _json("packs").recipes
	var tc := ThreatBudget.config(_json("threat"))
	for e: Dictionary in _levels():
		var intro: Dictionary = (locs[str(int(e.tier))] as Dictionary).intro
		for en: Dictionary in e.lv.encounters:
			var row := EncounterRunner.row(enc, String(en.id))
			var rng := RandomNumberGenerator.new()
			rng.seed = int(en.room) * 31 + int(e.tier)
			for wv: Dictionary in row.waves:
				var w := EncounterRunner.wave_kinds(rng, wv, int(e.tier), int(en.k), 4, recipes, intro, table, tune, tc)
				assert_int((w.kinds as Array).size()).is_greater(0)
				if (w.kinds as Array).size() > 1:
					assert_float(float(w.spent)).is_less_equal(ThreatBudget.budget(int(e.tier), int(en.k), 4, tc) + 0.001)

func test_room_count_stays_in_rooms_min_to_rooms_max_mean_at_most_50() -> void:
	# У-1: 65-90 rooms a level became 35-45 on average. GD-03 (three-gate forks)
	# and LD-7 (second branches) add rooms: every level keeps level.rooms_min..
	# rooms_max (38-55, links counted), the mean stays at most 50.
	var lt: Dictionary = _json("tuning").level
	var sum := 0
	for e: Dictionary in _levels():
		var n := (e.lv.rooms as Array).size()
		sum += n
		assert_int(n).override_failure_message("tier %d: %d rooms" % [e.tier, n]).is_between(int(lt.rooms_min), int(lt.rooms_max))
	var mean := float(sum) / SEEDS
	assert_float(mean).is_between(38.0, 50.0)
