## Prints room counts per tier over 12 seeds (redesign plan У-1: 35-45 rooms).
## godot --headless --path . -s res://tests/integration/qa/room_count_probe.gd -- key=value ...
extends SceneTree

func _init() -> void:
	var tune: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	var arts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/artifacts.json"))
	var enc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/encounters.json"))
	var locs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/locations.json"))
	var args := OS.get_cmdline_user_args()
	for tier in range(1, 6):
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(tune), arts, tier), enc)
		for a: String in args:
			t[a.get_slice("=", 0)] = float(a.get_slice("=", 1))
		var tot: Array = []
		var nolink: Array = []
		var fb := 0
		var sum := 0
		for s in 12:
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
		print("tier %d mean %d all %s nolink %s fallback %d" % [tier, sum / 12, str(tot), str(nolink), fb])
	quit()
