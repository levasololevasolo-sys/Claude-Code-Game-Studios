## Boss arena by phase (redesign plan БС-2): the lair's background changes
## with the boss's phase, drawn procedurally between the backdrop and the
## terrain (z -10: over the painted layers, under the floor, the hero and the
## boss). Each phase of a bosses.json row's "phases" list has an "arena":
## {"wash": "#hex", "wash_a": 0..1, "layers": [{"kind": ..., params}]}; layer
## kinds: mist, flood, threads, eye, snow, frost, cracks, embers,
## glow_low, ash, chains, ribs. A phase change blends the old arena into the
## new one over tuning boss_arena_shift s, and is telegraphed: an ink shock ring
## runs out of the boss and a lubok banner shows the phase number and name for
## boss_banner_time s (screen space, over the fight). Extra phases appended to
## "phases" (later stages) get their own arena with no code change.
class_name BossArena
extends Node2D

## Z of the arena: above Backdrop (-100..-90) and the cave (-80), under the
## terrain art (-2/-1).
const Z: int = -10
const ROMAN: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII"]

## The boss whose phases drive the arena.
var boss: LairBoss
## Phase rows (bosses.json "phases").
var phases: Array = []
## Phase now shown and the one it blends from; seconds since the change.
var phase: int = 1
var prev: int = 1
var shift_t: float = 99.0
var anim: float = 0.0
## Fade of the whole arena (1 = full; it goes to 0 after the boss is gone).
var fade: float = 1.0
var _banner: CanvasLayer
var _bn: Node2D

# ---------------- pure helpers (tests/unit/enemies/boss_arena_test.gd) ----------------

## Phase hp marks of a "phases" list: the "enter" of every phase after the
## first, falling. Rows without "enter" are skipped. Pure.
static func marks_of(rows: Array) -> Array:
	var out: Array = []
	for i in range(1, rows.size()):
		var r: Variant = rows[i]
		if r is Dictionary and (r as Dictionary).has("enter"):
			out.append(float(r.enter))
	return out

## Blend weight of the new arena `t` s after a change over `dur` s (smoothstep). Pure.
static func blend_k(t: float, dur: float) -> float:
	var k := clampf(t / maxf(dur, 0.001), 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)

## The arena row of phase `p` (1-based; past the end = the last one). Pure.
static func arena_of(rows: Array, p: int) -> Dictionary:
	if rows.is_empty():
		return {}
	var r: Variant = rows[clampi(p, 1, rows.size()) - 1]
	return (r as Dictionary).get("arena", {}) if r is Dictionary else {}

## The banner text of phase `p`: "II · <name>". Pure.
static func banner_text(rows: Array, p: int) -> String:
	var n := ROMAN[clampi(p, 1, ROMAN.size()) - 1]
	var r: Variant = rows[clampi(p, 1, rows.size()) - 1] if not rows.is_empty() else {}
	var nm := String((r as Dictionary).get("name", "")) if r is Dictionary else ""
	return n if nm == "" else "%s · %s" % [n, Loc.t(nm)]  # QA-05: the name is translated before the glue

## Banner opacity `t` s into a `dur` s banner (0.2 s in, 0.4 s out). Pure.
static func banner_a(t: float, dur: float) -> float:
	if t < 0.0 or t >= dur:
		return 0.0
	return minf(clampf(t / 0.2, 0.0, 1.0), clampf((dur - t) / 0.4, 0.0, 1.0))

# ---------------- node ----------------

## The arena of boss `b` (null when its row has no "phases"), added to the boss.
static func attach(b: LairBoss) -> BossArena:
	var rows: Array = b.stats.get("phases", [])
	if rows.is_empty():
		return null
	var a := BossArena.new()
	a.boss = b
	a.phases = rows
	a.phase = maxi(b.phase, 1)
	a.prev = a.phase
	b.add_child(a)
	return a

## The boss entered phase `p`: blend to its arena, ring and banner (the telegraph).
func shift(p: int) -> void:
	if p == phase:
		return
	prev = phase
	phase = p
	shift_t = 0.0

func _ready() -> void:
	top_level = true
	z_as_relative = false
	z_index = Z
	_banner = CanvasLayer.new()
	_banner.layer = PostFx.LAYER + 2
	add_child(_banner)
	_bn = Node2D.new()
	_bn.draw.connect(_draw_banner)
	_banner.add_child(_bn)

func _process(dt: float) -> void:
	anim += dt
	shift_t += dt
	if boss and is_instance_valid(boss) and boss.dead:
		fade = move_toward(fade, 0.35, dt * 0.5)
	queue_redraw()
	_bn.queue_redraw()

## The world rect the camera shows now (with a margin).
func view_world() -> Rect2:
	var vp := get_viewport()
	if vp == null:
		return Rect2(-2000, -2000, 6000, 4000)
	var inv := vp.get_canvas_transform().affine_inverse()
	var vs := vp.get_visible_rect().size
	var a := inv * Vector2.ZERO
	var b := inv * vs
	return Rect2(a, b - a).grow(80.0)

func _draw() -> void:
	var k := blend_k(shift_t, Tune.f("boss_arena_shift"))
	var v := view_world()
	if k < 1.0:
		_draw_arena(arena_of(phases, prev), v, (1.0 - k) * fade, prev)
	_draw_arena(arena_of(phases, phase), v, k * fade, phase)

func _ground() -> float:
	return boss.ground() if boss and is_instance_valid(boss) else Tune.f("ground_y")

func _draw_arena(ar: Dictionary, v: Rect2, a: float, ph: int) -> void:
	if ar.is_empty() or a <= 0.01:
		return
	var wa := float(ar.get("wash_a", 0.0))
	if wa > 0.0:
		PaintFx.rect(self, v, Color(Color(String(ar.get("wash", "#000000"))), wa * a))
	for l: Variant in ar.get("layers", []):
		if l is Dictionary:
			_layer(l, v, a, ph)

## The painted holed stone hung on Кикимора's threads, null without the art.
const STONE_TEX: String = "res://assets/art/fx/bosses/kikimora/kurinyi_bog.png"
var _stone: Texture2D
var _stone_checked: bool = false

func _stone_tex() -> Texture2D:
	if not _stone_checked:
		_stone_checked = true
		_stone = load(STONE_TEX) as Texture2D if ResourceLoader.exists(STONE_TEX) else null
	return _stone

func _layer(l: Dictionary, v: Rect2, a: float, ph: int) -> void:
	var g := _ground()
	var col := Color(String(l.get("col", "#ffffff")))
	var n := int(l.get("n", 12))
	var ink := LubokInk.INK
	match String(l.get("kind", "")):
		"mist":
			for i in n:
				var y := g - float(l.get("h", 260.0)) * (float(i) / maxf(n, 1))
				var dx := sin(anim * 0.3 + i * 1.7) * 120.0
				PaintFx.rect(self, Rect2(v.position.x + dx - 200.0, y - 30.0, v.size.x + 400.0, 46.0), Color(col, float(l.get("a", 0.12)) * a))
		"flood":
			# the far water rises: a surface line at `lvl` px above the floor
			var top := g - float(l.get("lvl", 220.0)) - sin(anim * 0.8) * 6.0
			PaintFx.rect(self, Rect2(v.position.x, top, v.size.x, v.end.y - top), Color(col, float(l.get("a", 0.55)) * a))
			var pts := PackedVector2Array()
			var x := v.position.x
			while x <= v.end.x:
				pts.append(Vector2(x, top + sin(x * 0.02 + anim * 2.0) * 5.0))
				x += 32.0
			PaintFx.polyline(self, pts, Color(ink, 0.9 * a), 7.0)
			PaintFx.polyline(self, pts, Color(Color(String(l.get("foam", "#9cc79a"))), 0.85 * a), 3.0)
			for i in n:
				var rx := v.position.x + fposmod(i * 263.0 + anim * 30.0, v.size.x)
				PaintFx.line(self, Vector2(rx, top + 30.0 + (i % 4) * 26.0), Vector2(rx + 60.0, top + 30.0 + (i % 4) * 26.0), Color(col.lightened(0.4), 0.35 * a), 2.0)
		"threads":
			for i in n:
				var tx := v.position.x + (float(i) + 0.5) / n * v.size.x + sin(i * 3.1) * 40.0
				var bot := v.position.y + 120.0 + fposmod(i * 137.0, 380.0)
				var sway := sin(anim * 0.9 + i) * 14.0
				PaintFx.line(self, Vector2(tx, v.position.y), Vector2(tx + sway, bot), Color(ink, 0.8 * a), 5.0)
				PaintFx.line(self, Vector2(tx, v.position.y), Vector2(tx + sway, bot), Color(col, 0.7 * a), 2.0)
				if i % 2 == 0 and _stone_tex():
					# Visual audit 2026-12-02: a painted «куриный бог» on the
					# thread (it was a grey vector oval).
					var st := _stone_tex()
					var sh := 64.0
					var sw := sh * float(st.get_width()) / float(st.get_height())
					draw_set_transform(Vector2(tx + sway, bot - 4.0), sin(anim * 0.9 + i) * 0.08, Vector2.ONE)
					draw_texture_rect(st, Rect2(-sw * 0.5, 0.0, sw, sh), false, Color(1, 1, 1, a))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				elif i % 2 == 0:
					draw_set_transform(Vector2(tx + sway, bot + 26.0), 0.0, Vector2(0.6, 1.0))
					PaintFx.circle(self, Vector2.ZERO, 30.0, Color(ink, 0.9 * a))
					PaintFx.circle(self, Vector2.ZERO, 25.0, Color(col.darkened(0.4), 0.9 * a))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"eye":
			_eye(l, v, a)
		"snow":
			var still := bool(l.get("still", false))
			for i in n:
				var sx := v.position.x + fposmod(i * 197.0 + (0.0 if still else sin(anim + i) * 30.0), v.size.x)
				var sy := v.position.y + fposmod(i * 131.0 + (0.0 if still else anim * float(l.get("speed", 60.0))), v.size.y)
				PaintFx.circle(self, Vector2(sx, sy), 2.0 + float(i % 3), Color(col, float(l.get("a", 0.7)) * a))
		"frost":
			# crystals grow in from both view edges (k = how far, 0..1 of half the view)
			var reach := v.size.x * 0.5 * float(l.get("reach", 0.35))
			for side: float in [0.0, 1.0]:
				var ex := v.position.x if side == 0.0 else v.end.x
				var dir := 1.0 if side == 0.0 else -1.0
				for i in n:
					var y0 := v.position.y + (float(i) + 0.5) / n * v.size.y
					var ln := reach * (0.5 + 0.5 * absf(sin(i * 2.3)))
					var p0 := Vector2(ex, y0)
					var p1 := p0 + Vector2(dir * ln, sin(i * 1.3) * 60.0)
					PaintFx.line(self, p0, p1, Color(ink, 0.7 * a), 6.0)
					PaintFx.line(self, p0, p1, Color(col, 0.8 * a), 3.0)
					for j in 3:
						var b0 := p0.lerp(p1, 0.3 + 0.22 * j)
						var bl := ln * 0.22
						PaintFx.line(self, b0, b0 + Vector2(dir * bl * 0.6, -bl), Color(col, 0.7 * a), 2.0)
						PaintFx.line(self, b0, b0 + Vector2(dir * bl * 0.6, bl), Color(col, 0.7 * a), 2.0)
		"cracks":
			for i in n:
				var cx := v.position.x + fposmod(i * 311.0, v.size.x)
				var cy := v.position.y + 80.0 + fposmod(i * 173.0, maxf(g - v.position.y - 160.0, 100.0))
				var pts := PackedVector2Array([Vector2(cx, cy)])
				for j in 5:
					pts.append(pts[-1] + Vector2(40.0 + 20.0 * sin(i + j), 28.0 * sin(i * 2.0 + j * 1.7)))
				PaintFx.polyline(self, pts, Color(ink, 0.8 * a), 5.0)
				PaintFx.polyline(self, pts, Color(col, 0.9 * a), 2.0)
		"embers":
			for i in n:
				var life := fposmod(anim * float(l.get("speed", 0.25)) + i * 0.137, 1.0)
				var ex2 := v.position.x + fposmod(i * 223.0 + sin(anim + i) * 40.0, v.size.x)
				var ey := g - life * float(l.get("h", 700.0))
				PaintFx.circle(self, Vector2(ex2, ey), 2.5 + float(i % 3), Color(col, (1.0 - life) * 0.9 * a))
		"glow_low":
			var h := float(l.get("h", 500.0))
			var c0 := Color(col, float(l.get("a", 0.5)) * a)
			var c1 := Color(col, 0.0)
			draw_polygon(PackedVector2Array([Vector2(v.position.x, g - h), Vector2(v.end.x, g - h), Vector2(v.end.x, v.end.y), Vector2(v.position.x, v.end.y)]),
				PackedColorArray([c1, c1, c0, c0]))
		"ash":
			for i in n:
				var ax := v.position.x + fposmod(i * 157.0 + anim * 20.0, v.size.x)
				var ay := v.position.y + fposmod(i * 97.0 + anim * float(l.get("speed", 40.0)), v.size.y)
				PaintFx.rect(self, Rect2(ax, ay, 4.0, 3.0), Color(col, float(l.get("a", 0.6)) * a))
		"chains":
			var chain := _lair_tex(CHAIN_TEX)
			for i in n:
				var x0 := v.position.x + (float(i) + 0.3) / n * v.size.x
				var x1 := x0 + v.size.x / n * 0.7
				var sag := float(l.get("sag", 220.0)) + 40.0 * sin(i * 1.9)
				var pts2 := PackedVector2Array()
				for j in 13:
					var u := j / 12.0
					pts2.append(Vector2(lerpf(x0, x1, u), v.position.y + 40.0 + sag * 4.0 * u * (1.0 - u)))
				if chain:
					# Visual audit 2026-12-02 (LD-03): the painted chain (PC
					# art), hung between the same ends; its own sag, stretched
					# at most x1.6 so the links keep their shape.
					var cw := x1 - x0
					var chh := minf(sag + 44.0, cw * float(chain.get_height()) / float(chain.get_width()) * 1.6)
					draw_texture_rect(chain, Rect2(x0, v.position.y + 22.0, cw, chh), false, Color(1, 1, 1, a))
					continue
				PaintFx.polyline(self, pts2, Color(ink, 0.9 * a), 9.0)
				for j in range(0, pts2.size(), 2):
					PaintFx.arc(self, pts2[j], 6.0, 0.0, TAU, 10, Color(col, 0.9 * a), 3.0)
		"ribs":
			# a giant ribcage over the vault (Кощей's own bones)
			var cx2 := v.get_center().x
			var top2 := v.position.y + 60.0
			var ribs := _lair_tex(RIBS_TEX)
			if ribs:
				# Visual audit 2026-12-02 (LD-03): the painted ribcage (PC art)
				# over the same span as the drawn one.
				var rw2 := float(l.get("w", 700.0)) * 2.0 + 60.0
				var rh2 := rw2 * float(ribs.get_height()) / float(ribs.get_width())
				draw_texture_rect(ribs, Rect2(cx2 - rw2 * 0.5, top2 - 20.0, rw2, rh2), false, Color(0.55, 0.56, 0.52, a * 0.6))  # a backdrop, dimmer than the fight
				return
			for i in n:
				var ry := top2 + 40.0 + i * 70.0
				var rw := float(l.get("w", 700.0)) * (1.0 - absf(i - n * 0.4) / n)
				for s: float in [-1.0, 1.0]:
					var arc := PackedVector2Array()
					for j in 9:
						var u2 := j / 8.0
						arc.append(Vector2(cx2 + s * (30.0 + rw * u2), ry + 120.0 * u2 * u2))
					PaintFx.polyline(self, arc, Color(ink, 0.9 * a), 16.0)
					PaintFx.polyline(self, arc, Color(col, 0.85 * a), 9.0)
			PaintFx.line(self, Vector2(cx2, top2), Vector2(cx2, top2 + 70.0 * n + 60.0), Color(ink, 0.9 * a), 22.0)
			PaintFx.line(self, Vector2(cx2, top2), Vector2(cx2, top2 + 70.0 * n + 60.0), Color(col, 0.85 * a), 12.0)

## Painted lair pieces of Кощей (visual audit 2026-12-02, LD-03).
const RIBS_TEX: String = "res://assets/art/fx/bosses/koschei/ribs.png"
const CHAIN_TEX: String = "res://assets/art/fx/bosses/koschei/chain.png"
static var _lair_cache: Dictionary = {}

## The painted lair texture at `path`, null when it is missing.
static func _lair_tex(path: String) -> Texture2D:
	if not _lair_cache.has(path):
		_lair_cache[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _lair_cache[path]

## The big eye of Лихо in the sky: open (0..1), blind (a burnt slit); it
## blinks with the boss's own Навь cycle (dark_state).
func _eye(l: Dictionary, v: Rect2, a: float) -> void:
	var c := v.get_center() + Vector2(0.0, -v.size.y * float(l.get("up", 0.18)))
	var r := float(l.get("r", 170.0))
	var open := float(l.get("open", 1.0))
	if boss and is_instance_valid(boss) and str(boss.get("dark_state")) == "blink":
		open *= absf(sin(anim * 9.0))
	var blind := bool(l.get("blind", false))
	var col := Color(String(l.get("col", "#e8c04a")))
	var look := Vector2.ZERO
	if boss and is_instance_valid(boss):
		look = (boss.hero_pos() - c) / 900.0
	if blind:
		open = 0.0
	# The same painted eye as Лихо's phase change (PhaseFx.draw_evil_eye).
	PhaseFx.draw_evil_eye(self, c, r, open, look, a, col)
	if blind:
		# burnt shut: a red scar along the closed lids
		var scar := PackedVector2Array()
		for i in 13:
			var u := i / 12.0
			scar.append(c + Vector2(lerpf(-r, r, u), sin(u * PI) * 6.0 + sin(u * 23.0) * 3.0))
		PaintFx.polyline(self, scar, Color(Color("#c03a22"), 0.9 * a), 6.0)
		PaintFx.polyline(self, scar, Color(Color("#ffb070"), 0.6 * a), 2.0)

## The telegraph of a change: an ink shock ring out of the boss, and the lubok
## banner with the phase number and name.
func _draw_banner() -> void:
	var dur := Tune.f("boss_banner_time")
	if shift_t >= dur or boss == null or not is_instance_valid(boss):
		return
	var vs := get_viewport().get_visible_rect().size
	var bc := get_viewport().get_canvas_transform() * boss.center()
	var rk := clampf(shift_t / 0.8, 0.0, 1.0)
	if rk < 1.0:
		var rr := 60.0 + rk * vs.x * 0.7
		PaintFx.arc(_bn, bc, rr, 0.0, TAU, 64, Color(LubokInk.INK, 0.85 * (1.0 - rk)), 26.0 * (1.0 - rk) + 4.0)
		PaintFx.arc(_bn, bc, rr - 8.0, 0.0, TAU, 64, Color(GameSettings.threat(), 0.7 * (1.0 - rk)), 6.0)
	var ba := banner_a(shift_t, dur)
	if ba <= 0.0:
		return
	# UX-5: the banner sits in BossBar's banner zone (y 200, under the HUD).
	BossBar.draw_banner(_bn, BossBar.layout(vs).banner, Loc.t(banner_text(phases, phase)), ba)
