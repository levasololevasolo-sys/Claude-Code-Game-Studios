## Room seams through every location (owner 2026-12-02: «впереди по факту не
## новая комната, а сплошной коридор, но камера там прыгает страшно»). For every
## tier (all five locations) and SEEDS levels, walks the hero through every side
## seam of the level (a socket between two rooms, both ways) and drops / climbs
## it through every top / bottom seam, driving CameraFollow with the bounds
## LevelFlow gives (passage rect + cam_room_margin, eased at bounds_rate).
## A seam "jumps" when the view centre moves more than JUMP px in one frame on
## top of the hero's own move (6 px a frame at run speed). The old code (no
## passages, bounds that snap) is run too: it must jump, or the probe tests
## nothing.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const SEEDS: int = 6
const JUMP: float = 30.0

func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

## {jumps, seams, worst, glued} over all tiers; `old` = the code before 2026-12-02.
func _run(old: bool) -> Dictionary:
	var tune := _json("res://assets/data/tuning.json")
	var vis := _json("res://assets/data/visuals.json")
	var locs := _json("res://assets/data/locations.json")
	var arts := _json("res://assets/data/artifacts.json")
	var enc := _json("res://assets/data/encounters.json")
	var lvt: Dictionary = tune.get("level", {})
	var kinds: Array = [] if old else lvt.get("passage_kinds", LevelMap.PASSAGE_KINDS)
	var cfg: Dictionary = (vis.get("camera", {}) as Dictionary).duplicate()
	if old:
		cfg["bounds_rate"] = 1.0e9  # ease_k = 1 and no cap: the bounds snap, as before
		cfg["bounds_speed"] = 0.0
	var view := Vector2(1920, 1080) / (float(tune.camera_zoom) * float(tune.get("camera_view_zoom", 1.0)))
	var speed := float(tune.get("run_speed", 360.0))
	var margin := float(lvt.get("cam_room_margin", 120))
	var out := { "jumps": 0, "seams": 0, "worst": 0.0, "glued": 0 }
	for tier in range(1, 6):
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(tune), arts, tier), enc)
		var jumps := 0
		var worst := 0.0
		for s in SEEDS:
			var lv := LevelGen.build(LevelGen.level_seed(9000 + s, tier), tier, lib, t, { "elites_ok": tier >= 2, "knight": true })
			var map := LevelMap.new(lv, kinds)
			var mw := float(lv.get("module_w", 16)) * 40.0
			var mh := float(lv.get("module_h", 9)) * 40.0
			for i in (lv.rooms as Array).size():
				if map.group_of(i) != i:
					out.glued += 1
			for e: Array in lv.edges:
				if String(e[3]) == "" or String(e[4]) == "":
					continue
				for dir in 2:
					var w := _walk(lv, map, int(e[dir]), String(e[3 + dir]), mw, mh, margin, cfg, view, speed)
					out.seams += 1
					worst = maxf(worst, w)
					if w > JUMP:
						jumps += 1
						if jumps <= 3:
							var ra: Dictionary = lv.rooms[int(e[dir])]
							var rb: Dictionary = lv.rooms[int(e[1 - dir])]
							print("[seams]   jump %.0f px: %s %dx%d @%d,%d -%s-> %s %dx%d @%d,%d" % [w, ra.kind, ra.w, ra.h, ra.x, ra.y, String(e[3 + dir]), rb.kind, rb.w, rb.h, rb.x, rb.y])
		print("[seams] %s tier %d: worst frame move %.0f px, jumps > %.0f px: %d" % ["old" if old else "new", tier, worst, JUMP, jumps])
		out.jumps += jumps
		out.worst = maxf(float(out.worst), worst)
	return out

func test_no_room_seam_jumps_the_view_in_any_location() -> void:
	var r := _run(false)
	print("[seams] new: %d seams, %d jumps, worst %.0f px, %d rooms glued into passages" % [r.seams, r.jumps, r.worst, r.glued])
	assert_int(int(r.seams)).is_greater(0)
	assert_int(int(r.glued)).is_greater(0)
	assert_int(int(r.jumps)).is_equal(0)

func test_old_snapping_bounds_jump_so_the_probe_sees_the_bug() -> void:
	var r := _run(true)
	print("[seams] old: %d seams, %d jumps, worst %.0f px" % [r.seams, r.jumps, r.worst])
	assert_int(int(r.jumps)).is_greater(0)

## Bounds LevelFlow gives the passage of room `i` (sky margin left out: it only
## lifts the top edge and is the same on both sides of a passage seam).
func _bounds(map: LevelMap, i: int, mw: float, mh: float, margin: float) -> Rect2:
	return LevelFlow.passage_rect(map.group_rect(i), mw, mh).grow_individual(margin, 0.0, margin, 0.0)

## Walks (side socket) or falls / climbs (top / bottom socket) from room `from`
## through its socket `sock` into the next room; returns the largest one-frame move of
## the view centre minus the hero's own move that frame.
func _walk(lv: Dictionary, map: LevelMap, from: int, sock: String, mw: float, mh: float, margin: float, cfg: Dictionary, view: Vector2, speed: float) -> float:
	var r: Dictionary = lv.rooms[from]
	var k := int(sock.substr(1))
	var mod := Vector2i(int(r.x), int(r.y) + k)
	match sock[0]:
		"R":
			mod = Vector2i(int(r.x) + int(r.w) - 1, int(r.y) + k)
		"T":
			mod = Vector2i(int(r.x) + k, int(r.y))
		"B":
			mod = Vector2i(int(r.x) + k, int(r.y) + int(r.h) - 1)
	var floor_y := (mod.y + 1) * mh - 40.0
	var mid_x := (mod.x + 0.5) * mw
	var start: Vector2
	var vel: Vector2
	var face := 1
	match sock[0]:
		"R":
			start = Vector2((mod.x + 1) * mw - 400.0, floor_y)
			vel = Vector2(speed, 0)
		"L":
			start = Vector2(mod.x * mw + 400.0, floor_y)
			vel = Vector2(-speed, 0)
			face = -1
		"B":
			start = Vector2(mid_x, (mod.y + 1) * mh - 200.0)
			vel = Vector2(0, 900.0)
		_:
			start = Vector2(mid_x, mod.y * mh + 300.0)
			vel = Vector2(0, -500.0)
	var cam := CameraFollow.new(cfg)
	var cur := -2
	var hero := start
	var prev := Vector2.INF
	var worst := 0.0
	# 1.5 s settle in the first room, then across the seam and 250 px on (less
	# than a module, so the hero stays in the next room).
	var settle := int(1.5 / DT)
	var seam := Vector2((mod.x + 1) * mw if sock[0] == "R" else mod.x * mw, (mod.y + 1) * mh if sock[0] == "B" else mod.y * mh)
	var dist := absf(seam.x - start.x) if sock[0] == "R" or sock[0] == "L" else absf(seam.y - start.y)
	var steps := settle + int((dist + 250.0) / vel.length() / DT)
	for f in steps:
		var moving := f >= settle
		if moving:
			hero += vel * DT
		var mi := Vector2i(floori(hero.x / mw), floori((hero.y - 20.0) / mh))
		var ri := LevelGen.room_at_module(lv, mi)
		if ri >= 0 and ri != cur:
			var first := cur == -2
			cur = ri
			cam.dead_k = 0.5 if String((lv.rooms[ri] as Dictionary).kind) == "shaft" else 1.0
			cam.bounds = _bounds(map, ri, mw, mh, margin)
			if first:
				cam.live = cam.bounds
		var c := cam.step(hero, vel if moving else Vector2.ZERO, face, view, DT)
		if prev != Vector2.INF and moving:
			var dh := (vel * DT).length()
			worst = maxf(worst, maxf(0.0, (c - prev).length() - dh))
		prev = c
	return worst
