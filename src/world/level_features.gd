## The world-side features of a level (redesign plan
## /mnt/project-files/last-lumen/redesign-9/redesign-plan.md У-8 приметы,
## У-13 мутаторы заготовок и диковины, У-10 секреты в три уровня, А-10 событие
## биома). Added by World.start_level once the level is built: rolls the omen
## (Omens), the room mutators, curios, secret hints and the заклятый клад
## (RoomMutators), runs the biome event (BiomeEventRules) and draws all of it
## procedurally in the ink look. Data: omens.json, mutators.json,
## biome_events.json. The layout is never changed: a flooded room only turns
## floor-row cells of the LevelRoom grid into bog water `~`.
class_name LevelFeatures
extends Node2D

const INK: Color = Color("#0e0a08")
const MOON: Color = Color("#8a90c8")

var world: World
var lr: LevelRoom
var level: Dictionary = {}
var tier: int = 1
var lseed: int = 0
var omen: Dictionary = {}
## room index -> mutator id.
var muts: Dictionary = {}
var curios: Array = []
var hints: Array = []
var cursed: int = -1
var secrets_found: int = 0
var secrets_total: int = 0
var event: Dictionary = {}
var ev_state: Dictionary = {}
var overlay: FeaturesOverlay
var mtbl: Dictionary = {}

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _t: float = 0.0
## Falling things: {x, y, floor, warn, dmg, r, kind}.
var _falls: Array = []
var _fall_cd: float = 0.0
var _drop_cd: float = 0.0
var _hp_scan: float = 0.0
## Static art per room (flood runs, vines, rubble, webs) built once.
var _art: Array = []

## Adds the features of `level` to `w` (call at the end of World.start_level).
static func attach(w: World, p_level: Dictionary, p_lr: LevelRoom, p_seed: int) -> LevelFeatures:
	var f := LevelFeatures.new()
	f.world = w
	f.lr = p_lr
	f.level = p_level
	f.tier = w.tier
	f.lseed = int(p_level.get("seed", p_seed))
	w.add_child(f)
	# The level room is freed when the world leaves the level (the base, the
	# next location); the features go with it (a freed lr crashed the base check).
	p_lr.tree_exiting.connect(f.queue_free)
	f.setup()
	return f

## Rolls everything and spawns the props. Public for the check drivers.
func setup() -> void:
	z_index = 1
	_rng.seed = lseed * 3 + 1
	omen = Omens.pick(Tune.table(Omens.TABLE), lseed, tier)
	var hc := HudReveal.live()
	if not HudReveal.omen(HudReveal.staged(), HudReveal.runs(), hc):
		omen = {}  # UX-2: no omen in the first run
	mtbl = Tune.table(RoomMutators.TABLE)
	muts = RoomMutators.assign(level, mtbl, lseed, tier, omen, _allow())
	curios = RoomMutators.curios(level, mtbl, lseed, omen)
	hints = RoomMutators.hints(level, mtbl, lseed, omen)
	cursed = RoomMutators.cursed_chest(level, mtbl, lseed, omen)
	secrets_total = RoomMutators.secret_total(level, cursed)
	event = BiomeEventRules.row(Tune.table(BiomeEventRules.TABLE), int(RunRoute.key(tier)))  # the route's location (LD-4)
	ev_state = BiomeEventRules.start(event, Omens.num(omen, "event_mult", 1.0), _rng.randf())
	_build_art()
	_spawn()
	overlay = FeaturesOverlay.new()
	overlay.features = self
	var layer := CanvasLayer.new()
	layer.layer = 14
	layer.add_to_group("hud_extra")
	layer.add_child(overlay)
	add_child(layer)
	if HudReveal.omen(HudReveal.staged(), HudReveal.runs(), hc):
		overlay.show_banner(float(hc.omen_line_s))  # UX-2: one line, then the moon icon

## Template base id -> allowed mutator ids, from the raw template files.
func _allow() -> Dictionary:
	var out := {}
	var lib := String(RunRoute.row(tier).get("lib", "swamp"))
	var path := LevelGen.LIB_PATH % lib
	if not FileAccess.file_exists(path):
		return out
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if raw is Dictionary:
		for tp: Dictionary in (raw as Dictionary).get("templates", []):
			if tp.has("mutators"):
				out[String(tp.id)] = tp.mutators
	return out

func _mut(id: String) -> Dictionary:
	return (mtbl.get("mutators", {}) as Dictionary).get(id, {})

func _build_art() -> void:
	var cell := lr.cell
	for ri: int in muts:
		var id := String(muts[ri])
		var rc := lr.room_rect(ri)
		var item := { "room": ri, "id": id, "rc": rc, "runs": [], "pts": [] }
		match id:
			"flooded":
				var cells := RoomMutators.flood_cells(level, ri, int(_mut(id).get("min_run_cells", 4)))
				for c: Vector2i in cells:
					var row := lr.grid[c.y]
					lr.grid[c.y] = row.substr(0, c.x) + "~" + row.substr(c.x + 1)
				item.runs = _runs(cells)
			"overgrown", "collapse":
				# no bush or tuft over a chest (owner bug 2026-12-08)
				var fl := RoomMutators.floor_cells(level, ri).filter(func(c: Vector2i) -> bool: return not RoomMutators.near_chest(level, c))
				var n := int(_mut(id).get("vines", 7)) if id == "overgrown" else 6
				for k in n:
					var x := _rng.randf_range(rc.position.x + cell * 2, rc.end.x - cell * 2)
					var top := _ceiling_at(x, rc)
					var vl := _rng.randf_range(0.4, 1.0)
					# Bug 16 (location bugs 2026-12-08): no vine hangs from the open
					# sky of a room without a rock ceiling over that column.
					if lr.solid(Vector2i(int(x / cell), int(top / cell) - 1)):
						(item.pts as Array).append(Vector3(x, top, vl))
				var floor_pts: Array = []
				for k in mini(8, fl.size()):
					floor_pts.append(fl[_rng.randi_range(0, fl.size() - 1)])
				item["floor"] = floor_pts
		_art.append(item)

## Runs of consecutive cells (same row) as [Vector2i first, Vector2i last].
func _runs(cells: Array[Vector2i]) -> Array:
	var out: Array = []
	for c: Vector2i in cells:
		if not out.is_empty() and (out[-1] as Array)[1] + Vector2i(1, 0) == c:
			(out[-1] as Array)[1] = c
		else:
			out.append([c, c])
	return out

## True when the hero at `p` (room `ri`) is out of the wind and snow of a
## biome event: inside an izba, or in an underground room (bug 17, location
## bugs 2026-12-08: the blizzard pushed the hero inside a house).
func sheltered(p: Vector2, ri: int) -> bool:
	if ri >= 0 and int((level.rooms[ri] as Dictionary).get("band", 0)) > 0:
		return true
	for n in get_tree().get_nodes_in_group(&"izba_house"):
		var iz := n as IzbaHouse
		if iz and iz.is_inside(p):
			return true
	return false

## World y of the ceiling over x inside room rect `rc` (first solid cell above
## the room's middle, scanning up).
func _ceiling_at(x: float, rc: Rect2) -> float:
	var cx := int(x / lr.cell)
	var y := int(rc.get_center().y / lr.cell)
	while y > int(rc.position.y / lr.cell) and not lr.solid(Vector2i(cx, y - 1)):
		y -= 1
	return y * lr.cell

## Replaces the rolled mutators with `m` (room -> id; check drivers): rebuilds
## the art and grows the bushes of the new overgrown rooms.
func force_mutators(m: Dictionary) -> void:
	muts = m
	_art.clear()
	_build_art()
	_spawn_bushes()

## Makes chest `i` of level.chests the заклятый клад (check drivers).
func force_cursed(i: int) -> void:
	if cursed >= 0 or i < 0:
		return
	cursed = i
	secrets_total = RoomMutators.secret_total(level, cursed)
	_spawn_cursed()

func _spawn() -> void:
	_spawn_bushes()
	for cu: Dictionary in curios:
		var cp := CurioProp.new()
		cp.world = world
		cp.row = RoomMutators.curio_row(mtbl, String(cu.id))
		cp.position = lr.cell_floor(cu.c)
		cp.add_to_group(World.LEVEL_SCOPED)
		world.add_child(cp)
	# Secrets: connect the pockets and seals, swap in the заклятый клад.
	for ch in world.get_children():
		if ch is BreakableWall:
			(ch as BreakableWall).broke.connect(func(_w: BreakableWall) -> void: _found())
		elif ch is Seal:
			(ch as Seal).opened.connect(func(_s: Seal) -> void: _found())
	_spawn_cursed()

func _spawn_cursed() -> void:
	if cursed < 0:
		return
	var at := lr.cell_floor((level.chests[cursed] as Dictionary).c)
	at.y = Chest.floor_y(at, lr)  # where World set the chest of that row (IzbaHouse.clear_spot may have moved it ≤ chest_clear in x)
	var house: IzbaHouse = null
	for ch in world.get_children():
		if ch is Chest and not ch is CursedChest and absf((ch as Chest).position.x - at.x) <= lr.cell * 5.0 and absf((ch as Chest).position.y - at.y) < 1.0:
			at = (ch as Chest).position
			house = (ch as Chest).house
			ch.queue_free()
	var cc := CursedChest.new()
	cc.world = world
	cc.cfg = mtbl.get("secrets", {})
	cc.vow = RoomMutators.vow(mtbl, lseed)
	cc.position = at
	cc.house = house
	world.add_child(cc)
	cc.opened.connect(func(_c: Chest) -> void: _found())

func _spawn_bushes() -> void:
	for art: Dictionary in _art:
		if String(art.id) != "overgrown":
			continue
		var fl: Array = art.get("floor", [])
		for k in mini(int(_mut("overgrown").get("bushes", 2)), fl.size()):
			var b := BerryBush.new()
			b.world = world
			b.heal_pct = float(_mut("overgrown").get("heal_pct", 0.08))
			b.rng = RandomNumberGenerator.new()
			b.position = lr.cell_floor(fl[k])
			world.add_child(b)

func _found() -> void:
	secrets_found += 1
	if overlay:
		overlay.show_counter(float((mtbl.get("secrets", {}) as Dictionary).get("counter_show", 3.5)))

## Mutator id of the room the hero stands in ("" when none).
func hero_mut() -> String:
	var p := world.player
	if p == null or not is_instance_valid(p) or lr == null or not is_instance_valid(lr):
		return ""
	return String(muts.get(lr.room_at(p.position - Vector2(0, 20)), ""))

func _physics_process(dt: float) -> void:
	_t += dt
	if lr == null or not is_instance_valid(lr):
		return
	var p := world.player
	if p == null or not is_instance_valid(p):
		return
	BiomeEventRules.step(event, ev_state, dt, _rng.randf())
	var ri := lr.room_at(p.position - Vector2(0, 20))
	var mut := String(muts.get(ri, ""))
	_tick_navi(mut)
	_tick_omen_hp(dt)
	if mut == "collapse" and not p.dead:
		_fall_cd -= dt
		if _fall_cd <= 0.0:
			var m := _mut("collapse")
			var iv: Array = m.get("interval", [2.6, 4.2])
			_fall_cd = _rng.randf_range(float(iv[0]), float(iv[1]))
			_add_fall(p, ri, m, "stone")
	var ev_on := String(ev_state.get("state", "")) == BiomeEventRules.ACTIVE
	if ev_on and bool(event.get("drops", false)) and not p.dead and ri >= 0:
		_drop_cd -= dt
		if _drop_cd <= 0.0:
			_drop_cd = float(event.get("drop_every", 0.6))
			_add_fall(p, ri, { "near_x": event.get("near_x", 400), "warn": float(event.get("drop_warn", 0.5)), "dmg": event.get("drop_dmg", 6), "radius": event.get("drop_r", 22), "fall_speed": 1100 }, "fire")
	if ev_on and float(event.get("push_x", 0.0)) != 0.0 and not p.dead and not p.scripted and not sheltered(p.position, ri):
		var dx := float(event.push_x) * dt * BiomeEventRules.strength(event, ev_state)
		if not p.test_move(p.global_transform, Vector2(dx, 0)):
			p.position.x += dx
	_tick_falls(dt, p)
	queue_redraw()

## Навь of the room for the ward (owner 2026-11-30: no darkness, the old
## dark_add of omens, events, the dark path and the `dark` mutator now thin the
## amulet's ward instead): sets world.ward.navi; the omen light_base_mult.
func _tick_navi(mut_id: String) -> void:
	var wd := world.ward
	if wd == null:
		return
	var add := Omens.num(omen, "dark_add", 0.0) + float(event.get("dark_add", 0.0)) * BiomeEventRules.strength(event, ev_state)
	# GD-05: the dark path and the room's own `dark` mutator never stack (the
	# larger counts); a room without the mutator (or no such mutator) adds 0.
	var mut_add := float(_mut("dark").get("dark_add", 0.18)) if mut_id == "dark" else 0.0
	var path := String(world.director.run.path) if world.director and world.director.run else ""
	add += RoutePaths.room_dark_add(path, mut_add, Tune.data)
	# Новолуние (CD-1): the omen scales the hero light_base, so the ward too.
	if world.player and world.player.amulet:
		world.player.amulet.omen_light = Omens.num(omen, "light_base_mult", 1.0)
	wd.navi = maxf(0.0, add)

## Omen enemy_hp on every enemy once (encounter waves arrive later).
func _tick_omen_hp(dt: float) -> void:
	var m := Omens.num(omen, "enemy_hp", 1.0)
	if is_equal_approx(m, 1.0):
		return
	_hp_scan -= dt
	if _hp_scan > 0.0:
		return
	_hp_scan = 0.5
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e and not e.prop and not e.boss and not e.has_meta(&"omen_hp"):
			e.set_meta(&"omen_hp", true)
			e.max_hp *= m
			e.hp *= m

func _add_fall(p: Player, ri: int, m: Dictionary, kind: String) -> void:
	var rc := lr.room_rect(ri) if ri >= 0 else Rect2(p.position - Vector2(400, 400), Vector2(800, 800))
	var nx := float(m.get("near_x", 260))
	var x := clampf(p.position.x + _rng.randf_range(-nx, nx), rc.position.x + lr.cell * 1.5, rc.end.x - lr.cell * 1.5)
	var top := _ceiling_at(x, rc)
	var fy := lr.floor_below(Vector2(x, top + lr.cell))
	_falls.append({ "x": x, "y": top, "top": top, "floor": fy, "warn": float(m.get("warn", 0.8)), "dmg": float(m.get("dmg", 8)),
		"r": float(m.get("radius", 30)), "v": float(m.get("fall_speed", 900)), "kind": kind })

func _tick_falls(dt: float, p: Player) -> void:
	var keep: Array = []
	for f: Dictionary in _falls:
		if float(f.warn) > 0.0:
			f.warn = float(f.warn) - dt
			keep.append(f)
			continue
		f.y = float(f.y) + float(f.v) * dt
		if float(f.y) < float(f.floor):
			keep.append(f)
			continue
		# Landed: hurts the hero and enemies under it.
		var hit := Hit.make(Hit.Kind.SLAM, float(f.dmg), float(f.x), 120.0)
		if absf(p.position.x - float(f.x)) < float(f.r) + 14.0 and absf(p.position.y - float(f.floor)) < 90.0:
			p.hurt(hit)
		for n in get_tree().get_nodes_in_group("enemies"):
			var e := n as Enemy
			if e and not e.prop and not e.dead and absf(e.position.x - float(f.x)) < float(f.r) + e.w * 0.5 and absf(e.position.y - float(f.floor)) < 90.0:
				e.hurt(Hit.make(Hit.Kind.SLAM, float(f.dmg), float(f.x), 80.0))
		world.add_shake(2.0 if String(f.kind) == "stone" else 1.0)
	_falls = keep

# ---------------------------------------------------------------- art

## Margin around the screen for the per-frame art cull, world px.
const VIEW_PAD: float = 400.0
## Painted rubble of a collapse: assets/art/props/rubble_<n>.webp (n = 0..),
## drawn RUBBLE_W px wide; the procedural pile stays while there is none.
const RUBBLE_PATH: String = "res://assets/art/props/rubble_%d.webp"
const RUBBLE_W: float = 96.0
## The painted сорока of the secret-wall hint: one row of SOROKA_N frames of
## SOROKA_PX px, facing right, feet on the frame's bottom edge; drawn
## SOROKA_W px wide. The drawn bird stays while the sheet is missing.
const SOROKA_PATH: String = "res://assets/art/critters/soroka_sheet.png"
const SOROKA_N: int = 6
const SOROKA_W: float = 84.0
## Frame order of her loop at SOROKA_FPS: stand and flick the tail, peck,
## look up and chatter, a little hop.
const SOROKA_LOOP: Array[int] = [0, 1, 0, 1, 0, 2, 2, 0, 3, 3, 3, 0, 1, 0, 4, 5, 5, 4, 0]
const SOROKA_FPS: float = 6.0
static var _soroka: Texture2D
static var _soroka_tried: bool = false
static var _rubbles: Array = []
static var _rubbles_read: bool = false

## One of the painted rubble piles for floor cell `c`, or null.
static func _rubble(c: Vector2i) -> Texture2D:
	if not _rubbles_read:
		_rubbles_read = true
		var n := 0
		while ResourceLoader.exists(RUBBLE_PATH % n):
			_rubbles.append(load(RUBBLE_PATH % n))
			n += 1
	if _rubbles.is_empty():
		return null
	return _rubbles[absi(c.x * 7 + c.y * 13) % _rubbles.size()]

func _draw() -> void:
	var cell := lr.cell
	# 180 FPS work: the whole level's mutator art was drawn every frame (and the
	# overgrown vines scanned for their floor each time); only what is near
	# the screen is drawn now, and the vine floors are found once.
	_view = ViewCull.view_rect(self, VIEW_PAD)
	for art: Dictionary in _art:
		match String(art.id):
			"flooded":
				var hh := cell * float(_mut("flooded").get("water_h", 0.9))
				for r: Array in art.runs:
					var a: Vector2i = r[0]
					var b: Vector2i = r[1]
					var y := (a.y + 1) * cell
					var rect := Rect2(a.x * cell, y - hh, (b.x - a.x + 1) * cell, hh)
					if not _view.intersects(rect):
						continue
					var wt := PieceArt.tex("water_surface", PROPS_DIR)
					if wt != null:
						# the painted water strip, tiled and drifting slowly
						var wsz := PieceArt.size_of(wt)
						var sc := rect.size.y / wsz.y
						var tw := wsz.x * sc
						var off := fmod(_t * 10.0, tw)
						var wx := rect.position.x - off
						while wx < rect.end.x:
							var x0 := maxf(wx, rect.position.x)
							var x1 := minf(wx + tw, rect.end.x)
							var u0 := (x0 - wx) / tw * wt.get_width()
							var u1 := (x1 - wx) / tw * wt.get_width()
							draw_texture_rect_region(wt, Rect2(x0, rect.position.y - 4.0, x1 - x0, rect.size.y + 4.0), Rect2(u0, 0, u1 - u0, wt.get_height()))
							wx += tw
						continue
					PaintFx.rect(self, rect, Color(0.16, 0.24, 0.42, 0.62))
					var wave := PackedVector2Array()
					var x := rect.position.x
					while x <= rect.end.x:
						wave.append(Vector2(x, rect.position.y + sin(x * 0.05 + _t * 2.0) * 3.0))
						x += 12.0
					PaintFx.polyline(self, wave, INK, 4.0)
					PaintFx.polyline(self, wave, Color("#9fb8ff", 0.8), 1.5)
					for k in int(rect.size.x / 90.0):
						var gx := rect.position.x + 40.0 + k * 90.0 + fmod(_t * 14.0, 30.0)
						PaintFx.line(self, Vector2(gx, rect.position.y + 12), Vector2(gx + 22, rect.position.y + 12), Color("#c8d4ff", 0.35), 2.0)
			"overgrown":
				if not art.has("fy"):
					var fys: PackedFloat32Array = []
					for v: Vector3 in art.pts:
						fys.append(lr.floor_below(Vector2(v.x, v.y + cell)))
					art["fy"] = fys
				for vi in (art.pts as Array).size():
					var v: Vector3 = art.pts[vi]
					var fy: float = art.fy[vi]
					if not _view.intersects(Rect2(v.x - 40.0, v.y, 80.0, maxf(fy - v.y, cell * 2.0))):
						continue
					var vl := maxf(cell * 2.0, (fy - v.y) * (0.35 + v.z * 0.4))
					var vt := _prop_pick("vine", int(v.x))
					if vt != null:
						# the painted liana hangs from the ceiling and sways
						var vw := vt.get_width() * PieceArt.PX
						draw_set_transform(Vector2(v.x, v.y), sin(_t * 1.3 + v.x) * 0.06, Vector2.ONE)
						var vr := Rect2(-vw * 0.5, 0.0, vw, vl)
						if int(v.x) % 2 == 1:
							vr = Rect2(vw * 0.5, 0.0, -vw, vl)
						var src_h := minf(vt.get_height(), vl / PieceArt.PX)
						draw_texture_rect_region(vt, vr, Rect2(0, vt.get_height() - src_h, vt.get_width(), src_h))
						draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
						continue
					var pts := PackedVector2Array()
					for k in 9:
						var s := float(k) / 8.0
						pts.append(Vector2(v.x + sin(s * 5.0 + _t * 1.3 + v.x) * 8.0 * s, v.y + s * vl))
					PaintFx.polyline(self, pts, INK, 8.0)
					PaintFx.polyline(self, pts, Color("#3f5a2e"), 4.5)
					PaintFx.polyline(self, pts, Color("#6f8f45", 0.6), 1.5)
					# leaves: pointed blades on both sides, a curl at the tip
					for k in 7:
						var q: Vector2 = pts[1 + k]
						var side := 1.0 if k % 2 == 0 else -1.0
						var ln := 9.0 + 3.0 * float((k * 7 + int(v.x)) % 3)
						var tip := q + Vector2(side * ln, -ln * 0.45)
						var mid := (q + tip) * 0.5
						var nrm := Vector2(-(tip - q).y, (tip - q).x).normalized() * 3.2
						var leaf := PackedVector2Array([q, mid + nrm, tip, mid - nrm])
						PaintFx.colored_polygon(self, leaf, Color("#4d7a35") if k % 3 else Color("#6a9a42"))
						PaintFx.polyline(self, leaf + PackedVector2Array([q]), INK, 1.6)
					var end: Vector2 = pts[pts.size() - 1]
					PaintFx.arc(self, end + Vector2(4, 0), 4.0, PI, TAU + PI * 0.5, 8, INK, 2.5)
				for c: Vector2i in art.get("floor", []):
					var base := lr.cell_floor(c)
					if not _view.has_point(base):
						continue
					var gt := _prop_pick("grass_tuft", c.x * 7 + c.y * 3)
					if gt != null:
						PieceArt.draw_foot(self, gt, base + Vector2(0, 3), (c.x + c.y) % 2 == 1)
						continue
					for k in 4:
						var tip := base + Vector2(-12 + k * 8, -18 - (k % 2) * 10)
						PaintFx.line(self, base + Vector2(-8 + k * 5, 0), tip, INK, 4.0)
						PaintFx.line(self, base + Vector2(-8 + k * 5, 0), tip, Color("#4d7a52"), 2.0)
			"collapse":
				for c: Vector2i in art.get("floor", []):
					var base2 := lr.cell_floor(c)
					if not _view.has_point(base2):
						continue
					var rub := _rubble(c)
					if rub != null:
						var rw := RUBBLE_W
						var rh := rw * rub.get_height() / float(rub.get_width())
						draw_texture_rect(rub, Rect2(base2 + Vector2(-rw * 0.5, -rh + 4.0), Vector2(rw, rh)), false)
						continue
					# a heap of broken, angular stones with dust at its foot
					var seed := absi(c.x * 31 + c.y * 17)
					var stones := [Vector3(-24, -9, 12), Vector3(20, -8, 11), Vector3(-4, -12, 14), Vector3(-12, -26, 10), Vector3(10, -27, 9), Vector3(0, -38, 7)]
					PaintFx.colored_polygon(self, PackedVector2Array([base2 + Vector2(-42, 0), base2 + Vector2(-20, -6), base2 + Vector2(22, -6), base2 + Vector2(42, 0)]), Color("#2a2622"))
					for j in stones.size():
						var st: Vector3 = stones[j]
						var sc := base2 + Vector2(st.x, st.y)
						var rock := PackedVector2Array()
						for q in 6:
							var a := TAU * q / 6.0 + float((seed + j * 13) % 7) * 0.3
							var rr := st.z * (0.75 + 0.25 * float((seed + j * 5 + q * 3) % 5) / 4.0)
							rock.append(sc + Vector2(cos(a) * rr * 1.2, sin(a) * rr * 0.85))
						PaintFx.colored_polygon(self, rock, Color("#5f5b55").darkened(0.06 * float(j % 3)))
						PaintFx.line(self, sc + Vector2(-st.z * 0.5, -st.z * 0.4), sc + Vector2(st.z * 0.2, -st.z * 0.6), Color(1, 1, 1, 0.16), 2.0)
						PaintFx.polyline(self, rock + PackedVector2Array([rock[0]]), INK, 2.5)
				for v: Vector3 in art.pts:
					if not _view.has_point(Vector2(v.x, v.y)):
						continue
					PaintFx.line(self, Vector2(v.x - 10, v.y), Vector2(v.x + 4, v.y + 26 * v.z), INK, 3.0)
					PaintFx.line(self, Vector2(v.x + 4, v.y + 26 * v.z), Vector2(v.x - 4, v.y + 44 * v.z), INK, 2.0)
			"dark":
				var rc: Rect2 = art.rc
				if not _view.intersects(rc):
					continue
				var web := PieceArt.tex("cobweb_corner", PROPS_DIR)
				if web != null:
					var ws := PieceArt.size_of(web)
					var tl := rc.position + Vector2(cell, cell)
					draw_texture_rect(web, Rect2(tl, ws), false)
					draw_texture_rect(web, Rect2(Vector2(rc.end.x - cell, tl.y), Vector2(-ws.x, ws.y)), false)
					continue
				for corner: Vector2 in [rc.position + Vector2(cell, cell), Vector2(rc.end.x - cell, rc.position.y + cell)]:
					var dir := 1.0 if corner.x < rc.get_center().x else -1.0
					for k in 4:
						var a2 := float(k) / 3.0 * PI * 0.5
						PaintFx.line(self, corner, corner + Vector2(cos(a2) * 70.0 * dir, sin(a2) * 70.0), Color("#c8ccdc", 0.5), 1.5)
					for rr in [22.0, 44.0, 64.0]:
						PaintFx.arc(self, corner, rr, 0.0 if dir > 0 else PI * 0.5, PI * 0.5 if dir > 0 else PI, 6, Color("#c8ccdc", 0.4), 1.2)
	_draw_hints()
	for f: Dictionary in _falls:
		var x := float(f.x)
		if float(f.warn) > 0.0:
			var k := 1.0 - clampf(float(f.warn), 0.0, 1.0)
			draw_set_transform(Vector2(x, float(f.floor) - 2.0), 0.0, Vector2(1.0, 0.25))
			PaintFx.circle(self, Vector2.ZERO, float(f.r) * (0.5 + k * 0.6), Color(0, 0, 0, 0.35 + k * 0.3))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			PaintFx.line(self, Vector2(x - float(f.r), float(f.floor)), Vector2(x + float(f.r), float(f.floor)), Color(1, 0.4, 0.2, 0.3 + k * 0.5), 4.0)
			for j in 3:
				PaintFx.circle(self, Vector2(x - 8 + j * 8, float(f.top) + 6 + fmod(_t * 60.0 + j * 9, 30.0)), 2.5, Color("#b8b0a0", 0.7))
			continue
		if String(f.kind) == "stone":
			var sc2 := Vector2(x, float(f.y))
			var rock2 := PackedVector2Array([sc2 + Vector2(-14, 4), sc2 + Vector2(-10, -11), sc2 + Vector2(4, -15), sc2 + Vector2(15, -4), sc2 + Vector2(10, 11), sc2 + Vector2(-6, 13)])
			PaintFx.colored_polygon(self, rock2, Color("#5f5b55"))
			PaintFx.line(self, sc2 + Vector2(-7, -7), sc2 + Vector2(3, -11), Color(1, 1, 1, 0.2), 2.0)
			PaintFx.polyline(self, rock2 + PackedVector2Array([rock2[0]]), INK, 3.0)
		else:
			PaintFx.line(self, Vector2(x, float(f.y) - 26), Vector2(x, float(f.y)), Color("#ff9a3a", 0.6), 6.0)
			PaintFx.circle(self, Vector2(x, float(f.y)), 8.0, INK)
			PaintFx.circle(self, Vector2(x, float(f.y)), 5.5, Color("#ffd27a"))

var _view: Rect2 = Rect2(-1.0e9, -1.0e9, 2.0e9, 2.0e9)

## Folder of the painted level props (vines, tufts, water, cobweb, gnilushka).
const PROPS_DIR: String = "res://assets/art/props/"
static var _picks: Dictionary = {}

## One of the painted variants `<name>_0`, `<name>_1`, ... picked by `k`, or
## null when there is none (the drawn look stays).
static func _prop_pick(name: String, k: int) -> Texture2D:
	if not _picks.has(name):
		var list: Array = []
		var n := 0
		while PieceArt.tex("%s_%d" % [name, n], PROPS_DIR) != null:
			list.append(PieceArt.tex("%s_%d" % [name, n], PROPS_DIR))
			n += 1
		_picks[name] = list
	var l: Array = _picks[name]
	return null if l.is_empty() else l[absi(k) % l.size()]

## The сорока sheet, null while it is not drawn yet (loaded once).
static func soroka_tex() -> Texture2D:
	if not _soroka_tried:
		_soroka_tried = true
		if ResourceLoader.exists(SOROKA_PATH):
			_soroka = load(SOROKA_PATH) as Texture2D
	return _soroka

## Sheet frame of the сорока at time `t` s (SOROKA_LOOP at SOROKA_FPS). Pure.
static func soroka_frame(t: float) -> int:
	var i := int(floor(maxf(t, 0.0) * SOROKA_FPS)) % SOROKA_LOOP.size()
	return SOROKA_LOOP[i]

func _draw_hints() -> void:
	var cell := lr.cell
	for h: Dictionary in hints:
		var wl: Dictionary = level.walls[int(h.wall)]
		var c0: Vector2i = wl.c0
		var c1: Vector2i = wl.c1
		if not _view.intersects(Rect2(Vector2(c0) * cell, Vector2(c1 - c0 + Vector2i.ONE) * cell).grow(cell * 2.0)):
			continue
		match String(h.kind):
			"zarubki":
				# Three axe notches on the cracked wall's face, toward the hero.
				var fx := (c1.x + 0.5) * cell + float(h.side) * cell * 0.5
				var y0 := (c0.y + c1.y + 1) * 0.5 * cell
				for k in 3:
					var y := y0 - 20 + k * 16
					PaintFx.line(self, Vector2(fx - 9, y - 6), Vector2(fx + 9, y + 6), INK, 5.0)
					PaintFx.line(self, Vector2(fx - 9, y - 6), Vector2(fx + 9, y + 6), Color("#e8d8b0"), 2.0)
			"soroka":
				var face := -float(h.side)
				var sheet := soroka_tex()
				if sheet != null:
					var fw := sheet.get_width() / float(SOROKA_N)
					var fr := soroka_frame(_t + float(h.c.x) * 0.37)
					var sz := Vector2(SOROKA_W, SOROKA_W * sheet.get_height() / fw)
					var foot := lr.cell_floor(h.c) + Vector2(0, 2.0)
					var dst := Rect2(foot - Vector2(sz.x * 0.5, sz.y), sz)
					if face < 0.0:
						dst = Rect2(Vector2(dst.end.x, dst.position.y), Vector2(-sz.x, sz.y))
					draw_texture_rect_region(sheet, dst, Rect2(fr * fw, 0, fw, sheet.get_height()))
					continue
				var at := lr.cell_floor(h.c) + Vector2(0, -2.0 - absf(sin(_t * 3.0)) * 6.0)
				# сорока: black head and back, white belly, long tail with a blue sheen
				var f2 := Vector2(face, 1.0)
				var tail := PackedVector2Array([at + Vector2(-8, -12) * f2, at + Vector2(-38, -22) * f2, at + Vector2(-40, -17) * f2, at + Vector2(-10, -7) * f2])
				PaintFx.colored_polygon(self, tail, Color("#16202e"))
				PaintFx.line(self, at + Vector2(-14, -13) * f2, at + Vector2(-34, -19) * f2, Color("#3c6aa0", 0.8), 2.0)
				var body := PackedVector2Array([at + Vector2(-10, -10) * f2, at + Vector2(-2, -22) * f2, at + Vector2(10, -20) * f2, at + Vector2(12, -10) * f2, at + Vector2(2, -3) * f2])
				PaintFx.colored_polygon(self, body, Color("#121214"))
				var belly := PackedVector2Array([at + Vector2(-4, -9) * f2, at + Vector2(4, -15) * f2, at + Vector2(10, -11) * f2, at + Vector2(3, -4) * f2])
				PaintFx.colored_polygon(self, belly, Color("#eeeef2"))
				PaintFx.colored_polygon(self, PackedVector2Array([at + Vector2(-6, -18) * f2, at + Vector2(4, -19) * f2, at + Vector2(-2, -13) * f2]), Color("#e4e8f0"))
				PaintFx.circle(self, at + Vector2(12, -24) * f2, 6.0, Color("#121214"))
				PaintFx.circle(self, at + Vector2(14, -25) * f2, 1.4, Color("#9fe0ff"))
				PaintFx.colored_polygon(self, PackedVector2Array([at + Vector2(17, -26) * f2, at + Vector2(24, -24) * f2, at + Vector2(17, -22) * f2]), INK)
				PaintFx.line(self, at + Vector2(0, -3) * f2, at + Vector2(-2, 2) * f2, INK, 1.5)
				PaintFx.line(self, at + Vector2(4, -3) * f2, at + Vector2(5, 2) * f2, INK, 1.5)
			"gnilushka":
				var at2 := lr.cell_floor(h.c)
				var pulse := 0.5 + 0.5 * sin(_t * 1.6)
				PaintFx.circle(self, at2 + Vector2(0, -14), 42.0, Color(0.5, 1.0, 0.6, 0.06 + pulse * 0.06))
				var gn := PieceArt.tex("gnilushka", PROPS_DIR)
				if gn != null:
					PieceArt.draw_foot(self, gn, at2 + Vector2(0, 2), h.side > 0, Color(1, 1, 1).lerp(Color(1.15, 1.25, 1.15), pulse))
					continue
				var stump := PackedVector2Array([at2 + Vector2(-16, 0), at2 + Vector2(-12, -26), at2 + Vector2(10, -28), at2 + Vector2(16, 0)])
				PaintFx.colored_polygon(self, stump, Color("#3a2c22"))
				stump.append(stump[0])
				PaintFx.polyline(self, stump, INK, 3.5)
				for k in 4:
					PaintFx.circle(self, at2 + Vector2(-8 + k * 5, -10 - (k % 2) * 9), 2.6, Color(0.6, 1.0, 0.7, 0.6 + pulse * 0.4))
