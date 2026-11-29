## «Казнь средой» (redesign plan СВ-3, Б-11): a broken (Надлом, Б-1) enemy
## killed next to the environment is executed by it. Thorns impale it and burst
## (the burst hurts the enemies around); a fire takes the thrown body and rings
## with flame that reveals the Навь creatures; bog water drowns it for double
## embers. Every execution has a hit-stop, a shake, a title popup and one short
## procedural animation of its type (comic ink look, no textures).
## Data: assets/data/executions.json. Enemy.hurt() calls try_execute() on the
## Добивание; the pure parts (distance, choice, ember multiplier) are static.
## This node is the effect itself: World holds it while it plays, then it frees.
class_name EnvExecution
extends Node2D

const INK: Color = Color("#0e0a08")
const TABLE: String = "executions"
const DEFAULTS: Dictionary = {
	"radius": 120.0, "order": ["thorns", "fire", "bog"], "hitstop": 0.12, "shake": 9.0,
	"flash": 0.25, "title_time": 1.4, "anim_time": 0.55, "types": {},
}

## Execution type id: "thorns", "fire" or "bog".
var type: String = ""
## Type row of executions.json.
var row: Dictionary = {}
## Common block of executions.json (DEFAULTS merged).
var cfg: Dictionary = DEFAULTS
## The executed body (freed by its own dissolve; checked before use).
var enemy: Enemy
var world: World
## Body start (feet) and the end of its motion (fire: the bowl).
var from: Vector2
var to: Vector2
## Seconds since the execution began.
var t: float = 0.0
var _burst_done: bool = false
var _seed: int = 0

## executions.json over the defaults (the "types" table kept whole).
static func config() -> Dictionary:
	var c := DEFAULTS.duplicate(true)
	c.merge(Tune.table(TABLE), true)
	return c

## Distance from `p` to a floor strip [left, left + width] at height floor_y. Pure.
static func strip_dist(p: Vector2, left: float, width: float, floor_y: float) -> float:
	var dx := maxf(0.0, maxf(left - p.x, p.x - (left + width)))
	return Vector2(dx, p.y - floor_y).length()

## The execution among candidates [{type, d, ...}]: the nearest with d <=
## radius; equal distances go by `order`. {} when none is near. Pure.
## Example: pick([{type:"bog", d:40}, {type:"fire", d:40}], 120, ["thorns","fire","bog"]) -> the fire one.
static func pick(cands: Array, radius: float, order: Array) -> Dictionary:
	var best: Dictionary = {}
	for c: Dictionary in cands:
		if float(c.d) > radius or not order.has(c.type):
			continue
		if best.is_empty() or float(c.d) < float(best.d) - 0.001 \
				or (absf(float(c.d) - float(best.d)) <= 0.001 and order.find(c.type) < order.find(best.type)):
			best = c
	return best

## Embers multiplier of a killed enemy (a drowned one carries meta ember_mult).
static func ember_mult(e: Object) -> float:
	return float(e.get_meta("ember_mult", 1.0)) if e and e.has_meta("ember_mult") else 1.0

## True when this enemy may be executed by the environment: not a boss (a boss
## has its own fairy-tale finisher, Б-1) and not an ice copy. Pure.
static func eligible(is_boss: bool, ice_copy: bool) -> bool:
	return not is_boss and not ice_copy

## The environment pieces near the body: thorn traps, fires, bog water.
static func gather(e: Enemy, c: Dictionary) -> Array:
	var out: Array = []
	var types: Dictionary = c.get("types", {})
	var p := e.position
	var r := float(c.radius)
	if types.has("thorns"):
		var kinds: Array = (types.thorns as Dictionary).get("trap_kinds", ["thorns", "spikes"])
		for n in e.get_tree().get_nodes_in_group(Trap.GROUP):
			var tr := n as Trap
			if tr and kinds.has(tr.kind):
				out.append({ "type": "thorns", "d": strip_dist(p, tr.position.x, tr.width, tr.position.y), "node": tr,
					"at": Vector2(clampf(p.x, tr.position.x, tr.position.x + tr.width), tr.position.y) })
	if types.has("fire"):
		for n in e.get_tree().get_nodes_in_group(Brazier.GROUP):
			var bz := n as Brazier
			if bz:
				out.append({ "type": "fire", "d": p.distance_to(bz.position), "node": bz, "at": bz.position })
	if types.has("bog") and e.world and e.world.level_room:
		var lr := e.world.level_room
		# Feet points across the radius, nearest first.
		for i in 5:
			var off := r * float([0, -1, 1, -2, 2][i]) / 2.0
			if lr.in_bog(p + Vector2(off, 0.0)):
				out.append({ "type": "bog", "d": absf(off), "at": p + Vector2(off, 0.0) })
				break
	return out

## Executes `e` by the nearest environment, if any (called by Enemy.hurt on the
## Добивание, before died/enemy_killed are emitted). Returns the type or "".
static func try_execute(e: Enemy) -> String:
	if e == null or e.world == null or not e.is_inside_tree() or not eligible(e.boss, e.ice_copy):
		return ""
	var c := config()
	var best := pick(gather(e, c), float(c.radius), c.order)
	if best.is_empty():
		return ""
	var fx := EnvExecution.new()
	fx.type = String(best.type)
	fx.row = (c.types as Dictionary).get(fx.type, {})
	fx.cfg = c
	fx.enemy = e
	fx.world = e.world
	fx.from = e.position
	fx.to = best.at
	fx._seed = e.get_instance_id()
	fx.position = e.position
	match fx.type:
		"fire":
			var bz := best.node as Brazier
			bz.light()
			fx.to = bz.position - Vector2(0, 30)
			var life := float(fx.row.get("ring_time", 5.0))
			e.world.nav_light.sparks.append({ "p": bz.position - Vector2(0, 30), "r": float(fx.row.get("ring_r", 320.0)), "t": life, "life": life })
		"bog":
			e.set_meta("ember_mult", float(fx.row.get("ember_mult", 2.0)))
			fx.to = e.position + Vector2(0, float(fx.row.get("sink", 46.0)))
		"thorns":
			fx.to = e.position - Vector2(0, float(fx.row.get("lift", 22.0)))
	e.world.add_child(fx)
	e.world.request_hitstop(float(c.hitstop))
	e.world.add_shake(float(c.shake))
	e.world.add_flash(float(c.flash))
	Audio.play_at(StringName(String(fx.row.get("sound", "ward_break"))), e.position)
	return fx.type

func _ready() -> void:
	z_as_relative = false
	z_index = Darkness.Z + 1

## Seconds the effect lives.
func life() -> float:
	return maxf(float(cfg.title_time), float(cfg.anim_time) + 0.8)

func _process(dt: float) -> void:
	t += dt
	var k := clampf(t / maxf(float(cfg.anim_time), 0.01), 0.0, 1.0)
	if enemy and is_instance_valid(enemy):
		if type == "fire":
			# Thrown: a parabola into the bowl.
			var p := from.lerp(to, k)
			p.y -= sin(k * PI) * 90.0
			enemy.position = p
		else:
			enemy.position = from.lerp(to, 1.0 - pow(1.0 - k, 3.0))
	if type == "thorns" and not _burst_done and t > 0.0:
		_burst_done = true
		_burst()
	if t >= life():
		queue_free()
	queue_redraw()

## The thorn burst: a WALL hit on every other living enemy within burst_r.
func _burst() -> void:
	var r := float(row.get("burst_r", 160.0))
	var dmg := float(row.get("burst_dmg", 18.0))
	for n in get_tree().get_nodes_in_group("enemies"):
		var o := n as Enemy
		if o == null or o == enemy or o.dead or o.position.distance_to(from) > r:
			continue
		var h := Hit.make(Hit.Kind.WALL, dmg, from.x, 0.0)
		h.source = self
		o.hurt(h)

func _col() -> Color:
	return Color(String(row.get("color", "#ffffff")))

func _draw() -> void:
	var k := clampf(t / maxf(float(cfg.anim_time), 0.01), 0.0, 1.0)
	var fade := clampf((life() - t) / 0.4, 0.0, 1.0)
	match type:
		"thorns":
			_draw_thorns(k, fade)
		"fire":
			_draw_fire(k, fade)
		"bog":
			_draw_bog(k, fade)
	_draw_title(fade)

## Ink-outlined triangle (base centre `b`, tip `tip`, half width `hw`).
func _spike(b: Vector2, tip: Vector2, hw: float, col: Color) -> void:
	var n := (tip - b).normalized().orthogonal() * hw
	var pts := PackedVector2Array([b - n, tip, b + n])
	draw_colored_polygon(pts, col)
	draw_polyline(PackedVector2Array([b - n, tip, b + n, b - n]), Color(INK, col.a), 3.0)

func _draw_thorns(k: float, fade: float) -> void:
	var col := _col()
	col.a = fade
	var base := to_local(Vector2(from.x, from.y + 2.0))
	# Thorns shoot up through the body.
	for i in 5:
		var x := (float(i) - 2.0) * 11.0
		var hgt := (60.0 + 18.0 * float((i * 7 + _seed) % 3)) * minf(1.0, k * 2.5)
		_spike(base + Vector2(x, 0), base + Vector2(x * 0.6, -hgt), 6.0, col)
	# The burst: shards fly out to burst_r.
	var r := float(row.get("burst_r", 160.0)) * (1.0 - pow(1.0 - k, 2.0))
	for i in 10:
		var a := TAU * float(i) / 10.0 + 0.3
		var d := Vector2.from_angle(a)
		_spike(base + Vector2(0, -30) + d * r * 0.7, base + Vector2(0, -30) + d * r, 4.0, Color(col, fade * (1.0 - k * 0.5)))

func _draw_fire(k: float, fade: float) -> void:
	var c := to_local(to)
	var col := _col()
	if k < 1.0:
		# The throw's arc trail.
		for i in 6:
			var q := k - float(i) * 0.06
			if q <= 0.0:
				continue
			var p := from.lerp(to, q)
			p.y -= sin(q * PI) * 90.0
			draw_circle(to_local(p), 7.0 - i, Color(col, 0.7 - i * 0.1))
		return
	# Flame ring, opening out from the bowl.
	var after := t - float(cfg.anim_time)
	var r := float(row.get("ring_r", 320.0)) * clampf(after / 0.35, 0.0, 1.0)
	draw_arc(c, r, 0.0, TAU, 64, Color(INK, 0.8 * fade), 10.0)
	draw_arc(c, r, 0.0, TAU, 64, Color(col, 0.85 * fade), 5.0)
	for i in 18:
		var a := TAU * float(i) / 18.0 + t * 0.8
		var d := Vector2.from_angle(a)
		var hgt := 22.0 + 10.0 * sin(t * 9.0 + i)
		_spike(c + d * r, c + d * (r + hgt), 6.0, Color(col.lightened(0.2), fade))
	_spike(c + Vector2(0, 10), c + Vector2(0, -70 - 10.0 * sin(t * 12.0)), 18.0, Color(col, fade))

func _draw_bog(k: float, fade: float) -> void:
	var c := to_local(Vector2(from.x, from.y))
	var col := _col()
	for i in 3:
		var q := fmod(k * 1.2 + float(i) * 0.33, 1.0) if t < float(cfg.anim_time) + 0.5 else 1.0
		var rx := 20.0 + 80.0 * q
		_ellipse(c, rx, rx * 0.25, Color(col, (1.0 - q) * fade))
	for i in 6:
		var bx := (float((i * 37 + _seed) % 60) - 30.0)
		var by := -fmod(t * 60.0 + float(i) * 13.0, 40.0)
		draw_circle(c + Vector2(bx, by), 4.0, Color(INK, 0.7 * fade))
		draw_circle(c + Vector2(bx, by), 2.5, Color(col.lightened(0.3), 0.8 * fade))
	# The doubled embers: «×2» sparks rising.
	for i in 2:
		var ey := -40.0 - 70.0 * k - float(i) * 18.0
		draw_circle(c + Vector2(-14.0 + 28.0 * i, ey), 6.0, Color(INK, fade))
		draw_circle(c + Vector2(-14.0 + 28.0 * i, ey), 4.0, Color(1.0, 0.55, 0.2, fade))

func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 33:
		var a := TAU * float(i) / 32.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, Color(INK, col.a), 6.0)
	draw_polyline(pts, col, 3.0)

## The execution's name over the spot, popping in.
func _draw_title(fade: float) -> void:
	var txt := String(row.get("title", ""))
	if txt == "" or t > float(cfg.title_time):
		return
	var font: Font = ThemeDB.fallback_font
	var a := clampf((float(cfg.title_time) - t) / 0.3, 0.0, 1.0) * fade
	var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - t / 0.15)
	var size := int(34.0 * pop)
	var y := to_local(from).y - (enemy.h if enemy and is_instance_valid(enemy) else 60.0) - 120.0 - t * 14.0
	draw_string_outline(font, Vector2(-260, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 520, size, 9, Color(INK, a))
	draw_string(font, Vector2(-260, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 520, size, Color(_col().lightened(0.35), a))
