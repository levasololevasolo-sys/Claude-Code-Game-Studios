## The node that plays one встреча-задача in a level room (redesign plan У-2;
## rules: EncounterRunner, data: assets/data/encounters.json). Waits for the
## hero to step inside the room, then: roots shut the room's doors (kinds with
## lock), the waves come (PackRecipes formation, each wave cut to its share of
## the room's threat budget), the чур stands (defend) or the nest broods
## (nest). Won: the roots open, a defended чур flares and burns the nav, a
## chest appears. Failed (time out or the чур drained): the roots open, no
## chest. Lamp (GD-08): the чур is a lamp lighting light_r px; drained, it goes
## out and the room holds the ward at light_min until the fight ends. Hunt: the
## first enemy is the quarry; it leaves at time_max. Guard (LD-6 kladovaya):
## клады stand on the room's marks; an enemy that stands at one grab_t s
## carries it off. Drawn procedurally: ink outline #0e0a08, moonlit palette.
class_name EncounterSite
extends Node2D

const INK: Color = Color("#0e0a08")
const ROOT: Color = Color("#4a3a52")
const ROOT_HI: Color = Color("#8a74a8")
const CHUR_WOOD: Color = Color("#6b5640")
const CHUR_FIRE: Color = Color("#ffd27a")
const MOON: Color = Color("#cfd8ff")
## The painted чур-лампа (Ф3, tools/asset-pipeline/navart/meeting_lamp.py):
## lit / dying / out, the post's foot on the bottom edge; shapes without them.
const LAMP_ART: String = "res://assets/art/fx/meeting_lamp_%s.webp"
## Post height in world px, the glass centre as a share from the top.
const LAMP_H: float = 186.0
const LAMP_GLASS_Y: float = 0.222
## Below this share of the чур's hp the lamp shows its dying state.
const LAMP_DYING_AT: float = 0.35

var world: World
var lr: LevelRoom
## {room, id, kind, stage, k, marks} from LevelGen.assign_encounters.
var info: Dictionary = {}
var runner: EncounterRunner
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Enemies this encounter spawned.
var mine: Array[Enemy] = []
var chur_at: Vector2 = Vector2.ZERO
var nest: EncounterNest
var _locks: Array[Rect2] = []
var _body: StaticBody2D
var _banner_t: float = 0.0
var _banner: String = ""
var _high: Vector2i = Vector2i(-1, -1)
var _anim: float = 0.0
var _flare_t: float = 0.0
## Painted lamp textures by path, kept loaded while the site lives.
var _lamp_tex: Dictionary = {}
## Hunt: the quarry (first enemy of the first wave), null before it comes.
var quarry: Enemy
## Guard: клад spots, carry progress (s) and carried-off flags, one per item.
var items: Array[Vector2] = []
var carry: Array[float] = []
var gone: Array[bool] = []

## Sets up the site of encounter `p_info` in level room `p_lr` of `p_world`.
## The клад art (the plain chest's closed art), loaded on entering the tree.
var _klad: Texture2D

## The painted чур idol (PC art, navart/props_cut.py), CHUR_H px tall, its
## empty iron bowl on top; null draws the carved post.
var _chur_art: Texture2D
const CHUR_ART: String = "res://assets/art/props/chur_idol.webp"
const CHUR_H: float = 164.0

func _enter_tree() -> void:
	var f := "res://assets/art/props/chest_iron_closed.webp"
	_klad = load(f) as Texture2D if ResourceLoader.exists(f) else null
	_chur_art = load(CHUR_ART) as Texture2D if ResourceLoader.exists(CHUR_ART) else null

func setup(p_world: World, p_lr: LevelRoom, p_info: Dictionary, rseed: int) -> void:
	world = p_world
	lr = p_lr
	info = p_info
	rng.seed = rseed
	var enc := Tune.table(EncounterRunner.TABLE)
	runner = EncounterRunner.make(EncounterRunner.row(enc, String(info.id)), enc.get("kinds", {}))
	var ri := int(info.room)
	var rc := lr.room_rect(ri)
	chur_at = lr.cell_floor(lr.stand_near(Vector2i(int(rc.get_center().x / lr.cell), int(rc.get_center().y / lr.cell)), ri))
	if runner.win_rule() == "nest":
		nest = EncounterNest.new()
		nest.hits_max = int(runner.kind_row.get("nest_hits", 9))
		nest.world = world
		nest.position = _far_mark()
		world.add_child(nest)
	if runner.win_rule() == "keep":
		var n_items := int(runner.kind_row.get("items", 3))
		items = item_spots(info.get("marks", []), n_items)
		for j in items.size():
			items[j] = lr.cell_floor(Vector2i(items[j]))
		# Fewer marks than клады: the rest stand on the floor by the room centre.
		var ci := Vector2i(int(chur_at.x / lr.cell), int(chur_at.y / lr.cell) - 1)
		var step := 0
		while items.size() < n_items and step < 8:
			step += 1
			var c := lr.stand_near(ci + Vector2i(ceili(step / 2.0) * 4 * (1 if step % 2 == 1 else -1), 0), int(info.room))
			var at := lr.cell_floor(c)
			if items.all(func(o: Vector2) -> bool: return o.distance_to(at) > lr.cell * 2.0):
				items.append(at)
		carry.resize(items.size())
		carry.fill(0.0)
		gone.resize(items.size())
		gone.fill(false)

## True for the lamp kind (GD-08).
func is_lamp() -> bool:
	return runner != null and bool(runner.kind_row.get(EncounterRunner.LAMP_KEY, false))

## Up to `n` of the room's E cells `marks` spread over the room (left to right,
## evenly picked), as Vector2 cells. Pure.
static func item_spots(marks: Array, n: int) -> Array[Vector2]:
	var cs: Array = marks.duplicate()
	cs.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var out: Array[Vector2] = []
	if cs.is_empty() or n <= 0:
		return out
	for j in mini(n, cs.size()):
		var idx := 0 if n == 1 else roundi(float(j) * float(cs.size() - 1) / float(n - 1))
		out.append(Vector2(cs[idx] as Vector2i))
	return out

## Room-rect inset the hero must be inside to start the encounter.
static func trigger_rect(rc: Rect2, inset: float) -> Rect2:
	return rc.grow(-inset)

## World rect of socket `s` of exported room `room` (LevelGen export: module
## x, y, w, h already offset; `mw`, `mh` module cells; `cell` px). The rect is
## the 4-cell opening, the same cells LevelGen.socket_cells opens. Pure.
static func socket_rect(room: Dictionary, s: String, mw: int, mh: int, cell: float) -> Rect2:
	var k := int(s.substr(1))
	var rx := int(room.x) * mw
	var ry := int(room.y) * mh
	match s[0]:
		"L":
			return Rect2(rx * cell, (ry + k * mh + 4) * cell, cell, 4 * cell)
		"R":
			return Rect2((rx + int(room.w) * mw - 1) * cell, (ry + k * mh + 4) * cell, cell, 4 * cell)
		"T":
			return Rect2((rx + k * mw + 6) * cell, ry * cell, 4 * cell, cell)
	return Rect2((rx + k * mw + 6) * cell, (ry + int(room.h) * mh - 1) * cell, 4 * cell, cell)

func _room() -> Dictionary:
	return lr.level.rooms[int(info.room)]

func _physics_process(dt: float) -> void:
	_anim += dt
	_banner_t = maxf(0.0, _banner_t - dt)
	_flare_t = maxf(0.0, _flare_t - dt)
	queue_redraw()
	if runner == null or world == null or world.player == null:
		return
	var sdt := dt * world.time_mult()
	if runner.state == "idle":
		var rc := lr.room_rect(int(info.room))
		if trigger_rect(rc, lr.cell * float(Tune.data.get("encounter_trigger_cells", 2.5))).has_point(world.player.position):
			_begin()
		return
	if runner.done():
		return
	var alive := 0
	var near := 0
	var chur_r := float(runner.kind_row.get("chur_r", 0.0))
	for e in mine:
		if is_instance_valid(e) and not e.dead:
			alive += 1
			if chur_r > 0.0 and e.position.distance_to(chur_at) <= chur_r:
				near += 1
	var ctx := { "alive": alive, "attackers": near, "nest_broken": nest == null or nest.dead }
	if runner.win_rule() == "hunt":
		ctx["quarry_dead"] = quarry != null and (not is_instance_valid(quarry) or quarry.dead)
	if runner.win_rule() == "keep":
		ctx["lost"] = _tick_items(sdt)
	for ev: Dictionary in runner.tick(sdt, ctx):
		match String(ev.ev):
			"lamp_out":
				if world.ward:
					world.ward.hold = float(runner.kind_row.get("out_dark", 0.9))
				_banner = "Лампа погасла!"
				_banner_t = 1.6
			"spawn":
				_spawn_wave(runner.waves()[int(ev.wave)])
			"brood":
				_spawn_wave(runner.def.get("brood", {}))
			"won":
				_win()
			"failed":
				_end()

func _begin() -> void:
	runner.start()
	_banner = String(runner.kind_row.get("banner", runner.kind_row.get("name", "")))
	_banner_t = float(Tune.data.get("encounter_banner_time", 2.5))
	if bool(runner.kind_row.get("lock", false)):
		_lock()

func _lock() -> void:
	var room := _room()
	_body = StaticBody2D.new()
	_body.collision_layer = 1
	for s: String in room.get("used", []):
		var r := socket_rect(room, s, lr.mw, lr.mh, lr.cell)
		_locks.append(r)
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = r.size
		shape.shape = rect
		shape.position = r.get_center()
		_body.add_child(shape)
	add_child(_body)

## Guard: one carry step of every клад; returns how many are carried off.
func _tick_items(dt: float) -> int:
	var r := float(runner.kind_row.get("grab_r", 70.0))
	var lost := 0
	for j in items.size():
		if gone[j]:
			lost += 1
			continue
		var n := 0
		for e in mine:
			if is_instance_valid(e) and not e.dead and e.position.distance_to(items[j]) <= r:
				n += 1
		carry[j] = EncounterRunner.carry_step(carry[j], n, dt)
		if carry[j] >= float(runner.kind_row.get("grab_t", 2.5)):
			gone[j] = true
			lost += 1
			world.add_ring(items[j], 70.0)
			_banner = "Вран унёс клад!"
			_banner_t = 1.4
	return lost

func _end() -> void:
	if world and world.ward and is_lamp():
		world.ward.hold = 0.0
	if runner.win_rule() == "hunt" and runner.state == "failed" and quarry and is_instance_valid(quarry) and not quarry.dead:
		# The quarry got away: it leaves the room, no reward.
		world.add_ring(quarry.position, 90.0)
		quarry.queue_free()
		_banner = "Беглец ушёл"
		_banner_t = 1.6
	_locks.clear()
	if _body:
		_body.queue_free()
		_body = null
	if world:
		world.add_shake(Tune.f("shake_hit"))

func _win() -> void:
	_end()
	if runner.win_rule() == "survive":
		_flare_t = 1.0
		world.add_flash(0.6)
		for e in mine:
			if is_instance_valid(e) and not e.dead:
				var h := Hit.new()
				h.dmg = (e.hp + e.tina + e.ward) * 2.0 + 1.0
				h.ignore_cap = true
				h.from_x = chur_at.x
				e.hurt(h)
	var ch := Chest.new()
	ch.world = world
	ch.rich = String(runner.def.get("reward", "chest")) == "rich"
	ch.position = chur_at
	world.add_child(ch)
	_banner = "Заслон пройден"
	_banner_t = 1.6

## Spawns one wave (encounters.json wave row) awake, in its formation.
func _spawn_wave(wave: Dictionary) -> void:
	if wave.is_empty():
		return
	var table := Tune.table("enemies")
	var ros := EnemyRoster.for_tier(world.tier, Tune.table("locations"), Tune.data)
	var runs: int = world.director.game.meta.runs if world.director and world.director.game and world.director.game.meta else int(ThreatBudget.config().novice_runs)
	var w := EncounterRunner.wave_kinds(rng, wave, world.tier, int(info.k), runs, (Tune.table(PackRecipes.TABLE).get("recipes", []) as Array),
		ros.intro, table, Tune.data, ThreatBudget.config())
	var at := _spawn_point(String(wave.get("spawn", "E")))
	var rc := PackRecipes.config(Tune.data)
	var gap := float((Tune.data.get("level", {}) as Dictionary).get("member_gap", 70.0))
	var away := 1 if at.x < world.player.position.x else -1
	away = -away  # the back row stands farther from the hero
	var sp := lr.span_at(at)
	var kinds: Array = w.kinds
	for j in kinds.size():
		var e := EnemyRoster.make(String(kinds[j]))
		if e == null:
			continue
		if j in (w.elites as Array) and bool(lr.level.get("elites_ok", false)):
			e.mark = EliteMarks.pick(rng, String(kinds[j]), Tune.data)
		var off := PackRecipes.slot_offset(w.slots, j, away, gap, rc)
		var p := Vector2(clampf(at.x + off.x, float(sp.x0) + 30.0, float(sp.x1) - 30.0), at.y + off.y)
		if PackRecipes.flies(String(kinds[j]), table) and off.y == 0.0:
			p.y -= rng.randf_range(140.0, 200.0)
		var se := world.spawn_enemy(e, p, 9000 + int(info.room), false, rng.randi())
		mine.append(se)
		if runner.win_rule() == "hunt" and quarry == null:
			quarry = se
	world.add_ring(at, 90.0)

func _spawn_point(kind: String) -> Vector2:
	var ri := int(info.room)
	var marks: Array = info.get("marks", [])
	match kind:
		"high":
			return lr.cell_floor(_high_cell())
		"edge":
			var room := _room()
			var px := world.player.position.x
			var best := Vector2.INF
			for s: String in room.get("used", []):
				if not s[0] in ["L", "R"]:
					continue
				var r := socket_rect(room, s, lr.mw, lr.mh, lr.cell)
				var inward := 3 if s[0] == "L" else -3
				var c := lr.stand_near(Vector2i(int(r.position.x / lr.cell) + inward, int(r.end.y / lr.cell) - 1), ri)
				var p := lr.cell_floor(c)
				if best == Vector2.INF or absf(p.x - px) > absf(best.x - px):
					best = p
			if best != Vector2.INF:
				return best
	if not marks.is_empty():
		return lr.cell_floor(marks[rng.randi_range(0, marks.size() - 1)])
	return chur_at

## The standing cell highest up in the room (the bombard ledge).
func _high_cell() -> Vector2i:
	if _high.x >= 0:
		return _high
	var rc := lr.room_rect(int(info.room))
	var best := lr.stand_near(Vector2i(int(rc.get_center().x / lr.cell), int(rc.position.y / lr.cell) + 2), int(info.room))
	for y in range(int(rc.position.y / lr.cell) + 1, int(rc.end.y / lr.cell) - 1):
		for x in range(int(rc.position.x / lr.cell) + 2, int(rc.end.x / lr.cell) - 2):
			var c := Vector2i(x, y)
			if lr.solid(c) or lr.solid(c + Vector2i(0, -1)) or not lr.floor_cell(c + Vector2i(0, 1)) or lr.floor_cell(c):
				continue
			if c.y < best.y:
				best = c
	_high = best
	return best

func _far_mark() -> Vector2:
	var marks: Array = info.get("marks", [])
	if marks.is_empty():
		return chur_at
	var room := _room()
	var from_left := String(room.get("entry", "L0")).begins_with("L") or String(room.get("entry", "")).begins_with("T")
	var best: Vector2i = marks[0]
	for c: Vector2i in marks:
		if (from_left and c.x > best.x) or (not from_left and c.x < best.x):
			best = c
	return lr.cell_floor(best)

func _draw() -> void:
	for r in _locks:
		_draw_roots(r)
	if runner == null:
		return
	if runner.win_rule() == "survive" and runner.state != "failed":
		if is_lamp():
			_draw_lamp()
		else:
			_draw_chur()
	if runner.win_rule() == "keep":
		_draw_items()
	if runner.win_rule() == "hunt" and runner.state == "active" and quarry and is_instance_valid(quarry) and not quarry.dead:
		var q := quarry.position + Vector2(0, -40)
		PaintFx.arc(self, q, 70.0 + sin(_anim * 6.0) * 6.0, 0.0, TAU, 32, INK, 7.0)
		PaintFx.arc(self, q, 70.0 + sin(_anim * 6.0) * 6.0, 0.0, TAU, 32, Color("#ff6a4a"), 3.0)
	if runner.state == "active" or _banner_t > 0.0:
		_draw_banner()

## The painted root lock (PC art, visual audit 2026-12-02).
const ROOT_LOCK_TEX: String = "res://assets/art/level/root_lock.png"
var _root_lock: Texture2D

## Roots across a locked door: thick ink-outlined twisted bars.
func _draw_roots(r: Rect2) -> void:
	var vertical := r.size.y > r.size.x
	if ResourceLoader.exists(ROOT_LOCK_TEX):
		# Visual audit 2026-12-02: the painted root tangle (it was four vector
		# bars); a slow sway, turned for a floor or ceiling lock.
		if _root_lock == null:
			_root_lock = load(ROOT_LOCK_TEX) as Texture2D
		var sk := sin(_anim * 1.5) * 0.02
		if vertical:
			draw_set_transform(r.get_center(), sk, Vector2.ONE)
			draw_texture_rect(_root_lock, Rect2(-r.size.x * 0.75, -r.size.y * 0.55, r.size.x * 1.5, r.size.y * 1.1), false)
		else:
			draw_set_transform(r.get_center(), PI * 0.5 + sk, Vector2.ONE)
			draw_texture_rect(_root_lock, Rect2(-r.size.y * 0.75, -r.size.x * 0.55, r.size.y * 1.5, r.size.x * 1.1), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var n := 4
	for i in n:
		var pts := PackedVector2Array()
		for s in 7:
			var f := s / 6.0
			var wob := sin(_anim * 1.5 + i * 1.7 + f * 6.0) * 5.0
			if vertical:
				pts.append(Vector2(r.position.x + r.size.x * (0.2 + 0.6 * i / float(n - 1)) + wob, r.position.y + r.size.y * f))
			else:
				pts.append(Vector2(r.position.x + r.size.x * f, r.position.y + r.size.y * (0.2 + 0.6 * i / float(n - 1)) + wob))
		PaintFx.polyline(self, pts, INK, 11.0)
		PaintFx.polyline(self, pts, ROOT, 7.0)
		PaintFx.polyline(self, pts, Color(ROOT_HI, 0.6), 2.0)

## The чур: a carved oak idol on a stone, a stern face cut into it, a fire
## bowl on its head; the fire and its soft glow shrink with the чур's hp.
func _draw_chur() -> void:
	var p := chur_at
	var k := clampf(runner.chur_hp / maxf(1.0, float(runner.kind_row.get("chur_hp", 100.0))), 0.0, 1.0)
	var wood := CHUR_WOOD
	var top := Vector2(p.x, p.y - 152)
	if _chur_art:
		top = Vector2(p.x, p.y - CHUR_H + 6.0)
	if k > 0.0:
		for i in 6:
			PaintFx.circle(self, top + Vector2(0, -10), (70.0 + 50.0 * k) * (1.0 - i * 0.15), Color(CHUR_FIRE, 0.015 + 0.015 * i))
	if _chur_art:
		var sz := _chur_art.get_size() * (CHUR_H / _chur_art.get_height())
		draw_texture_rect(_chur_art, Rect2(p + Vector2(-sz.x * 0.5, -sz.y), sz), false)
		_draw_chur_fire(top, k)
		_draw_chur_ring(p)
		return
	var stone := PackedVector2Array([p + Vector2(-30, 0), p + Vector2(-25, -14), p + Vector2(25, -14), p + Vector2(30, 0)])
	PaintFx.colored_polygon(self, stone, Color("#4a4a52"))
	PaintFx.polyline(self, stone + PackedVector2Array([stone[0]]), INK, 3.0, true)
	var post := PackedVector2Array([p + Vector2(-18, -14), p + Vector2(-15, -134), p + Vector2(-20, -140), p + Vector2(20, -140), p + Vector2(15, -134), p + Vector2(18, -14)])
	PaintFx.colored_polygon(self, post, wood)
	PaintFx.colored_polygon(self, PackedVector2Array([p + Vector2(-15, -134), p + Vector2(-18, -14), p + Vector2(-8, -14), p + Vector2(-6, -134)]), Color(wood.lightened(0.18), 0.6))
	# the face: brows, deep eyes, a long nose, a beard of cuts
	PaintFx.line(self, p + Vector2(-13, -112), p + Vector2(-3, -106), INK, 3.5, true)
	PaintFx.line(self, p + Vector2(13, -112), p + Vector2(3, -106), INK, 3.5, true)
	PaintFx.circle(self, p + Vector2(-7, -101), 3.5, INK)
	PaintFx.circle(self, p + Vector2(7, -101), 3.5, INK)
	if k > 0.0:
		PaintFx.circle(self, p + Vector2(-7, -101), 1.6, Color(CHUR_FIRE, 0.6 + 0.4 * k))
		PaintFx.circle(self, p + Vector2(7, -101), 1.6, Color(CHUR_FIRE, 0.6 + 0.4 * k))
	PaintFx.line(self, p + Vector2(0, -104), p + Vector2(0, -88), INK, 3.0, true)
	PaintFx.line(self, p + Vector2(-9, -80), p + Vector2(9, -80), INK, 3.5, true)
	for i in 4:
		PaintFx.line(self, p + Vector2(-9 + i * 6, -74), p + Vector2(-8 + i * 5.5, -56), Color(INK, 0.7), 2.0, true)
	PaintFx.line(self, p + Vector2(-16, -44), p + Vector2(16, -40), Color(INK, 0.8), 2.5, true)
	PaintFx.line(self, p + Vector2(-16, -36), p + Vector2(16, -32), Color(wood.lightened(0.25), 0.7), 1.5, true)
	PaintFx.polyline(self, post + PackedVector2Array([post[0]]), INK, 3.0, true)
	# the fire bowl on its head
	var bowl := PackedVector2Array([top + Vector2(-24, 10), top + Vector2(-20, 0), top + Vector2(20, 0), top + Vector2(24, 10), top + Vector2(14, 14), top + Vector2(-14, 14)])
	PaintFx.colored_polygon(self, bowl, Color("#2a2630"))
	PaintFx.polyline(self, bowl + PackedVector2Array([bowl[0]]), INK, 3.0, true)
	_draw_chur_fire(top, k)
	_draw_chur_ring(p)

## The fire in the чур's bowl at `top`, `k` = its hp left (0..1).
func _draw_chur_fire(top: Vector2, k: float) -> void:
	if k > 0.0:
		var f := 10.0 + 22.0 * k
		for j in 3:
			var ph := _anim * (7.0 + j) + j * 1.7
			var x := (j - 1) * 9.0
			var hgt := f * (1.25 - absf(j - 1) * 0.35) * (1.0 + sin(ph) * 0.12)
			var fl := PackedVector2Array([top + Vector2(x - f * 0.35, 1), top + Vector2(x + sin(ph) * 3.0, -hgt * 1.6), top + Vector2(x + f * 0.35, 1)])
			PaintFx.colored_polygon(self, fl, Color("#ff8a2a") if j != 1 else CHUR_FIRE)
		PaintFx.colored_polygon(self, PackedVector2Array([top + Vector2(-f * 0.2, 1), top + Vector2(0, -f * 1.0), top + Vector2(f * 0.2, 1)]), Color(1, 0.97, 0.85))

## The chur_r ring and the flare burst round the чур standing at `p`.
func _draw_chur_ring(p: Vector2) -> void:
	var chur_r := float(runner.kind_row.get("chur_r", 0.0))
	if runner.state == "active":
		var dots := int(chur_r / 26.0)
		for i in dots + 1:
			var an := PI + PI * float(i) / maxf(dots, 1)
			PaintFx.circle(self, p + Vector2(cos(an), sin(an)) * chur_r, 2.0, Color(CHUR_FIRE, 0.22))
	if _flare_t > 0.0:
		PaintFx.circle(self, p + Vector2(0, -80), 400.0 * (1.0 - _flare_t), Color(CHUR_FIRE, 0.4 * _flare_t))

## The lamp: the painted PC post (meeting_lamp.py) when shipped, else a carved
## post with an iron arm and a hanging forged lantern;
## the glow (soft stacked discs) shrinks with its hp, a dark cold lantern once
## out. The chur_r ring is a faint dotted line on the ground side.
func _draw_lamp() -> void:
	var p := chur_at
	var k := clampf(runner.chur_hp / maxf(1.0, float(runner.kind_row.get("chur_hp", 100.0))), 0.0, 1.0)
	var art := lamp_art_path(k, runner.lamp_out)
	if not _lamp_tex.has(art) and ResourceLoader.exists(art):
		_lamp_tex[art] = load(art) as Texture2D  # held: a texture freed after draw renders white
	if _lamp_tex.has(art):
		_draw_lamp_art(_lamp_tex[art], p, k)
		return
	var lit := not runner.lamp_out
	var iron := Color("#24222a")
	var hang := Vector2(p.x + 30.0, p.y - 168.0)
	var swing := sin(_anim * 1.7) * 0.05
	var lc := hang + Vector2(sin(swing) * 34.0, 34.0)  # lantern centre
	if lit:
		var r := float(runner.kind_row.get("light_r", 260.0)) * (0.35 + 0.65 * k)
		for i in 6:
			PaintFx.circle(self, lc, r * (1.0 - i * 0.15), Color(CHUR_FIRE, 0.012 + 0.012 * i))
		for i in 4:
			PaintFx.circle(self, lc, 46.0 - i * 9.0, Color(CHUR_FIRE, 0.06 + 0.05 * i))
	# the post: a tapered oak trunk on a stone, a carved knob on top
	PaintFx.colored_polygon(self, PackedVector2Array([p + Vector2(-26, 0), p + Vector2(-22, -12), p + Vector2(22, -12), p + Vector2(26, 0)]), Color("#4a4a52"))
	PaintFx.polyline(self, PackedVector2Array([p + Vector2(-26, 0), p + Vector2(-22, -12), p + Vector2(22, -12), p + Vector2(26, 0)]), INK, 3.0, true)
	var post := PackedVector2Array([p + Vector2(-10, -12), p + Vector2(-8, -180), p + Vector2(8, -180), p + Vector2(10, -12)])
	PaintFx.colored_polygon(self, post, CHUR_WOOD.darkened(0.15))
	PaintFx.rect(self, Rect2(p.x - 8, p.y - 180, 5, 168), Color(CHUR_WOOD.lightened(0.15), 0.5))
	for y in [-60.0, -110.0]:
		PaintFx.line(self, p + Vector2(-9, y), p + Vector2(9, y + 3.0), Color(INK, 0.7), 2.5)
	PaintFx.polyline(self, post + PackedVector2Array([post[0]]), INK, 3.0, true)
	PaintFx.circle(self, p + Vector2(0, -186), 8.0, INK)
	PaintFx.circle(self, p + Vector2(0, -186), 5.5, CHUR_WOOD)
	# the iron arm with a curl and a brace
	PaintFx.line(self, p + Vector2(6, -170), hang + Vector2(4, 0), INK, 6.0, true)
	PaintFx.line(self, p + Vector2(6, -170), hang + Vector2(4, 0), iron.lightened(0.25), 2.5, true)
	PaintFx.line(self, p + Vector2(8, -140), p + Vector2(26, -168), INK, 4.0, true)
	PaintFx.arc(self, hang + Vector2(8, -6), 6.0, -PI * 0.5, PI * 0.9, 10, INK, 3.0)
	# the chain and the lantern: a cap with a ring, 2 glowing panes, a base
	PaintFx.line(self, hang, lc + Vector2(0, -22), INK, 2.5, true)
	draw_set_transform(lc, swing, Vector2.ONE)
	var pane := Color(1.0, 0.86, 0.5, 0.95) if lit else Color("#2a2a36")
	PaintFx.colored_polygon(self, PackedVector2Array([Vector2(-14, -12), Vector2(14, -12), Vector2(11, 16), Vector2(-11, 16)]), pane)
	if lit:
		var f := 6.0 + 4.0 * k + sin(_anim * 9.0) * 1.5
		PaintFx.colored_polygon(self, PackedVector2Array([Vector2(-f * 0.5, 10), Vector2(0, 10 - f * 2.0), Vector2(f * 0.5, 10)]), Color(1, 0.98, 0.85))
	var frame := PackedVector2Array([Vector2(-14, -12), Vector2(14, -12), Vector2(11, 16), Vector2(-11, 16), Vector2(-14, -12)])
	PaintFx.polyline(self, frame, INK, 3.5, true)
	PaintFx.line(self, Vector2(0, -12), Vector2(0, 16), INK, 2.5)
	PaintFx.colored_polygon(self, PackedVector2Array([Vector2(-18, -12), Vector2(0, -24), Vector2(18, -12)]), iron)
	PaintFx.polyline(self, PackedVector2Array([Vector2(-18, -12), Vector2(0, -24), Vector2(18, -12), Vector2(-18, -12)]), INK, 3.0, true)
	PaintFx.arc(self, Vector2(0, -27), 4.0, 0.0, TAU, 10, INK, 2.5)
	PaintFx.rect(self, Rect2(-13, 16, 26, 6), iron)
	PaintFx.rect(self, Rect2(-13, 16, 26, 6), INK, false, 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if runner.state == "active":
		# the ward ring: faint dots, so it reads without a hard line across the art
		var rr := float(runner.kind_row.get("chur_r", 0.0))
		var dots := int(rr / 26.0)
		for i in dots + 1:
			var an := PI + PI * float(i) / maxf(dots, 1)
			PaintFx.circle(self, p + Vector2(cos(an), sin(an)) * rr, 2.0, Color(CHUR_FIRE if lit else MOON, 0.22))
	if _flare_t > 0.0:
		PaintFx.circle(self, p + Vector2(0, -80), 400.0 * (1.0 - _flare_t), Color(CHUR_FIRE, 0.4 * _flare_t))

## The painted lamp's texture for hp share `k`: out once drained, dying below
## LAMP_DYING_AT, else lit. Pure (tested).
static func lamp_art_path(k: float, out: bool) -> String:
	return LAMP_ART % ("out" if out else ("dying" if k < LAMP_DYING_AT else "lit"))

## The painted post at `p` (its foot), its light growing with `k` as the shapes did.
func _draw_lamp_art(tex: Texture2D, p: Vector2, k: float) -> void:
	var w := LAMP_H * tex.get_width() / float(tex.get_height())
	var glass := p + Vector2(0, -LAMP_H * (1.0 - LAMP_GLASS_Y))
	if not runner.lamp_out:
		PaintFx.circle(self, glass, float(runner.kind_row.get("light_r", 260.0)) * (0.35 + 0.65 * k), Color(CHUR_FIRE, 0.06))
		var f := 10.0 + 8.0 * k + sin(_anim * 9.0) * 2.0
		PaintFx.circle(self, glass, f * 1.8, Color(CHUR_FIRE, 0.18))
	draw_texture_rect(tex, Rect2(p.x - w * 0.5, p.y - LAMP_H, w, LAMP_H), false)
	if runner.state == "active":
		_draw_ward_ring(p, not runner.lamp_out)
	if _flare_t > 0.0:
		PaintFx.circle(self, p + Vector2(0, -80), 400.0 * (1.0 - _flare_t), Color(CHUR_FIRE, 0.4 * _flare_t))

## The ward ring: faint dots, so it reads without a hard line across the art.
func _draw_ward_ring(p: Vector2, lit: bool) -> void:
	var rr := float(runner.kind_row.get("chur_r", 0.0))
	var dots := int(rr / 26.0)
	for i in dots + 1:
		var an := PI + PI * float(i) / maxf(dots, 1)
		PaintFx.circle(self, p + Vector2(cos(an), sin(an)) * rr, 2.0, Color(CHUR_FIRE if lit else MOON, 0.22))

## Guard: the клады (small iron-bound chests) and the carry rings over them.
func _draw_items() -> void:
	for j in items.size():
		if gone[j]:
			continue
		var c := items[j]
		if _klad:
			var sz := _klad.get_size() * (46.0 / _klad.get_height())
			draw_texture_rect(_klad, Rect2(c + Vector2(-sz.x * 0.5, -sz.y + 2.0), sz), false)
		else:
			var body := Rect2(c.x - 26, c.y - 34, 52, 34)
			PaintFx.rect(self, body.grow(4), INK)
			PaintFx.rect(self, body, Color("#7a5230"))
			PaintFx.rect(self, Rect2(c.x - 26, c.y - 34, 52, 8), Color("#c9a24a"))
			PaintFx.rect(self, Rect2(c.x - 5, c.y - 24, 10, 10), Color("#c9a24a"))
		var g := carry[j] / maxf(0.1, float(runner.kind_row.get("grab_t", 2.5)))
		if g > 0.0:
			PaintFx.arc(self, c + Vector2(0, -18), 44.0, -PI * 0.5, -PI * 0.5 + TAU * g, 32, INK, 7.0)
			PaintFx.arc(self, c + Vector2(0, -18), 44.0, -PI * 0.5, -PI * 0.5 + TAU * g, 32, Color("#ff6a4a"), 3.0)

func _draw_banner() -> void:
	var line := _banner if _banner_t > 0.0 else ""
	match runner.win_rule():
		"survive":
			if runner.state == "active":
				line = ("%s  Лампа: %d с" if is_lamp() else "%s  Чур: %d с") % [line, ceili(maxf(0.0, float(runner.kind_row.get("survive", 30.0)) - runner.t))]
		"nest":
			if runner.state == "active" and nest and not nest.dead:
				line = "%s  Гнездо: %d" % [line, nest.hits_max - nest.hits]
		"hunt":
			if runner.state == "active":
				line = "%s  Беглец: %d с" % [line, ceili(maxf(0.0, float(runner.kind_row.get("time_max", 20.0)) - runner.t))]
		"keep":
			if runner.state == "active":
				line = "%s  Клад: %d из %d" % [line, gone.count(false), items.size()]
	if line.strip_edges() == "":
		return
	# Build check 2026-12-02: in world space the camera zoom blew this line up
	# past the screen edges and over the hero bars. It is a room-wide timer, so
	# it sits in screen space: centred, just under the HUD band, 1080p px.
	var view := get_viewport_rect().size
	var fs := UiFont.px(28)
	var y := WorldText.HUD_TOP_1080 * view.y / 1080.0 + fs
	draw_set_transform_matrix(get_global_transform_with_canvas().affine_inverse())
	WorldText.glow(self, Vector2(view.x * 0.1, y), Loc.t(line.strip_edges()), HORIZONTAL_ALIGNMENT_CENTER, view.x * 0.8, fs, MOON)
	draw_set_transform_matrix(Transform2D.IDENTITY)
