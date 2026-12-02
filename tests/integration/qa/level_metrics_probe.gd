## LR-8 (level review 2026-11-30): level metrics over many seeds per tier, the
## acceptance numbers of design/gdd/level-structure.md §3.10: fallbacks, rooms
## and links, depth band shares, rooms under the sky, solid share (level and
## per band), template repeats, distinct shrines, transitions, landmarks,
## enemies per fight room (packs + spot marks), elevated share, entry gaps.
## Prints one block per tier and "VIOLATION ..." lines for broken hard rules.
## godot --headless --path . res://tests/integration/qa/level_metrics_probe.tscn -- seeds=200
extends Node

## Runs as a scene (not -s) so the Tune autoload, which LevelGen needs, is loaded.
func _ready() -> void:
	var tune: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	var arts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/artifacts.json"))
	var enc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/encounters.json"))
	var locs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/locations.json"))
	var seeds := 40
	var dump := ""  # dump=<dir>: writes the first seed's level of each tier as JSON (grid, rooms)
	var tiers: Array = [1, 2, 3, 4, 5]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("seeds="):
			seeds = int(a.get_slice("=", 1))
		elif a.begins_with("dump="):
			dump = a.get_slice("=", 1)
		elif a.begins_with("tiers="):
			tiers = Array(a.get_slice("=", 1).split(",")).map(func(x: String) -> int: return int(x))
	for tier: int in tiers:
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(tune), arts, tier), enc)
		var tf := LevelGen.for_tier(t, tier)
		var acc := {}
		var viol := {}
		for s in seeds:
			var lv := LevelGen.build(LevelGen.level_seed(9000 + s, tier), tier, lib, t, { "elites_ok": true })
			_measure(lv, tf, acc, viol)
			if dump != "" and s < 3:
				DirAccess.make_dir_recursive_absolute(dump)
				var f := FileAccess.open("%s/t%d_s%d.json" % [dump, tier, s], FileAccess.WRITE)
				f.store_string(JSON.stringify({ "grid": Array(lv.grid), "rooms": lv.rooms, "module_w": lv.module_w, "module_h": lv.module_h, "marks": lv.marks }))
				f.close()
		print("== tier %d (%s), %d seeds" % [tier, String((locs[str(tier)] as Dictionary).get("lib", "")), seeds])
		for k: String in acc:
			var v: Array = acc[k]
			v.sort()
			var sum := 0.0
			for x: float in v:
				sum += x
			print("  %-26s mean %7.2f  min %6.2f  max %6.2f" % [k, sum / v.size(), v[0], v[-1]])
		for k: String in viol:
			print("  VIOLATION %s: %d" % [k, int(viol[k])])
	CheckExit.quit(self)

func _add(acc: Dictionary, k: String, v: float) -> void:
	if not acc.has(k):
		acc[k] = []
	(acc[k] as Array).append(v)

func _bad(viol: Dictionary, k: String) -> void:
	viol[k] = int(viol.get(k, 0)) + 1

func _measure(lv: Dictionary, t: Dictionary, acc: Dictionary, viol: Dictionary) -> void:
	if bool(lv.get("fallback", false)):
		_bad(viol, "fallback level")
	var rooms: Array = lv.rooms
	var mw := int(lv.module_w)
	var mh := int(lv.module_h)
	var grid: PackedStringArray = lv.grid
	_add(acc, "rooms", rooms.size())
	var links := 0
	var groups := {}
	var bands := [0, 0, 0]
	var sky := 0
	var band0 := 0
	var trans := 0
	var landmarks := 0
	var count := {}
	var altars := {}
	for r: Dictionary in rooms:
		var k := String(r.kind)
		if k == "link":
			links += 1
			groups[int(r.get("link_group", int(r.i)))] = true
			continue
		bands[int(r.band)] += 1
		if int(r.band) == 0:
			band0 += 1
			if bool(r.get("sky", false)):
				sky += 1
		elif bool(r.get("sky", false)):
			_bad(viol, "sky room below the surface row")
		if k == "transition":
			trans += 1
		if bool(r.get("landmark", false)):
			landmarks += 1
		var base := String(r.id).trim_suffix("~m")
		count[base] = int(count.get(base, 0)) + 1
		if k == "altar":
			altars[base] = true
		# LR-2: no ceiling over a room under the sky.
		if bool(r.get("sky", false)):
			var y0 := int(r.y) * mh
			var x0 := int(r.x) * mw
			var w := int(r.w) * mw
			for x in range(x0 + w / 10, x0 + w - w / 10):
				if grid[y0][x] == "#":
					_bad(viol, "ceiling over a sky room")
					break
	var nonlink := rooms.size() - links
	_add(acc, "link modules", links)
	_add(acc, "link passages", groups.size())
	_add(acc, "band0 share", float(bands[0]) / nonlink)
	_add(acc, "band1 share", float(bands[1]) / nonlink)
	_add(acc, "band2 share", float(bands[2]) / nonlink)
	_add(acc, "sky rooms", sky)
	_add(acc, "band0 under sky share", float(sky) / maxi(1, band0))
	_add(acc, "transitions", trans)
	# LR-7: down from a sky room only through a transition (a transition room,
	# or a room tagged so: the open fork whose holes lead down); transitions differ.
	var tr_ids := {}
	for r: Dictionary in rooms:
		if String(r.kind) == "transition":
			tr_ids[String(r.id).trim_suffix("~m")] = true
	_add(acc, "distinct transitions", tr_ids.size())
	if trans >= 2 and tr_ids.size() < trans:
		_bad(viol, "two same transitions")
	for e: Array in lv.get("edges", []):
		var ra: Dictionary = rooms[int(e[0])]
		var rb: Dictionary = rooms[int(e[1])]
		if bool(ra.get("sky", false)) and not bool(rb.get("sky", false)) and int(rb.y) > int(ra.y) \
				and String(rb.kind) != "transition" and String(ra.kind) != "transition" \
				and not "transition" in (ra.get("tags", []) as Array):
			_bad(viol, "surface drop not via a transition (%s -> %s)" % [String(ra.kind), String(rb.kind)])
	_add(acc, "landmarks", landmarks)
	_add(acc, "distinct shrines", altars.size())
	var worst := 0
	for b: String in count:
		worst = maxi(worst, int(count[b]))
	_add(acc, "max repeats of a template", worst)
	# Solid share: whole level and inside the rooms of each band.
	var solid := 0
	for row: String in grid:
		solid += row.count("#")
	_add(acc, "solid share level", float(solid) / (grid.size() * grid[0].length()))
	var bs := [0, 0, 0]
	var bt := [0, 0, 0]
	for r: Dictionary in rooms:
		if String(r.kind) == "link":
			continue
		for y in range(int(r.y) * mh, (int(r.y) + int(r.h)) * mh):
			var line := grid[y].substr(int(r.x) * mw, int(r.w) * mw)
			bs[int(r.band)] += line.count("#")
			bt[int(r.band)] += line.length()
	for b in 3:
		if bt[b] > 0:
			_add(acc, "solid share band%d" % b, float(bs[b]) / bt[b])
	# Enemies per fight room: pack sizes plus spot marks (F flyer ~0.6, e, N, A, m).
	var per := {}
	var elev := 0.0
	var all := 0.0
	# LR-10: lone marks are packs with a "spot" now; marks add only what no pack holds.
	var spots_in_packs := false
	for p: Dictionary in lv.get("packs", []):
		per[int(p.room)] = float(per.get(int(p.room), 0.0)) + float(p.size)
		all += float(p.size)
		if String(p.get("spot", "")) != "":
			spots_in_packs = true
		if String(p.get("spot", "")) in ["e", "N"]:
			elev += float(p.size)
	for m: Dictionary in lv.marks:
		var ch := String(m.ch)
		var w := 0.0
		match ch:
			"F":
				w = float(t.get("flyer_chance", 0.6))
			"e", "N", "A", "m":
				w = 0.0 if spots_in_packs else 1.0
				if spots_in_packs:
					var rk0 := String((rooms[int(m.room)] as Dictionary).kind)
					if rk0 in ["entry", "fork", "altar", "junction", "lairgate", "nook", "secret", "link"]:
						_bad(viol, "enemy mark %s in a %s" % [ch, rk0])
		if w <= 0.0:
			continue
		var rk := String((rooms[int(m.room)] as Dictionary).kind)
		if rk in ["entry", "fork", "altar", "junction", "lairgate", "nook", "secret", "link"]:
			if ch != "F":
				_bad(viol, "enemy mark %s in a %s" % [ch, rk])
			continue
		per[int(m.room)] = float(per.get(int(m.room), 0.0)) + w
		all += w
		if ch in ["F", "e", "N"]:
			elev += w
	var fights: Array = []
	for ri: int in per:
		if float(per[ri]) >= 1.0:
			fights.append(float(per[ri]))
	fights.sort()
	_add(acc, "fight rooms", fights.size())
	_add(acc, "enemies a level", all)
	if not fights.is_empty():
		var s := 0.0
		var small := 0
		var big := 0
		for f: float in fights:
			s += f
			small += 1 if f <= 2.5 else 0
			big += 1 if f >= 7.0 else 0
		_add(acc, "mean per fight room", s / fights.size())
		_add(acc, "share fights of 1-2", float(small) / fights.size())
		_add(acc, "fights of 7+", big)
	_add(acc, "elevated share", elev / maxf(1.0, all))
	# Gap from a room's entry socket to its nearest enemy mark (cells, floor distance).
	var gaps: Array = []
	var spawn_pts: Array = []
	for p: Dictionary in lv.get("packs", []):
		spawn_pts.append({ "room": p.room, "c": p.c, "ch": "E" })
	if spawn_pts.is_empty():
		spawn_pts = lv.marks
	for m: Dictionary in spawn_pts:
		if not String(m.ch) in ["E", "e", "N", "A", "m"]:
			continue
		var r: Dictionary = rooms[int(m.room)]
		var en := String(r.get("entry", ""))
		if en == "" or not en[0] in ["L", "R"]:
			continue
		var ex := int(r.x) * mw if en[0] == "L" else (int(r.x) + int(r.w)) * mw - 1
		var c: Vector2i = m.c
		var dy := (int(r.y) + int(en.substr(1))) * int(lv.module_h) + 7
		if absi(c.y - dy) > 4:
			continue  # another floor than the door's: the hero does not walk into it
		var g := absi(c.x - ex)
		gaps.append(g)
		if g < int(t.get("entry_gap", 8)):
			_bad(viol, "enemy closer than entry_gap_cells to the entry")
	if not gaps.is_empty():
		gaps.sort()
		_add(acc, "min entry gap", gaps[0])
