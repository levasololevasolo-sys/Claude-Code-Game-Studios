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

## A strip facing right turned to fly along `dv`: true = draw it mirrored. Pure.
static func flip_for(dv: Vector2) -> bool:
	return dv.x < 0.0

## The turn of a strip facing right flying along `dv` (mirrored when flip_for). Pure.
static func rot_for(dv: Vector2) -> float:
	if dv.length_squared() < 0.0001:
		return 0.0
	return atan2(-dv.y, -dv.x) if dv.x < 0.0 else atan2(dv.y, dv.x)

## A one-off burst: plays phase `ph` of the strip once at `fps` at `at` (world
## space, a child of `parent`) and frees itself. Null when the strip is missing.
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

	## Seconds the burst lasts.
	func length() -> float:
		return float(BossFx.span(BossFx.row(boss, fx_name), ph).y) / maxf(fps, 1.0)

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
		BossFx.draw(self, boss, fx_name, f, Vector2.ZERO, height, 0.0, flip, anchor)
