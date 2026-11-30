## Prints room counts per tier (LD-1/LD-2 acceptance: 38-50 rooms on tiers 4-5,
## no fallback). Default 12 seeds; `seeds=200` for the acceptance run. Other
## key=value args override LevelGen tuning keys.
## godot --headless --path . res://tests/integration/qa/room_count_probe.tscn -- seeds=200 key=value ...
extends Node

## Runs as a scene (not -s) so the Tune autoload, which LevelGen needs, is loaded.
func _ready() -> void:
	var tune: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	var arts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/artifacts.json"))
	var enc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/encounters.json"))
	var locs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/locations.json"))
	var args := OS.get_cmdline_user_args()
	var seeds := 12
	for a: String in args:
		if a.begins_with("seeds="):
			seeds = int(a.get_slice("=", 1))
	for tier in range(1, 6):
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(tune), arts, tier), enc)
		for a: String in args:
			if not a.begins_with("seeds="):
				t[a.get_slice("=", 0)] = float(a.get_slice("=", 1))
		var tot: Array = []
		var nolink: Array = []
		var fb := 0
		var sum := 0
		for s in seeds:
			var lv := LevelGen.build(LevelGen.level_seed(9000 + s, tier), tier, lib, t, { "elites_ok": true })
			if bool(lv.get("fallback", false)):
				fb += 1
			tot.append((lv.rooms as Array).size())
			sum += (lv.rooms as Array).size()
			var n := 0
			for r: Dictionary in lv.rooms:
				if String(r.kind) != "link":
					n += 1
			nolink.append(n)
		tot.sort()
		nolink.sort()
		print("tier %d min %d median %d max %d mean %d nolink %d-%d fallback %d/%d" % [tier, tot[0], tot[seeds / 2], tot[-1], sum / seeds, nolink[0], nolink[-1], fb, seeds])
	CheckExit.quit(self)
