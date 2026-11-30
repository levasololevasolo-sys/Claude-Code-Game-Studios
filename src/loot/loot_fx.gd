## Loot you can see (design/gdd/loot-and-chests.md §3.1): glowing motes that
## burst out of a kill or a chest with a little physics, fall, bounce, then fly
## to the hero (a magnet), and a «+N углей» line over the hero when they land.
## Visual only: RunDirector credits the amount at once, the motes just show
## where it came from. One node per World (LootFx.of), drawn above the darkness
## (z Darkness.Z + 2) so loot reads in a dark cave; the brightest motes also
## light the darkness (group vfx_lights). Tables: assets/data/loot.json motes, popup.
class_name LootFx
extends Node2D

const NODE_NAME: String = "LootFx"
const Z: int = Darkness.Z + 2
## Darkness spots the motes may take (the shader holds 64 in all).
const MAX_SPOTS: int = 6

var world: World
## Live motes: {p, v, kind, res, col, size, t, home, n, floor_y}.
var motes: Array[Dictionary] = []
## Popups over the hero: {kind, n, t, col, word}.
var popups: Array[Dictionary] = []
## Motes that reached the hero (read by checks).
var collected: int = 0
var _cfg: Dictionary = {}
var _pop: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _chain: int = 0
var _chain_t: float = 0.0

## The LootFx of `w`, made on first use.
static func of(w: World) -> LootFx:
	if w == null:
		return null
	var n := w.get_node_or_null(NODE_NAME) as LootFx
	if n == null:
		n = LootFx.new()
		n.name = NODE_NAME
		n.world = w
		w.add_child(n)
	return n

func _ready() -> void:
	z_index = Z
	z_as_relative = false
	add_to_group(&"vfx_lights")
	var t := Tune.table("loot")
	_cfg = t.get("motes", {})
	_pop = t.get("popup", {})
	_rng.seed = 7177

## How many motes stand for `amount` of `kind` ("embers", "res", "cores").
static func mote_count(amount: int, kind: String, cfg: Dictionary) -> int:
	if amount <= 0:
		return 0
	var per := maxf(1.0, float((cfg.get("per_mote", {}) as Dictionary).get(kind, 1)))
	var mx := int((cfg.get("max_motes", {}) as Dictionary).get(kind, 8))
	return clampi(ceili(amount / per), 1, maxi(mx, 1))

## Splits `amount` over `n` motes (the first ones carry the remainder); sums to amount.
static func split(amount: int, n: int) -> Array[int]:
	var out: Array[int] = []
	if n <= 0:
		return out
	var each := amount / n
	var rest := amount - each * n
	for i in n:
		out.append(each + (1 if i < rest else 0))
	return out

## One magnet step: the velocity `v` of a mote at `p` turned toward `to` with
## acceleration `acc` for `dt`, capped at `vmax`.
static func home_step(p: Vector2, v: Vector2, to: Vector2, acc: float, vmax: float, dt: float) -> Vector2:
	var d := to - p
	var dir := d.normalized() if d.length() > 0.001 else Vector2.ZERO
	# Damp the sideways part so the mote does not orbit the hero.
	var along := dir * v.dot(dir)
	var side := v - along
	var nv := along + side * maxf(0.0, 1.0 - 6.0 * dt) + dir * acc * dt
	return nv.limit_length(vmax)

## Colour of a mote kind ("embers", "cores" or a resource id).
func colour_of(key: String) -> Color:
	return Color(String((_cfg.get("colour", {}) as Dictionary).get(key, "#ffffff")))

## Bursts `amount` of `kind` out of `at` (resource id `res` for kind "res";
## `word` = the popup's noun, e.g. «углей»). `floor_y` = where motes land (at.y
## when the burst sits on the ground). `power` scales the burst speed.
func burst(at: Vector2, kind: String, amount: int, res: String = "", word: String = "", power: float = 1.0, floor_y: float = NAN) -> void:
	var n := mote_count(amount, kind, _cfg)
	if n == 0:
		return
	var parts := split(amount, n)
	if kind == "embers":
		Audio.fx_embers_ms = Time.get_ticks_msec()
	var col := colour_of(res if kind == "res" else kind)
	var sp: Array = _cfg.get("speed", [180, 360])
	var spread := deg_to_rad(float(_cfg.get("spread_deg", 70)))
	var fy := at.y + float(_cfg.get("floor_drop", 8)) if is_nan(floor_y) else floor_y
	var sz := float((_cfg.get("size", {}) as Dictionary).get(kind, 4.0))
	for i in n:
		var a := -PI / 2.0 + _rng.randf_range(-spread, spread)
		var s := _rng.randf_range(float(sp[0]), float(sp[1])) * power
		motes.append({ "p": at, "v": Vector2(cos(a), sin(a)) * s, "kind": kind, "res": res, "col": col,
			"size": sz * _rng.randf_range(0.85, 1.2), "t": -_rng.randf_range(0.0, 0.12), "home": false,
			"n": parts[i], "floor_y": fy, "word": word })

func _hero_at() -> Vector2:
	var p := world.player if world else null
	if p == null or not is_instance_valid(p) or p.dead:
		return Vector2(NAN, NAN)
	return p.position - Vector2(0, Player.H * 0.55)

func _physics_process(dt: float) -> void:
	_chain_t = maxf(0.0, _chain_t - dt)
	if _chain_t <= 0.0:
		_chain = 0
	var hero := _hero_at()
	var g := float(_cfg.get("gravity", 1100))
	var bounce := float(_cfg.get("bounce", 0.35))
	var delay := float(_cfg.get("magnet_delay", 0.45))
	var acc := float(_cfg.get("magnet_accel", 3200))
	var vmax := float(_cfg.get("max_speed", 1500))
	var cr := float(_cfg.get("collect_r", 28))
	var life := float(_cfg.get("life", 4.0))
	var keep: Array[Dictionary] = []
	for m in motes:
		m.t = float(m.t) + dt
		if float(m.t) < 0.0:
			keep.append(m)
			continue
		var p: Vector2 = m.p
		var v: Vector2 = m.v
		if not is_nan(hero.x) and float(m.t) >= delay:
			m.home = true
		if bool(m.home) and not is_nan(hero.x):
			v = home_step(p, v, hero, acc, vmax, dt)
			p += v * dt
			if p.distance_to(hero) <= cr + v.length() * dt:
				_arrive(m)
				continue
		else:
			v.y += g * dt
			p += v * dt
			if p.y > float(m.floor_y) and v.y > 0.0:
				p.y = float(m.floor_y)
				v = Vector2(v.x * 0.6, -v.y * bounce)
		m.p = p
		m.v = v
		if float(m.t) < life:
			keep.append(m)
	motes = keep
	var live: Array[Dictionary] = []
	for pp in popups:
		pp.t = float(pp.t) + dt
		if float(pp.t) < float(_pop.get("life", 1.4)):
			live.append(pp)
	popups = live
	if not motes.is_empty() or not popups.is_empty():
		queue_redraw()
	elif _drawn:
		_drawn = false
		queue_redraw()

var _drawn: bool = false

## A mote reached the hero: sound (pitch climbs along a chain) and the popup.
func _arrive(m: Dictionary) -> void:
	collected += 1
	_chain = mini(_chain + 1, 12)
	_chain_t = 0.35
	var kind := String(m.kind)
	var sid := &"ember_pickup" if kind == "embers" else (&"heart_pickup" if kind == "cores" else &"res_pickup")
	if Audio.has_sound(sid):
		Audio.play(sid, -1, 1.0 + 0.04 * _chain)
	add_popup(kind if kind != "res" else String(m.res), int(m.n), m.col, String(m.word))

## Adds `n` to the popup of `key` (merged while it is young) or starts one.
func add_popup(key: String, n: int, col: Color, word: String) -> void:
	var merge := float(_pop.get("merge_t", 0.8))
	for pp in popups:
		if String(pp.kind) == key and float(pp.t) < merge:
			pp.n = int(pp.n) + n
			pp.t = minf(float(pp.t), 0.15)
			return
	popups.append({ "kind": key, "n": n, "t": 0.0, "col": col, "word": word, "row": popups.size() })

## The popup text: «+12 углей».
static func popup_text(n: int, word: String) -> String:
	return ("+%d %s" % [n, word]).strip_edges()

## The brightest motes light the darkness (Darkness, group vfx_lights).
func light_spots() -> Array[Vector4]:
	var out: Array[Vector4] = []
	if motes.is_empty():
		return out
	var step := maxi(1, motes.size() / MAX_SPOTS)
	var r := float(_cfg.get("light_r", 46))
	for i in range(0, motes.size(), step):
		var p: Vector2 = motes[i].p
		out.append(Vector4(p.x, p.y, r, 0.8))
		if out.size() >= MAX_SPOTS:
			break
	return out

func _draw() -> void:
	_drawn = not motes.is_empty() or not popups.is_empty()
	for m in motes:
		if float(m.t) < 0.0:
			continue
		var p: Vector2 = m.p
		var c: Color = m.col
		var s := float(m.size)
		var tw := 0.75 + 0.25 * sin(float(m.t) * 18.0 + p.x)
		var v: Vector2 = m.v
		if v.length() > 200.0:
			draw_line(p, p - v.normalized() * minf(26.0, v.length() * 0.025), Color(c, 0.45), s * 0.9)
		draw_circle(p, s * 3.2, Color(c, 0.14 * tw))
		draw_circle(p, s * 1.7, Color(c, 0.35 * tw))
		if String(m.kind) == "cores":
			_heart(p, s, c)
		elif String(m.kind) == "res":
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), c.lightened(0.25))
		else:
			draw_circle(p, s, c.lightened(0.35))
	if popups.is_empty():
		return
	var hero := _hero_at()
	if is_nan(hero.x):
		return
	var font := UiFont.get_font()
	var px := UiFont.px(int(_pop.get("px", 18)))
	var life := float(_pop.get("life", 1.4))
	var rise := float(_pop.get("rise", 46))
	for i in popups.size():
		var pp: Dictionary = popups[i]
		var k := float(pp.t) / life
		var a := clampf(1.0 - (k - 0.6) / 0.4, 0.0, 1.0)
		var y := hero.y - 70.0 - rise * k - i * (px + 4.0)
		var txt := popup_text(int(pp.n), Loc.t(String(pp.word)))
		var pos := Vector2(hero.x - 120.0, y)
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 240, px, 5, Color(0.02, 0.02, 0.03, 0.85 * a))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 240, px, Color(pp.col, a))

func _heart(p: Vector2, s: float, c: Color) -> void:
	draw_circle(p + Vector2(-s * 0.45, -s * 0.2), s * 0.55, c)
	draw_circle(p + Vector2(s * 0.45, -s * 0.2), s * 0.55, c)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 0.98, 0), p + Vector2(s * 0.98, 0), p + Vector2(0, s * 1.0)]), c)
