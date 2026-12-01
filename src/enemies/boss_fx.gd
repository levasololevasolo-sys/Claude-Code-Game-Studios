## The painted boss effects (user request 2026-11-30 «сами снаряды ... от атак
## боссов»; art-requests/boss-redraw/FX_ORDER.md). Strips cut by
## tools/asset-pipeline/navart/boss_fx.py into assets/art/fx/bosses/<boss>/,
## listed in boss_fx.json: frames, cell [w, h], phases ([name, count] runs of
## frames in order: in/loop/out for zones, fly/hit for shots) and k (game px per strip px).
##
## A boss draws a frame where its code drew a shape (draw()), or leaves a one-off
## burst that plays a phase and frees itself (spawn()). Every call returns false
## or null when the strip is missing, so the code-drawn look stays the fallback.
## Telegraphs (threat colour zones) stay code-drawn: this is the attack's body.
class_name BossFx
extends RefCounted

const JSON_PATH: String = "res://assets/art/fx/bosses/boss_fx.json"
## Bottom centre of the cell: ground effects (pillars, waves, dust).
const FOOT: Vector2 = Vector2(0.5, 1.0)
## Cell centre: shots and flashes.
const MID: Vector2 = Vector2(0.5, 0.5)

static var _reg: Dictionary = {}
static var _tex: Dictionary = {}

## The registry row of a strip, {} when there is none.
static func row(boss: String, fx_name: String) -> Dictionary:
	if _reg.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH)) if FileAccess.file_exists(JSON_PATH) else null
		_reg = d if d is Dictionary else { "_": "" }
	var b: Variant = _reg.get(boss, {})
	return (b as Dictionary).get(fx_name, {}) if b is Dictionary else {}

static func has(boss: String, fx_name: String) -> bool:
	var r := row(boss, fx_name)
	return not r.is_empty() and ResourceLoader.exists(String(r.get("path", "")))

static func texture(r: Dictionary) -> Texture2D:
	var p := String(r.get("path", ""))
	if p == "":
		return null
	if not _tex.has(p):
		_tex[p] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _tex[p]

## [first frame, frame count] of phase `ph` ("" = the whole strip). Pure. An
## unknown phase is the whole strip.
static func span(r: Dictionary, ph: String) -> Vector2i:
	var n := int(r.get("frames", 1))
	if ph == "":
		return Vector2i(0, n)
	var at := 0
	for pair: Variant in r.get("phases", []):
		var k := String((pair as Array)[0])
		var c := int((pair as Array)[1])
		if k == ph:
			return Vector2i(at, c)
		at += c
	return Vector2i(0, n)

## The frame of phase `ph` at progress k (0..1, clamped). Pure.
static func frame_k(r: Dictionary, ph: String, k: float) -> int:
	var s := span(r, ph)
	return s.x + clampi(int(clampf(k, 0.0, 1.0) * s.y), 0, s.y - 1)

## The frame of phase `ph` looped at `fps` after `t` s. Pure.
static func frame_loop(r: Dictionary, ph: String, t: float, fps: float = 10.0) -> int:
	var s := span(r, ph)
	return s.x + posmod(int(floorf(maxf(t, 0.0) * fps)), maxi(s.y, 1))

## Draws `frame` of the strip on canvas `c` with point `anchor` of the cell (0..1)
## at `at`. `height` = game px of the cell (<= 0: the registry k), `rot` turns it,
## `flip` mirrors it (the strips face right). False when the strip is missing.
static func draw(c: CanvasItem, boss: String, fx_name: String, frame: int, at: Vector2, height: float = -1.0,
		rot: float = 0.0, flip: bool = false, anchor: Vector2 = FOOT, mod: Color = Color.WHITE) -> bool:
	var r := row(boss, fx_name)
	var tex := texture(r)
	if tex == null:
		return false
	var cell: Array = r.get("cell", [tex.get_width(), tex.get_height()])
	var cw := float(cell[0])
	var ch := float(cell[1])
	var k := height / ch if height > 0.0 else float(r.get("k", 0.5))
	var n := int(r.get("frames", 1))
	var src := Rect2(cw * clampi(frame, 0, n - 1), 0.0, cw, ch)
	var sx := -k if flip else k
	c.draw_set_transform(at, rot, Vector2(sx, k))
	c.draw_texture_rect_region(tex, Rect2(-anchor.x * cw, -anchor.y * ch, cw, ch), src, mod)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

## The shot rules (vfx.json "boss_shot"), read once.
static func shot_cfg() -> Dictionary:
	return Tune.table("vfx").get("boss_shot", {}) as Dictionary

## The height a flying shot is drawn at: never under min_h px, so a shot
## reads next to the hero (style rules, design/art/boss-attack-style.md). Pure.
static func shot_height(h: float, cfg: Dictionary) -> float:
	return maxf(h, float(cfg.get("min_h", 80.0)))

## Where the trail ghosts of a shot at `at` flying with `vel` (px/s) sit:
## `n` points back along the flight, `dt` s apart; none when it stands still. Pure.
static func trail_points(at: Vector2, vel: Vector2, n: int, dt: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if vel.length() < 1.0:
		return out
	for i in n:
		out.append(at - vel * dt * float(i + 1))
	return out

## A flying boss shot in the one danger language of the game: a soft dark
## backing that lifts it off any background, a glow in the boss's colour
## (`hue`), a short fading trail along `vel`, a slight pulse, then the painted
## frame on top, never smaller than the rules allow. False when the strip is
## missing (the caller draws its fallback).
static func draw_shot(c: CanvasItem, boss: String, fx_name: String, frame: int, at: Vector2, height: float,
		rot: float, flip: bool, anchor: Vector2, vel: Vector2, hue: Color, clock: float) -> bool:
	if not has(boss, fx_name):
		return false
	var cfg := shot_cfg()
	var h := shot_height(height, cfg)
	var pulse := 1.0 + float(cfg.get("pulse", 0.06)) * sin(clock * TAU * float(cfg.get("pulse_hz", 6.0)))
	var dot := Atmosphere.dot()
	var core := h * float(cfg.get("core_k", 0.32))
	var halo := core * float(cfg.get("halo_k", 2.2)) * pulse
	c.draw_texture_rect(dot, Rect2(at - Vector2(halo, halo), Vector2(halo, halo) * 2.0), false,
		Color(0.02, 0.01, 0.03, float(cfg.get("halo_a", 0.45))))
	var glow := core * float(cfg.get("glow_k", 1.6)) * pulse
	c.draw_texture_rect(dot, Rect2(at - Vector2(glow, glow), Vector2(glow, glow) * 2.0), false,
		Color(hue, float(cfg.get("glow_a", 0.6))))
	var pts := trail_points(at, vel, int(cfg.get("trail", 3)), float(cfg.get("trail_dt", 0.03)))
	for i in range(pts.size() - 1, -1, -1):
		var k := float(i + 1) / float(pts.size() + 1)
		draw(c, boss, fx_name, frame, pts[i], h * (1.0 - 0.18 * k), rot, flip, anchor, Color(hue.lerp(Color.WHITE, 0.3), 0.4 * (1.0 - k)))
	draw(c, boss, fx_name, frame, at, h * pulse, rot, flip, anchor)
	var hot := core * float(cfg.get("hot_k", 0.55))
	c.draw_texture_rect(dot, Rect2(at - Vector2(hot, hot), Vector2(hot, hot) * 2.0), false, Color(1.0, 0.97, 0.9, float(cfg.get("hot_a", 0.35))))
	return true

## The danger colour of a boss strip: its impact colour, else the boss's own
## (vfx.json boss_shot.hue), else warm white.
static func shot_hue(boss: String, fx_name: String) -> Color:
	var imp: Dictionary = row(boss, fx_name).get("impact", {})
	if imp.has("col"):
		return Color(String(imp.col))
	return Color(String((shot_cfg().get("hue", {}) as Dictionary).get(boss, "#ffe8c0")))

## A strip facing right turned to fly along `dv`: true = draw it mirrored. Pure.
static func flip_for(dv: Vector2) -> bool:
	return dv.x < 0.0

## The turn of a strip facing right flying along `dv` (mirrored when flip_for). Pure.
static func rot_for(dv: Vector2) -> float:
	if dv.length_squared() < 0.0001:
		return 0.0
	return atan2(-dv.y, -dv.x) if dv.x < 0.0 else atan2(dv.y, dv.x)

## Life of a burst at progress k (0..1): (scale, alpha). It pops in from 0.8
## past full size over the first quarter, settles back, and dissolves over the
## last 45%, so a painted burst flashes, grows and breaks up instead of sitting
## on the screen like a sticker. Pure.
static func envelope(k: float) -> Vector2:
	var kk := clampf(k, 0.0, 1.0)
	var grow := minf(kk / 0.25, 1.0)
	var sc := lerpf(0.8, 1.06, 1.0 - pow(1.0 - grow, 3.0)) - 0.06 * clampf((kk - 0.25) / 0.3, 0.0, 1.0)
	var al := 1.0 if kk < 0.55 else 1.0 - smoothstep(0.55, 1.0, kk)
	return Vector2(sc, al)

## The impact layers under a painted burst (row "impact" of the registry:
## {kind: dust|fire|ice|water|bone|dark, col, size px}): an additive flash at
## the core, a flat light on the ground, sparks or chips thrown out as
## particles, a mark on the floor that fades, a touch of shake. Nothing when
## the row has no "impact" or `parent` is null. Returns the holder node.
static func impact(parent: Node, at: Vector2, imp: Dictionary, scale_k: float = 1.0) -> Node2D:
	if parent == null or imp.is_empty():
		return null
	var h := Impact.new()
	h.kind = String(imp.get("kind", "dust"))
	h.col = Color(String(imp.get("col", "#c8b8a0")))
	h.size = float(imp.get("size", 120.0)) * scale_k
	h.position = at
	parent.add_child(h)
	var w: Variant = parent.get_tree().current_scene if parent.is_inside_tree() else null
	if w != null and w.has_method("add_shake"):
		w.call("add_shake", clampf(h.size / 40.0, 2.0, 6.0))
	return h

## The impact of a painted strike: flash, ground light, particles, floor mark.
class Impact extends Node2D:
	var kind: String = "dust"
	var col: Color = Color(0.8, 0.72, 0.6)
	var size: float = 120.0
	var t: float = 0.0
	var _flash: Sprite2D
	var _light: Sprite2D
	const LIFE: float = 1.6

	func _ready() -> void:
		z_index = 0
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		var hot := col.lerp(Color(1.0, 0.95, 0.8), 0.5) if kind in ["fire", "ice", "dark"] else col.lerp(Color.WHITE, 0.4)
		_light = Sprite2D.new()
		_light.texture = Atmosphere.dot()
		_light.material = add
		_light.modulate = Color(hot, 0.0)
		_light.position = Vector2(0, -size * 0.06)
		add_child(_light)
		_flash = Sprite2D.new()
		_flash.texture = Atmosphere.dot()
		_flash.material = add
		_flash.modulate = Color(hot, 0.0)
		_flash.position = Vector2(0, -size * 0.3)
		_flash.z_index = 3
		add_child(_flash)
		var lv := VfxRules.level_mult(GameSettings.particles_level, Tune.table("vfx"), "levels")
		if lv > 0.0:
			add_child(_bits(lv))
			if kind == "dust" or kind == "bone":
				add_child(_puffs(lv))

	## Sparks (fire, ice, dark) or chips and grit (dust, bone, water) thrown up and out.
	func _bits(lv: float) -> CPUParticles2D:
		var e := CPUParticles2D.new()
		e.one_shot = true
		e.explosiveness = 0.95
		e.amount = maxi(6, roundi(16.0 * lv))
		e.lifetime = 0.7
		e.local_coords = false
		e.position = Vector2(0, -size * 0.1)
		e.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		e.emission_rect_extents = Vector2(size * 0.3, 6.0)
		e.direction = Vector2(0, -1)
		e.spread = 65.0
		e.initial_velocity_min = size * 1.6
		e.initial_velocity_max = size * 3.4
		e.gravity = Vector2(0, 1400) if kind != "fire" else Vector2(0, 500)
		e.texture = Atmosphere.dot()
		e.scale_amount_min = 0.1
		e.scale_amount_max = 0.24
		var c := col
		if kind == "fire":
			c = Color(1.0, 0.75, 0.3)
			var add := CanvasItemMaterial.new()
			add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			e.material = add
		elif kind == "ice" or kind == "dark":
			var add2 := CanvasItemMaterial.new()
			add2.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			e.material = add2
		else:
			c = col.darkened(0.35)
		e.color = c
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 1))
		ramp.set_color(1, Color(1, 1, 1, 0))
		e.color_ramp = ramp
		e.emitting = true
		return e

	## Soft dust that rolls out low and rises a little while it thins.
	func _puffs(lv: float) -> CPUParticles2D:
		var e := CPUParticles2D.new()
		e.one_shot = true
		e.explosiveness = 0.85
		e.amount = maxi(3, roundi(8.0 * lv))
		e.lifetime = 1.1
		e.local_coords = false
		e.position = Vector2(0, -size * 0.08)
		e.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		e.emission_rect_extents = Vector2(size * 0.25, 4.0)
		e.direction = Vector2(0, -1)
		e.spread = 85.0
		e.initial_velocity_min = size * 0.5
		e.initial_velocity_max = size * 1.1
		e.damping_min = size * 0.8
		e.damping_max = size * 1.2
		e.gravity = Vector2(0, -30)
		e.texture = Atmosphere.dot()
		e.scale_amount_min = size / 140.0
		e.scale_amount_max = size / 80.0
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.5))
		grow.add_point(Vector2(1, 1.0))
		e.scale_amount_curve = grow
		e.color = Color(col, 0.35)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 1))
		ramp.set_color(1, Color(1, 1, 1, 0))
		e.color_ramp = ramp
		e.emitting = true
		return e

	func _process(dt: float) -> void:
		t += dt
		if t >= LIFE:
			queue_free()
			return
		# the core flash: 0.3 s, swells and goes
		var fk := clampf(t / 0.3, 0.0, 1.0)
		var hot := 1.0 if kind in ["fire", "ice", "dark"] else 0.4  # dust and water do not glow
		_flash.modulate.a = pow(1.0 - fk, 1.5) * hot
		_flash.scale = Vector2.ONE * _seen() / 64.0 * lerpf(1.0, 2.2, sqrt(fk))
		# the light on the ground: flat, holds a moment, fades by 0.6 s
		var lk := clampf(t / 0.6, 0.0, 1.0)
		_light.modulate.a = (1.0 - lk * lk) * (0.8 if kind in ["fire", "ice", "dark"] else 0.35)
		_light.scale = Vector2(_seen() * 4.0, _seen() * 0.9) / 64.0
		queue_redraw()

	## The size the flash and the ground light use: a small strike (a crow, a
	## spark) still gets a flash the eye catches (vfx.json boss_burst.min_flash).
	func _seen() -> float:
		return maxf(size, float((Tune.table("vfx").get("boss_burst", {}) as Dictionary).get("min_flash", 70.0)))

	## The mark left on the floor: a soft dark smudge (a wet one for water)
	## fading out over the whole life.
	func _draw() -> void:
		var k := clampf(t / LIFE, 0.0, 1.0)
		var a := 0.28 * (1.0 - k) * minf(t / 0.1, 1.0)
		var mark := Color(0.05, 0.03, 0.02, a) if kind != "water" else Color(0.1, 0.18, 0.25, a)
		draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.18))
		for i in 3:
			draw_circle(Vector2.ZERO, size * (0.55 - i * 0.15), Color(mark, a * 0.45))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## A one-off burst: plays phase `ph` of the strip once at `fps` at `at` (world
## space, a child of `parent`) and frees itself, with its impact layers (row
## "impact") under it. Null when the strip is missing.
static func spawn(parent: Node, boss: String, fx_name: String, at: Vector2, ph: String = "", fps: float = 14.0,
		height: float = -1.0, flip: bool = false, anchor: Vector2 = FOOT) -> Burst:
	if parent == null or not has(boss, fx_name):
		return null
	var b := Burst.new()
	b.boss = boss
	b.fx_name = fx_name
	b.ph = ph
	b.fps = fps
	b.height = height
	b.flip = flip
	b.anchor = anchor
	b.position = at
	parent.add_child(b)
	var r := row(boss, fx_name)
	var imp: Dictionary = r.get("impact", {})
	if not imp.is_empty() and (ph == "" or ph == "hit" or ph == "crack" or ph == "out"):
		var hk := 1.0
		if height > 0.0:
			var cell: Array = r.get("cell", [1, 1])
			hk = height / maxf(float(cell[1]) * float(r.get("k", 0.5)), 1.0)
		impact(parent, at if anchor == FOOT else at + Vector2(0, 30), imp, clampf(hk, 0.4, 2.0))
	return b

## One play of a strip phase, then gone.
class Burst extends Node2D:
	var boss: String = ""
	var fx_name: String = ""
	var ph: String = ""
	var fps: float = 14.0
	var height: float = -1.0
	var flip: bool = false
	var anchor: Vector2 = BossFx.FOOT
	var t: float = 0.0

	## Seconds the burst lasts: its frames at `fps`, but never under vfx.json
	## boss_burst.min_life (the last frame holds while it dissolves).
	func length() -> float:
		var min_life := float((Tune.table("vfx").get("boss_burst", {}) as Dictionary).get("min_life", 0.4))
		return maxf(float(BossFx.span(BossFx.row(boss, fx_name), ph).y) / maxf(fps, 1.0), min_life)

	func _process(dt: float) -> void:
		t += dt
		if t >= length():
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var r := BossFx.row(boss, fx_name)
		var s := BossFx.span(r, ph)
		var f := s.x + mini(int(t * fps), s.y - 1)
		var env := BossFx.envelope(t / maxf(length(), 0.01))
		var cell: Array = r.get("cell", [1, 1])
		var h := height if height > 0.0 else float(cell[1]) * float(r.get("k", 0.5))
		BossFx.draw(self, boss, fx_name, f, Vector2.ZERO, h * env.x, 0.0, flip, anchor, Color(1, 1, 1, env.y))
