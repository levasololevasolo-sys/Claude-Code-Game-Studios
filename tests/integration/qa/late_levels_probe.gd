## LD-1 / LD-2 / GD-06 acceptance probe: builds N seeds of tiers 4 and 5 (or the
## tiers given) and prints fallbacks, room counts, bog cells, oak gates and
## the svetets checks.
## godot --headless --path . -s res://tests/integration/qa/late_levels_probe.gd -- n=200 tiers=4,5
extends SceneTree

func _init() -> void:
	var tune: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	var arts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/artifacts.json"))
	var enc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/encounters.json"))
	var locs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/locations.json"))
	var n := 200
	var tiers: Array = [4, 5]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("n="):
			n = int(a.substr(2))
		elif a.begins_with("tiers="):
			tiers = []
			for t: String in a.substr(6).split(","):
				tiers.append(int(t))
	for tier: int in tiers:
		var libname := String((locs[str(tier)] as Dictionary).get("lib", "swamp"))
		var lib := LevelGen.library(libname)
		var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(tune), arts, tier), enc)
		var fb := 0
		var counts: Array = []
		var bog := 0
		var oak := 0
		var lit_ok := 0
		var dark_shut := 0
		var uniq_twice := 0
		var hero_levels := 0
		var kinds := {}
		var t0 := Time.get_ticks_msec()
		for s in n:
			var lv := LevelGen.build(LevelGen.level_seed(9000 + s, tier), tier, lib, t, { "elites_ok": true, "knight": true })
			if bool(lv.get("fallback", false)):
				fb += 1
			counts.append((lv.rooms as Array).size())
			for line: String in lv.grid:
				if line.contains("~") or line.contains("B"):
					bog += 1
					break
			if LevelGen.oak_fork(lv) >= 0:
				oak += 1
			var seen := {}
			for r: Dictionary in lv.rooms:
				kinds[String(r.kind)] = int(kinds.get(String(r.kind), 0)) + 1
				var base := String(r.id).trim_suffix("~m")
				if String(r.id).contains("hall_hero"):
					if not seen.has(base):
						hero_levels += 1
					if seen.has(base):
						uniq_twice += 1
					seen[base] = true
			if LightGates.lair_open(lv, lib, LightGates.all_lit(lv)):
				lit_ok += 1
			if not LightGates.lair_open(lv, lib, {}):
				dark_shut += 1
		counts.sort()
		print("tier %d lib %s seeds %d fallback %d rooms min %d median %d max %d bog_levels %d oak %d lit_open %d dark_shut %d hero_twice %d hero_levels %d ms %d" % [
			tier, libname, n, fb, counts[0], counts[counts.size() / 2], counts[-1], bog, oak, lit_ok, dark_shut, uniq_twice, hero_levels, Time.get_ticks_msec() - t0])
		print("  kinds ", kinds)
	quit()
