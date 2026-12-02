## The look of the hero's secondary weapons (user 2026-12-01 «анимации и
## снаряды доп оружия все переделать и убрать затычки»). Painted pieces cut and
## painted by tools/asset-pipeline/navart/sub_fx.py into assets/art/fx/hero_sub/
## (registry hero_sub.json), and the one-off effects the shots leave: a painted
## pop, the lightning of Жезл-перескок, the blast of the powder pot with its
## shards, the gust of Свирель Стрибога, the ring of Навий колокол, a shot stuck
## in a wall. Same rules as the boss shots (design/art/boss-attack-style.md):
## a dark soft shade under the shot, a glow and a short fading trail in the
## hero's own colour (gold, never the red of a threat), a hot core, painted art
## on top; bursts swell, settle and dissolve (BossFx.envelope) with an impact
## under them (BossFx.impact). Sizes and times: vfx.json "hero_sub". Visual only.
class_name SubFx
extends RefCounted

const JSON_PATH: String = "res://assets/art/fx/hero_sub/hero_sub.json"
const MID: Vector2 = Vector2(0.5, 0.5)
## Bottom centre: things standing on the floor.
const FOOT: Vector2 = Vector2(0.5, 1.0)

## Painted piece a flying shot of weapon `id` shows (subweapons.json ids).
const SHOT_PIECE: Dictionary = { "bow": "arrow", "crossbow": "bolt", "javelin": "javelin", "sling": "stone",
	"totem": "ember", "axes": "axe", "bomb": "pot" }
## Piece the hero holds while he throws / shoots weapon `id`.
const HELD_PIECE: Dictionary = { "bow": "bow", "crossbow": "crossbow", "javelin": "javelin", "sling": "sling",
	"axes": "axe", "bomb": "pot", "beartrap": "trap_shut", "spikes": "spikes_low", "totem": "idol",
	"boltwand": "wand", "windflute": "flute", "navbell": "bell" }
## Held the whole throw (shot from the hand), not let go at the release.
const KEPT: Array[String] = ["bow", "crossbow", "sling", "boltwand", "windflute", "navbell"]

const DEFAULTS: Dictionary = {
	"gold": "#ffd27a", "shade_a": 0.42, "halo_k": 1.6, "trail_s": 0.07, "pulse": 0.08,
	"len": { "arrow": 72, "bolt": 58, "javelin": 110, "stone": 26, "ember": 30, "axe": 46, "pot": 32 },
	"held_len": { "bow": 46, "crossbow": 46, "javelin": 70, "sling": 34, "axe": 30, "pot": 22, "trap_shut": 30,
		"spikes_low": 34, "idol": 28, "wand": 84, "flute": 34, "bell": 26 },
	"trap_w": 70, "spike_h": 48, "idol_h": 112, "rise": 0.14, "sink": 0.25,
	"hit_px": 46, "stuck_time": 0.7, "blast_px": 1.9, "shards": 5, "zap_time": 0.32, "zap_flick": 0.045,
	"wand_time": 0.65, "wand_thrust": 0.22, "wand_grip": 0.62, "hop_delay": 0.075, "fizzle_k": 0.75,
	"zap_thick": 0.75, "orb_px": 46, "zap_tint": "#bfe2ff",
	"gust_swirls": 6, "gust_leaves": 8, "gust_time": 0.45, "bell_time": 0.6, "bell_px": 58, "ring_time": 0.45,
}

static var _reg: Dictionary = {}
static var _tex: Dictionary = {}
static var _add: CanvasItemMaterial

## vfx.json "hero_sub" over DEFAULTS (nested dicts merged one level down).
static func cfg() -> Dictionary:
	var d := DEFAULTS.duplicate(true)
	var v: Variant = Tune.table("vfx").get("hero_sub", {}) if Tune.data else {}
	if v is Dictionary:
		for k: String in v:
			if d.get(k) is Dictionary and v[k] is Dictionary:
				(d[k] as Dictionary).merge(v[k], true)
			elif not k.begins_with("_"):
				d[k] = v[k]
	return d

static func f(key: String) -> float:
	return float(cfg().get(key, 0.0))

## The hero's light colour (vfx.json hero_sub.gold).
static func gold() -> Color:
	return Color(String(cfg().get("gold", "#ffd27a")))

## Registry row of piece `name`, {} when none.
static func row(name: String) -> Dictionary:
	if _reg.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH)) if FileAccess.file_exists(JSON_PATH) else null
		_reg = d if d is Dictionary else { "_": "" }
	var r: Variant = _reg.get(name, {})
	return r if r is Dictionary else {}

static func tex(name: String) -> Texture2D:
	var p := String(row(name).get("path", ""))
	if p == "":
		return null
	if not _tex.has(p):
		_tex[p] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _tex[p]

static func has(name: String) -> bool:
	return tex(name) != null

## Additive blend, shared.
static func add_mat() -> CanvasItemMaterial:
	if _add == null:
		_add = CanvasItemMaterial.new()
		_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add

## Game length px (long side) of a flying piece, from vfx.json hero_sub.len.
static func shot_len(piece: String) -> float:
	return float((cfg().get("len", {}) as Dictionary).get(piece, 40.0))

## Long side px of a piece held in the hand.
static func held_len(piece: String) -> float:
	return float((cfg().get("held_len", {}) as Dictionary).get(piece, 30.0))

## Draws `name` with point `anchor` (0..1 of the file) at `at`, its long side
## `length` px, turned by `rot`, mirrored across its long axis when `flip`.
## False when the piece is missing.
static func draw_piece(c: CanvasItem, name: String, at: Vector2, length: float, rot: float = 0.0,
		flip: bool = false, mod: Color = Color.WHITE, anchor: Vector2 = MID) -> bool:
	var t := tex(name)
	if t == null:
		return false
	var sz := t.get_size()
	var k := length / maxf(maxf(sz.x, sz.y), 1.0)
	c.draw_set_transform(at, rot, Vector2(k, -k if flip else k))
	c.draw_texture(t, -sz * anchor, mod)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

## Like draw_piece, but only the top `show` (0..1) of the piece above `at`
## (the foot): a thing rising out of the floor or sinking back in.
static func draw_rising(c: CanvasItem, name: String, at: Vector2, height: float, show: float, mod: Color = Color.WHITE, flip_x: bool = false) -> bool:
	var t := tex(name)
	if t == null or show <= 0.0:
		return false
	var sz := t.get_size()
	var k := height / maxf(sz.y, 1.0)
	var hs := sz.y * clampf(show, 0.0, 1.0)
	c.draw_set_transform(at, 0.0, Vector2(-k if flip_x else k, k))
	c.draw_texture_rect_region(t, Rect2(-sz.x / 2.0, -hs, sz.x, hs), Rect2(0, 0, sz.x, hs), mod)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

## Angle and mirror of a piece facing right flying along `v` (an arrow flying
## left is mirrored, never upside down). Pure.
static func turn_for(v: Vector2) -> Vector2:
	if v.length_squared() < 0.0001:
		return Vector2(0.0, 0.0)
	return Vector2(v.angle(), 1.0 if v.x < 0.0 else 0.0)

## Alpha of a placed thing (trap, spikes, idol) that rises over `rise` s and
## sinks over its last `sink` s: (shown part 0..1, alpha). Pure.
static func rise_sink(age: float, life_left: float, rise: float, sink: float) -> Vector2:
	var up := clampf(age / maxf(rise, 0.001), 0.0, 1.0)
	up = 1.0 - pow(1.0 - up, 3.0)
	var down := clampf(life_left / maxf(sink, 0.001), 0.0, 1.0)
	return Vector2(minf(up, 0.35 + 0.65 * down), down)

## Where the world-space effects go: the hero's world, else his parent.
static func layer(hero: Node) -> Node:
	if hero == null or not is_instance_valid(hero):
		return null
	var w: Variant = hero.get("world")
	if w is Node and is_instance_valid(w):
		return w
	return hero.get_parent()

# ---------------- one-off effects ----------------

## A painted pop at `at`: swells, settles, dissolves (BossFx.envelope).
static func pop(parent: Node, name: String, at: Vector2, size: float, life: float, rot: float = 0.0,
		glow: bool = false, tint: Color = Color.WHITE, anchor: Vector2 = MID) -> Node2D:
	if parent == null or not has(name):
		return null
	var p := Pop.new()
	p.piece = name
	p.size = size
	p.life = life
	p.rotation = rot
	p.tint = tint
	p.anchor = anchor
	p.position = at
	if glow:
		p.material = add_mat()
	parent.add_child(p)
	return p

## The golden spark of a hit on an enemy (or a wall, `heavy` bigger).
static func hit_spark(parent: Node, at: Vector2, dir: Vector2, heavy: bool = false) -> void:
	var px := f("hit_px") * (1.4 if heavy else 1.0)
	var n := int(absf(at.x * 0.37 + at.y * 0.11)) % 3
	pop(parent, "spark_%d" % n, at, px, 0.26, dir.angle(), true, gold())

## A shot stuck where it stopped (arrow, bolt, javelin in a wall or the floor):
## it shivers once and fades.
static func stuck(parent: Node, name: String, at: Vector2, length: float, v: Vector2) -> Node2D:
	if parent == null or not has(name):
		return null
	var s := Stuck.new()
	s.piece = name
	s.length = length
	var tf := turn_for(v)
	s.rot = tf.x
	s.flip = tf.y > 0.5
	s.life = f("stuck_time")
	s.position = at
	parent.add_child(s)
	return s

## The powder pot's blast: a fiery painted burst, smoke rolling out, the pot's
## shards flying, a hot ring of light, the impact flash and floor mark.
static func blast(parent: Node, at: Vector2, r: float) -> void:
	if parent == null:
		return
	var px := r * f("blast_px")
	pop(parent, "blast", at + Vector2(0, -r * 0.2), px, 0.42, 0.0, true)
	pop(parent, "smoke_0", at + Vector2(0, 6), px * 1.05, 0.8, 0.0, false, Color(1, 1, 1, 0.9), FOOT)
	ring(parent, at + Vector2(0, -r * 0.15), r, Color(1.0, 0.7, 0.35), 0.35)
	BossFx.impact(parent, at, { "kind": "fire", "col": "#ff9a3c", "size": r * 1.1 })
	var sh := Shards.new()
	sh.position = at + Vector2(0, -10)
	sh.n = int(f("shards"))
	sh.speed = r * 4.0
	parent.add_child(sh)

## A ring of light from `at` out to `r` over `life` s.
static func ring(parent: Node, at: Vector2, r: float, col: Color, life: float) -> Node2D:
	if parent == null or not has("ring_glow"):
		return null
	var g := RingFx.new()
	g.r = r
	g.col = col
	g.life = life
	g.position = at
	g.material = add_mat()
	parent.add_child(g)
	return g

## Lightning from `a` to `b` (world px), flickering, with a spark at `b`.
static func zap(parent: Node, a: Vector2, b: Vector2) -> Node2D:
	if parent == null or not has("lightning_0"):
		return null
	var z := Zap.new()
	z.a = a
	z.b = b
	z.life = f("zap_time")
	z.material = add_mat()
	parent.add_child(z)
	pop(parent, "spark_1", b, f("hit_px") * 1.2, 0.28, (b - a).angle(), true, Color(0.75, 0.88, 1.0))
	return z

## Жезл-перескок in the hand at `k` (0..1 of wand_time) of the cast, in the
## hero's local space: {at: grip point, rot: draw_piece angle of the upright
## wand art, tip: the glowing orb, dir: where the orb points}. The wand starts
## raised over the shoulder, whips forward until the orb points along `d` at
## wand_thrust (the bolt leaves then), holds there trembling while the bolt
## hops, and droops at the end. `ln` = wand length px. Pure.
static func wand_pose(k: float, d: Vector2, face: int, ln: float) -> Dictionary:
	var th := maxf(f("wand_thrust"), 0.01)
	var fwd := d.normalized() if d.length_squared() > 0.0001 else Vector2(face, 0)
	var raised := Vector2(-0.4 * face, -1.0).normalized()
	var a_up := raised.angle()
	var a_fwd := fwd.angle()
	var at_up := Vector2(2.0 * face, -84.0)
	var at_fwd := Vector2(24.0 * face, -58.0) + fwd * 8.0
	var a: float
	var at: Vector2
	if k < th:
		var e := pow(clampf(k / th, 0.0, 1.0), 1.6)  # a whip: slow start, fast end
		a = lerp_angle(a_up, a_fwd, e)
		at = at_up.lerp(at_fwd, e)
	else:
		var after := k - th
		# a kick back from the release, then a small tremble while it holds
		var kick := exp(-after * 30.0) * 7.0
		at = at_fwd - fwd * kick + Vector2(0, sin(k * 70.0) * 1.2)
		a = a_fwd + sin(k * 55.0) * 0.03 * face
		if k > 0.8:
			a = lerp_angle(a, Vector2(fwd.x, 1.2).angle(), smoothstep(0.8, 1.0, k) * 0.5)
	var dir := Vector2.from_angle(a)
	var g := f("wand_grip")
	# the orb sits ~8% down from the top of the art
	return { "at": at, "rot": a + PI / 2.0, "tip": at + dir * ln * (g - 0.08), "dir": dir }

## Жезл-перескок's cast: the orb's glow, then a bolt hopping from the wand tip
## to each of `targets` in turn (hop_delay apart), calling `on_hit(enemy)` as
## it reaches one; with no target, a bolt out along `dir` to `fizzle_len` px
## that crackles off into the air. Follows the hero. Null without a layer.
static func chain(parent: Node, hero: Node2D, dir: Vector2, targets: Array[Enemy], on_hit: Callable, fizzle_len: float) -> Node2D:
	if parent == null or hero == null or not has("lightning_0"):
		return null
	var c := ChainFx.new()
	c.hero = hero
	c.dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector2(1, 0)
	c.face = int(hero.get("face")) if hero.get("face") != null else 1
	c.targets = targets
	c.on_hit = on_hit
	c.fizzle_len = fizzle_len
	c.material = add_mat()
	parent.add_child(c)
	return c

## Свирель Стрибога: painted wind swirls and leaves blown out from `at` to `r`.
static func gust(parent: Node, at: Vector2, r: float) -> Node2D:
	if parent == null or not has("leaf"):
		return null
	var g := Gust.new()
	g.r = r
	g.life = f("gust_time")
	g.position = at
	parent.add_child(g)
	var g2 := ring(parent, at + Vector2(0, -Player.H * 0.4), r, Color(0.7, 0.85, 0.9), f("gust_time"))
	if g2:
		(g2 as RingFx).strength = 0.35
	return g

## Навий колокол: the bell rings over the hero's head, rings of sound and
## light go out to `r`.
static func bell(parent: Node, hero: Node2D, r: float) -> Node2D:
	if parent == null or hero == null or not has("bell"):
		return null
	var b := BellFx.new()
	b.hero = hero
	b.life = f("bell_time")
	b.position = hero.position + Vector2(0, -Player.H * 2.35)
	parent.add_child(b)
	var c := hero.position + Vector2(0, -Player.H * 0.5)
	for i in 3:
		var g := ring(parent, c, r * (0.7 + 0.15 * i), Color(0.75, 0.95, 0.75), f("ring_time") + 0.08 * i)
		if g:
			(g as RingFx).delay = 0.07 * i
			(g as RingFx).strength = 0.45 - 0.1 * i
	return b

# ---------------- the effect nodes ----------------

## A painted piece that swells, settles and dissolves once.
class Pop extends Node2D:
	var piece: String = ""
	var size: float = 40.0
	var life: float = 0.3
	var tint: Color = Color.WHITE
	var anchor: Vector2 = SubFx.MID
	var t: float = 0.0

	func _ready() -> void:
		z_index = 2

	func _process(dt: float) -> void:
		t += dt
		if t >= life:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var env := BossFx.envelope(t / maxf(life, 0.01))
		SubFx.draw_piece(self, piece, Vector2.ZERO, size * env.x, 0.0, false, Color(tint, tint.a * env.y), anchor)

## A shot stopped in a wall or the floor: a shiver, then it fades.
class Stuck extends Node2D:
	var piece: String = ""
	var length: float = 50.0
	var rot: float = 0.0
	var flip: bool = false
	var life: float = 0.7
	var t: float = 0.0

	func _process(dt: float) -> void:
		t += dt
		if t >= life:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var shiver := sin(t * 70.0) * 0.06 * maxf(0.0, 1.0 - t / 0.18)
		var a := 1.0 if t < life * 0.5 else 1.0 - (t - life * 0.5) / (life * 0.5)
		# sunk a fifth of its length into what stopped it
		var back := Vector2(cos(rot), sin(rot)) * length * 0.2
		SubFx.draw_piece(self, piece, -back, length, rot + shiver, flip, Color(1, 1, 1, a))

## Shards of the pot, thrown up and out, spinning, falling, fading.
class Shards extends Node2D:
	var n: int = 5
	var speed: float = 400.0
	var t: float = 0.0
	var _bits: Array = []
	const LIFE: float = 0.8

	func _ready() -> void:
		z_index = 2
		for i in n:
			var a := -PI * 0.5 + (float(i) / maxf(n - 1, 1) - 0.5) * 2.4
			var s := speed * (0.7 + 0.3 * float((i * 7) % 5) / 4.0)
			_bits.append({ "p": Vector2.ZERO, "v": Vector2(cos(a), sin(a)) * s, "r": float(i), "w": (i % 2 * 2 - 1) * (8.0 + i), "k": i % 3 })

	func _process(dt: float) -> void:
		t += dt
		if t >= LIFE:
			queue_free()
			return
		for b: Dictionary in _bits:
			b.v = (b.v as Vector2) + Vector2(0, 1500.0) * dt
			b.p = (b.p as Vector2) + (b.v as Vector2) * dt
			b.r = float(b.r) + float(b.w) * dt
		queue_redraw()

	func _draw() -> void:
		var a := 1.0 - maxf(0.0, (t - LIFE * 0.6) / (LIFE * 0.4))
		for b: Dictionary in _bits:
			SubFx.draw_piece(self, "shard_%d" % int(b.k), b.p, 16.0, float(b.r), false, Color(1, 1, 1, a))

## A soft ring of light spreading out (additive).
class RingFx extends Node2D:
	var r: float = 100.0
	var col: Color = Color.WHITE
	var life: float = 0.4
	var delay: float = 0.0
	## Peak alpha (a bright ring hides what it hits).
	var strength: float = 0.8
	var t: float = 0.0

	func _process(dt: float) -> void:
		t += dt
		if t >= life + delay:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := clampf((t - delay) / maxf(life, 0.01), 0.0, 1.0)
		if t < delay:
			return
		var rr := r * (0.25 + 0.75 * (1.0 - pow(1.0 - k, 2.5)))
		var a := strength * (1.0 - k) * minf(1.0, k * 6.0 + 0.2)
		var tx := SubFx.tex("ring_glow")
		var s := rr * 2.0 / 0.86 / maxf(tx.get_width(), 1)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s * 0.55))
		draw_texture(tx, -tx.get_size() / 2.0, Color(col, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Lightning between two points: a painted bolt strip stretched along the
## segment, a new strip every zap_flick s, glowing, gone in zap_time.
class Zap extends Node2D:
	var a: Vector2
	var b: Vector2
	var life: float = 0.22
	var t: float = 0.0

	func _ready() -> void:
		z_index = 3

	func _process(dt: float) -> void:
		t += dt
		if t >= life:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var i := int(t / maxf(SubFx.f("zap_flick"), 0.01)) % 4
		var tx := SubFx.tex("lightning_%d" % i)
		var d := b - a
		var k := clampf(t / life, 0.0, 1.0)
		var al := 1.0 if k < 0.5 else 1.0 - (k - 0.5) * 2.0
		var sx := d.length() / maxf(tx.get_width(), 1)
		var thick := 0.55 + 0.25 * sin(t * 90.0)
		draw_set_transform(a, d.angle(), Vector2(sx, thick * (1.0 if i % 2 == 0 else -1.0)))
		draw_texture(tx, Vector2(0, -tx.get_height() / 2.0), Color(1, 1, 1, al))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Wind swirls and leaves blown out in a fan around the hero.
class Gust extends Node2D:
	var r: float = 300.0
	var life: float = 0.45
	var t: float = 0.0

	func _ready() -> void:
		z_index = 2

	func _process(dt: float) -> void:
		t += dt
		if t >= life:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := clampf(t / life, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 2.0)
		var al := 1.0 - smoothstep(0.55, 1.0, k)
		var n := int(SubFx.f("gust_swirls"))
		var wind := SubFx.tex("wind")
		for i in n:
			var ang := -PI + PI * (float(i) + 0.5) / float(n)  # upper half and the sides
			var dir := Vector2(cos(ang), sin(ang) * 0.6)
			var at := dir * r * (0.25 + 0.7 * e) + Vector2(0, -Player.H * 0.5)
			var ln := r * 0.26 * (0.7 + 0.5 * e)
			if wind:
				var flip := dir.x < 0.0
				var tf := SubFx.turn_for(dir)
				SubFx.draw_piece(self, "wind", at, ln, tf.x, flip, Color(0.85, 1.0, 1.0, al * 0.6))
		var leaves := int(SubFx.f("gust_leaves"))
		for i in leaves:
			var ang2 := -PI + PI * float(i * 5 % leaves + 0.5) / float(leaves)
			var at2 := Vector2(cos(ang2), sin(ang2) * 0.7) * r * (0.1 + 1.0 * e) + Vector2(0, -Player.H * 0.5 - 30.0 * sin(k * PI))
			SubFx.draw_piece(self, "leaf", at2, 22.0, t * (12.0 + i) * (1 if i % 2 == 0 else -1), false, Color(1, 1, 1, al))

## The bell over the hero's head: drops in, swings, a glow pulses, dissolves.
class BellFx extends Node2D:
	var hero: Node2D
	var life: float = 0.6
	var t: float = 0.0

	func _ready() -> void:
		z_index = 3

	func _process(dt: float) -> void:
		t += dt
		if t >= life:
			queue_free()
			return
		if hero and is_instance_valid(hero):
			position = hero.position + Vector2(0, -Player.H * 2.35)
		queue_redraw()

	func _draw() -> void:
		var k := clampf(t / life, 0.0, 1.0)
		var env := BossFx.envelope(k)
		var swing := sin(t * 26.0) * 0.32 * (1.0 - k)
		var px := SubFx.f("bell_px") * env.x
		var dot := Atmosphere.dot()
		draw_set_transform(Vector2(0, px * 0.2), 0.0, Vector2.ONE * px * 2.4 / 64.0)
		draw_texture(dot, -Vector2(32, 32), Color(0.55, 1.0, 0.85, 0.45 * env.y * (0.7 + 0.3 * sin(t * 40.0))))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# hung from its crown: turn around the top
		SubFx.draw_piece(self, "bell", Vector2.ZERO, px, swing, false, Color(1, 1, 1, env.y), Vector2(0.5, 0.0))

## Жезл-перескок's cast (SubFx.chain). World space, additive.
class ChainFx extends Node2D:
	var hero: Node2D
	var dir: Vector2 = Vector2(1, 0)
	var face: int = 1
	var targets: Array[Enemy] = []
	var on_hit: Callable
	var fizzle_len: float = 200.0
	var t: float = 0.0
	## Points the bolt has reached (the first is the tip at the release); the
	## enemies' are followed while they live.
	var _pts: Array[Vector2] = []
	var _who: Array = []
	var _born: Array[float] = []
	var _released: bool = false
	var _end: float = 1.0
	var _ln: float = 84.0
	var _wt: float = 0.6
	var _lead: float = 0.1
	var _hop: float = 0.075
	var _zt: float = 0.32
	var _tint: Color = Color(0.75, 0.88, 1.0)

	func _ready() -> void:
		z_index = 3
		_ln = SubFx.held_len("wand")
		_wt = SubFx.f("wand_time")
		_lead = _wt * SubFx.f("wand_thrust")
		_hop = SubFx.f("hop_delay")
		_zt = SubFx.f("zap_time")
		_tint = Color(String(SubFx.cfg().get("zap_tint", "#bfe2ff")))
		_end = maxf(_wt, _lead + _hop * maxf(targets.size() - 1, 0) + _zt + 0.12)

	func _tip() -> Vector2:
		if hero and is_instance_valid(hero):
			return hero.position + SubFx.wand_pose(minf(t / maxf(_wt, 0.01), 1.0), dir, face, _ln).tip
		return _pts[0] if not _pts.is_empty() else Vector2.ZERO

	func _process(dt: float) -> void:
		t += dt
		if t >= _lead and not _released:
			_released = true
			_pts.append(_tip())
			_who.append(null)
			_born.append(t)
			var lay := get_parent()
			SubFx.pop(lay, "spark_1", _pts[0], SubFx.f("hit_px") * 1.1, 0.22, dir.angle(), true, _tint)
			if targets.is_empty():
				var end := _pts[0] + dir * fizzle_len
				_pts.append(end)
				_who.append(null)
				_born.append(t)
				SubFx.pop(lay, "spark_2", end, SubFx.f("hit_px") * 1.3, 0.3, dir.angle(), true, _tint)
		while _released and _who.size() - 1 < targets.size() and t >= _lead + _hop * (_who.size() - 1):
			var e: Enemy = targets[_who.size() - 1]
			if not is_instance_valid(e) or e.dead:
				targets.resize(_who.size() - 1)  # the chain breaks on a gone enemy
				break
			_pts.append(e.center())
			_who.append(e)
			_born.append(t)
			SubFx.pop(get_parent(), "spark_%d" % (_who.size() % 3), e.center(), SubFx.f("hit_px") * 1.4, 0.3, (_pts[-1] - _pts[-2]).angle(), true, _tint)
			if on_hit.is_valid():
				on_hit.call(e)
		if t >= _end:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var dot := Atmosphere.dot()
		# the orb: gathers while the wand swings up, flares at the release, glows on
		var tip := _tip()
		var g: float
		if t < _lead:
			g = 0.35 + 0.45 * t / maxf(_lead, 0.01)
		else:
			g = 0.55 + 0.9 * exp(-(t - _lead) * 14.0)
		g *= 1.0 - smoothstep(_wt * 0.8, _wt, t) if t < _wt else 0.0
		if g > 0.0:
			var px := SubFx.f("orb_px") * g * (1.0 + 0.12 * sin(t * 70.0))
			draw_set_transform(tip, 0.0, Vector2.ONE * px / 64.0)
			draw_texture(dot, -Vector2(32, 32), Color(_tint, minf(g, 1.0)))
			draw_set_transform(tip, 0.0, Vector2.ONE * px * 0.4 / 64.0)
			draw_texture(dot, -Vector2(32, 32), Color(1, 1, 1, minf(g, 1.0)))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# the bolt's hops: the first from the tip that follows the wand
		for i in range(1, _pts.size()):
			var a: Vector2 = tip if i == 1 and t < _wt else _pts[i - 1]
			if i > 1 and _who[i - 1] != null and is_instance_valid(_who[i - 1]):
				a = (_who[i - 1] as Enemy).center()
			var b: Vector2 = _pts[i]
			if _who[i] != null and is_instance_valid(_who[i]):
				b = (_who[i] as Enemy).center()
			var age := t - _born[i]
			var k := clampf(age / maxf(_zt, 0.01), 0.0, 1.0)
			# bright at birth, then a fading afterglow until the cast is over
			var al := (1.0 - k) * (1.0 - k) * 0.9 + 0.25 * (1.0 - smoothstep(_end - 0.15, _end, t))
			if al <= 0.0:
				continue
			_bolt(a, b, age, 1.0 - 0.45 * k, al)
			# the struck one crackles for a moment
			if _who[i] != null and age < _zt:
				for j in 2:
					var ang := age * 9.0 + j * PI / 2.0 + float(i)
					var r := Vector2.from_angle(ang) * 34.0
					_bolt(b - r, b + r, age + 0.1 * j, 0.45, (1.0 - k))
			if _who[i] != null or (targets.is_empty() and i == 1):
				var gp := 70.0 * (1.0 - 0.5 * k)
				draw_set_transform(b, 0.0, Vector2.ONE * gp / 64.0)
				draw_texture(dot, -Vector2(32, 32), Color(_tint, 0.7 * (1.0 - k)))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# no one in reach: a few short forks crackle off the bolt's end
		if targets.is_empty() and _pts.size() > 1:
			var age2 := t - _born[1]
			var k2 := clampf(age2 / maxf(_zt, 0.01), 0.0, 1.0)
			if k2 < 1.0:
				for j in 3:
					var ang2 := dir.angle() + (float(j) - 1.0) * 0.9 + sin(t * 40.0 + j) * 0.25
					_bolt(_pts[1], _pts[1] + Vector2.from_angle(ang2) * (40.0 + 25.0 * j) * (0.6 + 0.4 * k2), age2 + j * 0.05, 0.5, 1.0 - k2)

	## One flickering painted strip from `a` to `b`.
	func _bolt(a: Vector2, b: Vector2, age: float, thick_k: float, al: float) -> void:
		var i := int(age / maxf(SubFx.f("zap_flick"), 0.01)) % 4
		var tx := SubFx.tex("lightning_%d" % i)
		if tx == null:
			return
		var d := b - a
		if d.length() < 2.0:
			return
		var sx := d.length() / maxf(tx.get_width(), 1)
		var thick := SubFx.f("zap_thick") * thick_k * (0.85 + 0.15 * sin(age * 90.0))
		draw_set_transform(a, d.angle(), Vector2(sx, thick * (1.0 if i % 2 == 0 else -1.0)))
		draw_texture(tx, Vector2(0, -tx.get_height() / 2.0), Color(1, 1, 1, clampf(al, 0.0, 1.0)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
