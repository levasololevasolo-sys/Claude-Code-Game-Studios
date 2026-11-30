## Prints, per tier, over `seeds` seeds (GD-03 / LD-7 acceptance): the share of
## forks with three gates, rooms per level (min / mean / max), the fallback
## rate, the mean minimap icons of a fully explored level (every room visited,
## the lair seen, every breakable wall hit; lore and door icons need a run, so
## they are left out) and the longest run of `corr` rooms in a row.
## godot --headless --path . -s res://tests/integration/qa/fork_map_probe.gd -- seeds=200 [old_icons=1] [key=value ...]
## (key=value overrides a tuning "level" key, e.g. fork_three=0.1)
extends SceneTree

func _init() -> void:
	var tune: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	var arts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/artifacts.json"))
	var enc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/encounters.json"))
	var locs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/locations.json"))
	var n_seeds := 200
	var over := {}
	var old_only := false
	for a: String in OS.get_cmdline_user_args():
		var k := a.get_slice("=", 0)
		if k == "seeds":
			n_seeds = int(a.get_slice("=", 1))
		elif k == "old_icons":
			old_only = true
		else:
			over[k] = float(a.get_slice("=", 1))
	var all_f3 := 0
	var all_f := 0
	var all_fb := 0
	var all_n := 0
	var all_icons := 0
	for tier in range(1, 6):
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(tune), arts, tier), enc)
		for k: String in over:
			t[k] = over[k]
		var f3 := 0
		var fn := 0
		var fb := 0
		var rmin := 1000000
		var rmax := 0
		var rsum := 0
		var isum := 0
		var corr_max := 0
		var att := 0
		var t0 := Time.get_ticks_msec()
		var kinds := {}
		for s in n_seeds:
			var lv := LevelGen.build(LevelGen.level_seed(9000 + s, tier), tier, lib, t, { "elites_ok": tier >= 2, "knight": true })
			if bool(lv.get("fallback", false)):
				fb += 1
			att += int(lv.get("attempts", 1))
			var nr := (lv.rooms as Array).size()
			rmin = mini(rmin, nr)
			rmax = maxi(rmax, nr)
			rsum += nr
			for r: Dictionary in lv.rooms:
				kinds["#" + String(r.kind)] = int(kinds.get("#" + String(r.kind), 0)) + 1
			for f: Dictionary in lv.forks:
				fn += 1
				if (f.trails as Array).size() == 3:
					f3 += 1
			var map := LevelMap.new(lv)
			for i in nr:
				map.visit(i)
			map.see_lair()
			for i in (lv.walls as Array).size():
				map.hit_walls[i] = true
			var ics := map.icons()
			if old_only:  # the icon kinds before LD-7
				ics = ics.filter(func(ic: Dictionary) -> bool: return String(ic.kind) in ["fork", "shrine", "chest", "wall", "spring", "lair"])
			isum += ics.size()
			for ic: Dictionary in ics:
				kinds[String(ic.kind)] = int(kinds.get(String(ic.kind), 0)) + 1
			corr_max = maxi(corr_max, LevelGen.corr_run_max(lv))
		var kind_means := PackedStringArray()
		var ks: Array = kinds.keys()
		ks.sort()
		for k: String in ks:
			kind_means.append("%s %.1f" % [k, float(kinds[k]) / n_seeds])
		print("tier %d: forks3 %.1f%% (%d/%d) rooms %d/%.1f/%d fallback %.1f%% icons %.1f [%s] corr_run_max %d attempts %.2f ms/level %d" % [tier,
			100.0 * f3 / maxi(1, fn), f3, fn, rmin, float(rsum) / n_seeds, rmax, 100.0 * fb / n_seeds, float(isum) / n_seeds, ", ".join(kind_means), corr_max, float(att) / n_seeds, (Time.get_ticks_msec() - t0) / n_seeds])
		all_f3 += f3
		all_f += fn
		all_fb += fb
		all_n += n_seeds
		all_icons += isum
	print("ALL: forks3 %.1f%% fallback %.1f%% icons %.1f" % [100.0 * all_f3 / maxi(1, all_f), 100.0 * all_fb / maxi(1, all_n), float(all_icons) / maxi(1, all_n)])
	quit()
