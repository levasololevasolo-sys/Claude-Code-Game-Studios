## Encounter coverage measure (ТЗ LD-6, GD-08). Headless:
##   godot --headless --path . -s res://tools/level/encounter_coverage.gd
## Builds LAYOUTS level layouts per location (LevelGen.build, the shipped
## tables), then re-rolls LevelGen.assign_encounters on them with a fresh
## stream per (seed, run, location) — the layout and the encounter pick have
## their own streams, so this is the encounter roll of that many runs on a
## sample of layouts. Prints:
##   LD-6: over 100 seeds, how often each local encounter shows in its location;
##   GD-08: over 200 seeds × 3 runs (runs 0, 1, 2 of a save, all 5 locations
##   reached), the share of seeds where each trail challenge shows at least
##   once, and each encounter's share of all encounters.
## Observations only: it never passes or fails anything.
extends SceneTree

const LAYOUTS: int = 24

func _initialize() -> void:
	var tune := _json("tuning")
	var enc := _json("encounters")
	var arts := _json("artifacts")
	var locs := _json("locations")
	var lays := {}
	for tier in range(1, 6):
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_seals(LevelGen.tuning_for(tune), arts, tier)
		var arr: Array = []
		for s in LAYOUTS:
			var lv := LevelGen.build(LevelGen.level_seed(5000 + s, tier), tier, lib, t, { "elites_ok": true })
			if bool(lv.get("ok", false)):
				arr.append(lv)
		lays[tier] = arr
	# LD-6: 100 seeds, the seasoned save (runs >= 3).
	print("LD-6 local encounters, 100 seeds a location (seeds with >= 1 / total shows):")
	var e3 := EncounterRunner.for_runs(enc, 3)
	for tier in range(1, 6):
		var seen := {}
		var total := {}
		for s in 100:
			var lv: Dictionary = lays[tier][s % (lays[tier] as Array).size()]
			var got := {}
			for en: Dictionary in LevelGen.assign_encounters(lv, LevelGen.with_encounters({}, e3), tier, hash([s, tier, "ld6"])):
				got[String(en.id)] = true
				total[String(en.id)] = int(total.get(String(en.id), 0)) + 1
			for id: String in got:
				seen[id] = int(seen.get(id, 0)) + 1
		var line := PackedStringArray()
		for row: Dictionary in enc.list:
			if (row.get("loc", []) as Array).any(func(x: Variant) -> bool: return int(x) == EncounterRunner.location_id(tier)):
				line.append("%s %d/%d" % [row.id, int(seen.get(String(row.id), 0)), int(total.get(String(row.id), 0))])
		print("  loc %d: %s" % [tier, ", ".join(line)])
	# GD-08: 200 seeds × 3 runs (runs 0..2), every location.
	var trail := ["frost_blizzard_ambush", "forest_bat_nest", "chur_lamp", "hunt_runner"]
	var hit := {}
	var count := {}
	var all := 0
	for s in 200:
		var got := {}
		for run in 3:
			var er := EncounterRunner.for_runs(enc, run)
			for tier in range(1, 6):
				var lv: Dictionary = lays[tier][(s * 3 + run) % (lays[tier] as Array).size()]
				for en: Dictionary in LevelGen.assign_encounters(lv, LevelGen.with_encounters({}, er), tier, hash([s, run, tier, "gd08"])):
					got[String(en.id)] = true
					count[String(en.id)] = int(count.get(String(en.id), 0)) + 1
					all += 1
		for id: String in got:
			hit[id] = int(hit.get(id, 0)) + 1
	print("GD-08 200 seeds x 3 runs: seeds where it shows >= 1 time; share of all %d encounters:" % all)
	for row: Dictionary in enc.list:
		var id := String(row.id)
		print("  %s%s: %d/200, share %.1f%%" % [id, " (trail challenge)" if id in trail else "", int(hit.get(id, 0)), 100.0 * float(count.get(id, 0)) / maxf(1.0, float(all))])
	quit()

static func _json(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % n))
