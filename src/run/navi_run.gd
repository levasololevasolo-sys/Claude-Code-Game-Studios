## The live run laws of the витки Нави in a combat room (design/gdd/navi-turns.md
## §3.2 laws 12 and 3/7/11/15, edge case 7): the reinforcements of law 12 (once
## per room, when the living drop to reinforce.trigger in a room that spawned at
## least min_room, `n` enemies walk in from the view edges after `warn` s, a dust
## stripe at each edge first) and the omen post of a boss law (a Навья вешка at
## the centre of the run's first combat room, the boss's colour and glyph, its
## line floating above, for omen.show_time s). World adds it to every room only
## when Navi.level > 0, so виток 0 never sees it. The rules are NaviRunLaws.
## Rooms: graph mode = LevelRoom.room_at of the enemy; the chain of rooms = one room.
class_name NaviRun
extends Node2D

var world: World
## The layout of a chain room ({} in graph mode): lair / haven / base / shrine.
var layout: Dictionary = {}
## Per room key: {spawned, used, tags}.
var rooms: Dictionary = {}
## Reinforcements on their way: {t, room, xs, kinds}.
var pending: Array[Dictionary] = []
## Enemies this node brought in (checks read them).
var brought: Array[Enemy] = []
## Law 16: the Навьи пятна of the level (null below the law).
var hazards: NaviHazards
## Law 20: enemies laid under the floor (checks read them).
var ambushed: Array[Enemy] = []
## The omen post (null = none in this room / gone).
var omen: Dictionary = {}
## Seconds the omen has stood so far (-1 = not raised yet).
var omen_t: float = -1.0
var _scanned: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _t: Dictionary = {}

## The omen post rose (the hero entered its room); `t` = omen.show_time s
## (audio-director AU-02: the Навь layer comes up for that long).
signal omen_raised(t: float)

func _ready() -> void:
	z_index = Ward.Z + 1  # the post and the dust read above the dark
	_t = Navi.table()
	_rng.seed = (world.seed_value if world else 1) * 6151 + (world.tier if world else 1) * 97 + (world.room_k if world else 1)

## The room key of a world point (graph: the level room, else 0).
func room_key(p: Vector2) -> int:
	if world and world.level_room:
		return world.level_room.room_at(p - Vector2(0, 20))
	return 0

func _living(e: Enemy) -> bool:
	return e != null and is_instance_valid(e) and not e.dead and not e.prop and not e.ice_copy

## Counts the room's first enemies and its tags (first scan, after the spawns).
func scan() -> void:
	_scanned = true
	var shrines: Array = world.level_room.level.get("shrines", []) if world.level_room else []
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if not _living(e):
			continue
		var k := room_key(e.position)
		if not rooms.has(k):
			rooms[k] = { "spawned": 0, "used": false, "tags": _tags_for(k, shrines) }
		rooms[k].spawned = int(rooms[k].spawned) + 1
		if e.boss:
			_tag(k, "boss")
		if e.has_meta(&"mini_boss") or bool(e.stats.get("mini_boss", false)) or e is MiniBoss:
			_tag(k, "mini_boss")
	_setup_omen()
	_setup_ambush()
	_setup_hazards()

func _tag(k: int, tag: String) -> void:
	if not tag in (rooms[k].tags as Array):
		(rooms[k].tags as Array).append(tag)

func _tags_for(k: int, shrines: Array) -> Array:
	var out: Array = []
	if world.first_run:
		out.append("first_run")
	if bool(layout.get("lair", false)):
		out.append("boss")
	if bool(layout.get("haven", false)) or bool(layout.get("base", false)) or k in shrines:
		out.append("shrine")
	if world.level_room and k >= 0 and k < (world.level_room.level.rooms as Array).size():
		var kind := String((world.level_room.level.rooms[k] as Dictionary).get("kind", ""))
		if kind == "altar":
			out.append("shrine")
	return out

## Living enemies in room `k` now.
func alive_in(k: int) -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if _living(en) and room_key(en.position) == k:
			n += 1
	return n

func _physics_process(dt: float) -> void:
	if world == null or world.player == null or not is_instance_valid(world.player):
		return
	if not _scanned:
		scan()
	_tick_omen(dt)
	var hk := room_key(world.player.position)
	if rooms.has(hk):
		var r: Dictionary = rooms[hk]
		if not bool(r.used) and not NaviRunLaws.reinforce_blocked(r.tags, _t) and not _hiding_in(hk) \
				and NaviRunLaws.reinforce_due(Navi.level, _t, false, int(r.spawned), alive_in(hk)):
			r.used = true
			call_for(hk)
	for i in range(pending.size() - 1, -1, -1):
		var p := pending[i]
		p.t = float(p.t) - dt
		if float(p.t) <= 0.0:
			_arrive(p)
			pending.remove_at(i)
	queue_redraw()

## Starts the reinforcements of room `k`: picks the kinds and the two view edges;
## they arrive after reinforce.warn s.
func call_for(k: int) -> void:
	var c := NaviRunLaws.reinforce_cfg(_t)
	var loc: Dictionary = RunRoute.row(world.tier)
	var ros := EnemyRoster.for_tier(world.tier, Tune.table("locations"), Tune.data)
	var pool := NaviRunLaws.reinforce_pool(ros.roster, Navi.kinds_at(NaviRunLaws.location_key(int(RunRoute.key(world.tier)), loc, _t), Navi.level, _t))
	var table := Tune.table("enemies")
	# Kinds with a spawn spot (bog, ceiling) stay on their markers, never walk in.
	pool.assign(pool.filter(func(id: String) -> bool: return table.get(id) is Dictionary and String((table[id] as Dictionary).get("spot", "")) == ""))
	if pool.is_empty():
		return
	var kinds: Array[String] = []
	for i in int(c.get("n", 2)):
		kinds.append(pool[_rng.randi_range(0, pool.size() - 1)])
	var view := get_viewport_rect().size / (world.cam.zoom if world.cam else Vector2.ONE)
	var cx := world.cam.get_screen_center_position().x if world.cam else world.player.position.x
	var lo := 60.0
	var hi := float(world.room.layout.get("w", 4000.0)) - 60.0 if world.room and not world.level_room else 1.0e9
	if world.level_room and k >= 0:
		var rr := world.level_room.room_rect(k)
		lo = rr.position.x + world.level_room.cell
		hi = rr.end.x - world.level_room.cell
	pending.append({ "t": float(c.get("warn", 0.8)), "life": float(c.get("warn", 0.8)), "room": k,
		"xs": NaviRunLaws.edge_xs(cx, view.x, float(c.get("edge_inset", 60.0)), lo, hi), "kinds": kinds,
		"y": world.player.position.y })

func _arrive(p: Dictionary) -> void:
	var xs: Array = p.xs
	var kinds: Array = p.kinds
	var table := Tune.table("enemies")
	for i in kinds.size():
		var e := EnemyRoster.make(String(kinds[i]))
		if e == null:
			continue
		var x := float(xs[i % 2])
		var y := _floor_y(x, float(p.y))
		if bool((table.get(kinds[i], {}) as Dictionary).get("flies", false)):
			var fy: Array = Tune.get_value("flyer_spawn_y")
			y -= Tune.f("ground_y") - float(fy[0])
		world.spawn_enemy(e, Vector2(x + (i / 2) * 50.0 * (1.0 if i % 2 == 0 else -1.0), y), -1, false, _rng.randi())
		e.face = 1 if world.player.position.x > x else -1
		e.set_meta(&"navi_reinforce", true)
		brought.append(e)

func _floor_y(x: float, hero_y: float) -> float:
	if world.level_room:
		var f := world.level_room.floor_below(Vector2(x, hero_y - world.level_room.cell * 3.0))
		return f if absf(f - hero_y) < world.level_room.cell * 8.0 else hero_y
	return Tune.f("ground_y")

# ---------------- omen ----------------

## Raises the omen when this is the run's first combat room on a boss-law виток.
func _setup_omen() -> void:
	if world.tier != 1 or world.first_run:
		return
	var first_boss := String((Tune.table("locations").get("1", {}) as Dictionary).get("boss", ""))
	# the run count rotates the omen among the law's bosses (each one's omen shows)
	var game := get_node_or_null("/root/Game")
	var roll: int = int(game.meta.runs) if game != null and "meta" in game and game.meta != null else -1
	var absent: Array = NaviRunLaws.absent_bosses(Tune.table("locations"), game.meta.bosses) if roll >= 0 else []
	var boss := NaviRunLaws.omen_boss(Navi.level, _t, first_boss, roll, absent)
	if boss == "":
		return
	var at := Vector2.ZERO
	var key := 0
	if world.level_room:
		var packs: Array = world.level_room.level.get("packs", [])
		var fp := LevelGen.first_combat_pack(packs)
		if fp < 0:
			return
		key = int(packs[fp].room)
		var rr := world.level_room.room_rect(key)
		var c := rr.get_center()
		at = Vector2(c.x, world.level_room.floor_below(Vector2(c.x, rr.position.y + world.level_room.cell)))
		if at.y > rr.end.y:
			at = world.level_room.cell_floor(world.level_room.stand_near(world.level_room.cell_of(c), key) + Vector2i(0, 0))
	else:
		if world.room_k != 1 or bool(layout.get("lair", false)) or bool(layout.get("haven", false)) or bool(layout.get("base", false)):
			return
		at = Vector2(float(layout.get("w", 2000.0)) / 2.0, Tune.f("ground_y"))
	var bt: Dictionary = Tune.table("bosses").get(boss, {})
	omen = { "boss": boss, "room": key, "at": at, "glyph": NaviRunLaws.omen_glyph(boss, _t),
		"colour": Color(String(bt.get("color", "#6a4a8a"))),
		"line": NaviRunLaws.omen_line(NaviRunLaws.omen_key(Navi.level, _t, boss), Navi.level, _t, Tune.table("navi_lines")) }

func _tick_omen(dt: float) -> void:
	if omen.is_empty():
		return
	if omen_t < 0.0:
		if room_key(world.player.position) == int(omen.room):
			omen_t = 0.0
			omen_raised.emit(float((_t.get("omen", {}) as Dictionary).get("show_time", 4.0)))
		return
	omen_t += dt
	if omen_t >= float((_t.get("omen", {}) as Dictionary).get("show_time", 4.0)):
		omen = {}

func _draw() -> void:
	var c := NaviRunLaws.reinforce_cfg(_t)
	for p in pending:
		_draw_dust(p, float(c.get("dust_w", 90.0)))
	if not omen.is_empty() and omen_t >= 0.0:
		_draw_omen()

## Dust stripe at each edge where reinforcements come: rising dust puffs on a
## dark band, thicker as the warn time runs out.
func _draw_dust(p: Dictionary, dw: float) -> void:
	var k := 1.0 - clampf(float(p.t) / maxf(float(p.life), 0.01), 0.0, 1.0)
	var y := _floor_y(float((p.xs as Array)[0]), float(p.y))
	for side in 2:
		var x := float((p.xs as Array)[side])
		var yy := _floor_y(x, float(p.y)) if side == 1 else y
		var dir := -1.0 if side == 0 else 1.0
		# a dust band fading upward (no hard box)
		for b in 6:
			var bw := dw * (1.0 - b * 0.1)
			PaintFx.rect(self, Rect2(x - bw / 2.0, yy - (b + 1) * 26.0, bw, 26.0), Color(0.55, 0.47, 0.36, (0.1 + 0.22 * k) * (1.0 - b / 6.0)))
		for i in 9:
			var ph := fmod(k * 2.0 + i * 0.137, 1.0)
			var px := x + dir * (i % 3 - 1) * dw * 0.3 + sin(i * 1.7 + k * 9.0) * 8.0
			var py := yy - ph * 140.0
			var r := 10.0 + 14.0 * (1.0 - ph)
			PaintFx.circle(self, Vector2(px, py), r + 3.0, Color(0.08, 0.06, 0.05, 0.6 * (1.0 - ph)))
			PaintFx.circle(self, Vector2(px, py), r, Color(0.72, 0.62, 0.48, 0.55 * (1.0 - ph) + 0.15))
		# hoof marks on the floor: the edge they come from
		PaintFx.line(self, Vector2(x - dw / 2.0, yy - 2.0), Vector2(x + dw / 2.0, yy - 2.0), Color(0.08, 0.06, 0.05, 0.9), 5.0)

## The Навья вешка: a carved post with the boss's glyph, its line above.
func _draw_omen() -> void:
	var o: Dictionary = _t.get("omen", {})
	var show := float(o.get("show_time", 4.0))
	var fade := float(o.get("fade", 0.5))
	var a := clampf(minf(omen_t / maxf(fade, 0.01), (show - omen_t) / maxf(fade, 0.01)), 0.0, 1.0)
	var at: Vector2 = omen.at
	var ph := float(o.get("post_h", 150.0))
	var r := float(o.get("r", 60.0))
	var col: Color = omen.colour
	var ink := Color(0.05, 0.03, 0.04, a)
	var wood := Color(0.36, 0.27, 0.2, a)
	# glow at the foot
	PaintFx.circle(self, at - Vector2(0, ph * 0.5), r * 1.9, Color(col.lightened(0.3), 0.18 * a))
	# the post: inked outline, flat wood, a pointed top, carved notches
	var post := PackedVector2Array([at + Vector2(-16, 0), at + Vector2(-16, -ph), at + Vector2(0, -ph - 24), at + Vector2(16, -ph), at + Vector2(16, 0)])
	PaintFx.colored_polygon(self, post, wood)
	var outline := post.duplicate()
	outline.append(post[0])
	PaintFx.polyline(self, outline, ink, 5.0)
	for i in 3:
		var ny := at.y - 18.0 - i * 14.0
		PaintFx.line(self, Vector2(at.x - 16, ny), Vector2(at.x - 6, ny - 6), ink, 3.0)
	# the plate with the glyph
	var gc := at - Vector2(0, ph - 46.0)
	PaintFx.circle(self, gc, r * 0.62, ink)
	PaintFx.circle(self, gc, r * 0.55, Color(col, a))
	_draw_glyph(String(omen.glyph), gc, r * 0.4, Color(col.lightened(0.75), a), ink)
	# the line floats up over the post
	var line := String(omen.line)
	if line != "":
		var font := UiFont.get_font()
		var rise := float(o.get("rise", 40.0)) * omen_t / maxf(show, 0.01)
		var tw := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(26)).x
		var tp := at - Vector2(tw / 2.0, ph + 60.0 + rise)
		WorldText.glow(self, tp, line, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(26), Color(col.lightened(0.6), a))

func _draw_glyph(g: String, c: Vector2, s: float, fg: Color, ink: Color) -> void:
	match g:
		"wave":
			for i in 3:
				var y := c.y - s * 0.6 + i * s * 0.6
				var pts := PackedVector2Array()
				for j in 9:
					pts.append(Vector2(c.x - s + j * s / 4.0, y + sin(j * 1.6) * s * 0.18))
				PaintFx.polyline(self, pts, fg, 3.5)
		"eye":
			var pts := PackedVector2Array()
			for j in 17:
				var ang := PI * j / 16.0
				pts.append(c + Vector2(-cos(ang) * s, -sin(ang) * s * 0.55))
			for j in 17:
				var ang := PI * j / 16.0
				pts.append(c + Vector2(cos(ang) * s, sin(ang) * s * 0.55))
			PaintFx.colored_polygon(self, pts, fg)
			PaintFx.circle(self, c, s * 0.32, ink)
		"hut":
			PaintFx.colored_polygon(self, PackedVector2Array([c + Vector2(-s, 0), c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(s * 0.7, 0), c + Vector2(s * 0.7, s * 0.6), c + Vector2(-s * 0.7, s * 0.6), c + Vector2(-s * 0.7, 0)]), fg)
			PaintFx.line(self, c + Vector2(-s * 0.4, s * 0.6), c + Vector2(-s * 0.55, s), fg, 3.0)
			PaintFx.line(self, c + Vector2(s * 0.4, s * 0.6), c + Vector2(s * 0.55, s), fg, 3.0)
		"snow":
			for i in 3:
				var d := Vector2.from_angle(i * PI / 3.0) * s
				PaintFx.line(self, c - d, c + d, fg, 3.5)
		"heads":
			for i in 3:
				var hx := c.x + (i - 1) * s * 0.7
				PaintFx.line(self, Vector2(c.x, c.y + s), Vector2(hx, c.y - s * 0.3), fg, 4.0)
				PaintFx.circle(self, Vector2(hx, c.y - s * 0.45), s * 0.26, fg)
		"needle":
			PaintFx.line(self, c + Vector2(-s, s * 0.8), c + Vector2(s, -s * 0.8), fg, 4.0)
			PaintFx.arc(self, c + Vector2(s * 0.8, -s * 0.65), s * 0.2, 0.0, TAU, 12, fg, 2.5)
		_:
			PaintFx.circle(self, c, s * 0.5, fg)

# ---------------- laws 16 and 20 (NaviLateLaws) ----------------

## True while an enemy of room `k` still waits under the floor (edge case 16:
## the reinforcements wait until all are up).
func _hiding_in(k: int) -> bool:
	for e in ambushed:
		if is_instance_valid(e) and e.navi_hidden and room_key(e.position) == k:
			return true
	return false

## World point where the hero enters room `k` (the level room's entry socket;
## the chain room: the hero's spawn).
func entry_of(k: int) -> Vector2:
	if world.level_room and k >= 0 and k < (world.level_room.level.rooms as Array).size():
		var lr := world.level_room
		var row: Dictionary = lr.level.rooms[k]
		return NaviLateLaws.entry_point(lr.room_rect(k), String(row.get("entry", "")), lr.mw, lr.mh, lr.cell)
	return Vector2(Tune.f("hero_spawn_x"), Tune.f("ground_y"))

func _late_rng(salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = (world.seed_value if world else 1) * 7919 + (world.tier if world else 1) * 131 + (world.room_k if world else 1) * 17 + salt
	return r

## Law 20: up to per_room enemies of each room of ≥ min_room lie in ambush.
func _setup_ambush() -> void:
	if not NaviLateLaws.ambush_on(Navi.level, _t):
		return
	var p := Navi.behaviour("ambush")
	var rng := _late_rng(20)
	var by_room := {}
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if not _living(e):
			continue
		var k := room_key(e.position)
		if not by_room.has(k):
			by_room[k] = []
		(by_room[k] as Array).append(e)
	var keys: Array = by_room.keys()
	keys.sort()
	for k: int in keys:
		if not rooms.has(k) or NaviLateLaws.blocked(rooms[k].tags, p):
			continue
		var es: Array = by_room[k]
		var cands: Array = []
		for i in es.size():
			var e: Enemy = es[i]
			var in_bog := bool(e.get("in_bog")) if "in_bog" in e else false
			var ok: bool = e.navi_on("ambush") and not e.flies and not in_bog
			cands.append({ "i": i, "at": e.position, "ok": ok })
		for i in NaviLateLaws.ambush_pick(cands, es.size(), entry_of(k), p, rng):
			var e: Enemy = es[i]
			e.ambush_hide()
			ambushed.append(e)

## Law 16: n Навьи пятна in each combat room (not boss / mini-boss / shrine /
## first run), clear of the entry, the spawns, water, pits and fires.
func _setup_hazards() -> void:
	if not NaviLateLaws.hazards_on(Navi.level, _t):
		return
	var cfg := NaviLateLaws.hazards_cfg(_t)
	hazards = NaviHazards.new()
	hazards.world = world
	hazards.cfg = cfg
	hazards.mud = NaviLateLaws.patch_colour(EnemyRoster.land_of(world.tier, Tune.table("locations")), cfg)
	add_child(hazards)
	var rng := _late_rng(16)
	var spawns_by := {}
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if _living(e):
			var k := room_key(e.position)
			spawns_by[k] = (spawns_by.get(k, []) as Array) + [e.position]
	var avoid: Array = []
	for b in get_tree().get_nodes_in_group(Brazier.GROUP):
		avoid.append((b as Node2D).position)
	var keys: Array = rooms.keys()
	keys.sort()
	for k: int in keys:
		if NaviLateLaws.blocked(rooms[k].tags, cfg) or int(rooms[k].spawned) <= 0:
			continue
		var cands := _floor_points(k, float(cfg.get("cand_step", 40.0)), avoid, float(cfg.get("w", 140.0)) * 0.5)
		hazards.add(NaviLateLaws.place_patches(cands, entry_of(k), spawns_by.get(k, []), avoid, cfg, rng), k)

## Floor points of room `k` every `step` px where a patch may lie (not bog
## water, not thorns, flat floor for `half_w` px each side: no water, thorns,
## drop or slope under the patch); `avoid` gets the bog and trap spots of a
## chain room.
func _floor_points(k: int, step: float, avoid: Array, half_w: float = 0.0) -> Array:
	var out: Array = []
	var lr := world.level_room
	if lr:
		var rr := lr.room_rect(k)
		var cs := maxi(1, roundi(step / lr.cell))
		for y in range(int(rr.position.y / lr.cell), int(rr.end.y / lr.cell)):
			for x in range(int(rr.position.x / lr.cell) + 1, int(rr.end.x / lr.cell) - 1, cs):
				var c := Vector2i(x, y)
				if lr.solid(c) or lr.solid(c + Vector2i(0, -1)) or not lr.floor_cell(c + Vector2i(0, 1)) or lr.floor_cell(c):
					continue
				var at := lr.cell_floor(c)
				if lr.in_bog(at) or lr.at(c) == "^" or lr.at(c + Vector2i(0, 1)) == "^":
					continue
				if _rough_for_patch(lr, c, ceili(half_w / lr.cell)):
					continue
				out.append(at)
		return out
	var wv := float(layout.get("w", 2000.0))
	for b: Variant in layout.get("bogs", []):
		avoid.append(b as Vector2 if b is Vector2 else Vector2(float(b), Tune.f("ground_y")))
	for tr: Variant in layout.get("traps", []):
		if tr is Dictionary and (tr as Dictionary).has("x"):
			avoid.append(Vector2(float(tr.x), Tune.f("ground_y")))
	var x0 := step
	while x0 < wv - step:
		out.append(Vector2(x0, Tune.f("ground_y")))
		x0 += step
	return out

## True when the patch on standing cell `c` would not lie flat: within `r`
## columns (up to a wall) the floor row has water, thorns or a drop, or a ramp
## slope starts by it. A patch at the edge of bog water let the hero stand in
## the water past it, outside the patch.
static func _rough_for_patch(lr: LevelRoom, c: Vector2i, r: int) -> bool:
	for side: int in [-1, 1]:
		for k in range(1, r + 1):
			var a := c + Vector2i(side * k, 0)
			if lr.solid(a):
				break
			var under := a + Vector2i(0, 1)
			if not lr.floor_cell(under) or lr.at(a) in ["~", "^"] or lr.at(under) in ["~", "^"]:
				return true
	for dx in range(-r, r + 1):
		for dy in range(-1, 3):
			if lr.ramp_cells.has(c + Vector2i(dx, dy)):
				return true
	return false

## A Хозяин места came into room `k` after the scan (the dangerous door): the
## room is a mini-boss room now — its patches go, no reinforcements come.
func mini_boss_in(k: int) -> void:
	if not rooms.has(k):
		rooms[k] = { "spawned": 1, "used": false, "tags": [] }
	_tag(k, "mini_boss")
	if hazards:
		hazards.patches.assign(hazards.patches.filter(func(p: Dictionary) -> bool: return int(p.room) != k))
		hazards.queue_redraw()
