## Code-drawn placeholder look of the six Витки Нави kinds (navi-turns.md §3.4)
## until their own sheets exist: DrawnEnemyVisual shows the base kind's sheets
## recoloured by navi_recolour.gdshader (colours of the kind's enemies.json row)
## and adds this node over them, which draws the one silhouette feature of the
## kind (enemies.json row "look": mud_hump, long_legs, fan_skirt, two_faces,
## hair, banner) in the comic style: flat colours, dark ink outline. Child of the
## DrawnEnemyVisual, so it is mirrored with the facing; origin = the feet.
## Reads the enemy, never writes it.
class_name NaviKindLook
extends Node2D

const RECOLOUR_SHADER: String = "res://assets/shaders/navi_recolour.gdshader"
## Comic ink of the outlines (the drawn enemies' outline colour).
const INK: Color = Color("#121014")
## Ink line width, px.
const INK_W: float = 3.0

## The enemy drawn and its row "look" ({feature, accent, ...}).
var enemy: Enemy
var look: Dictionary = {}

## The look row of `kind` in the enemy `table` ({} when it has none). Pure.
static func look_of(kind: String, table: Dictionary) -> Dictionary:
	var row: Variant = table.get(kind, {})
	if not row is Dictionary:
		return {}
	var l: Variant = (row as Dictionary).get("look", {})
	return l if l is Dictionary else {}

## Feature id of `kind` ("" = none). Pure.
static func feature_of(kind: String, table: Dictionary) -> String:
	return String(look_of(kind, table).get("feature", ""))

## The recolour material of a kind drawn on its base sheets: body = row color,
## accent = look accent (else mane / dress / shield, else a lighter body), eye.
static func recolour_material(row: Dictionary) -> ShaderMaterial:
	if not ResourceLoader.exists(RECOLOUR_SHADER):
		return null
	var m := ShaderMaterial.new()
	m.shader = load(RECOLOUR_SHADER) as Shader
	var body := Color(String(row.get("color", "#808080")))
	m.set_shader_parameter("body", body)
	m.set_shader_parameter("accent", accent_of(row))
	m.set_shader_parameter("eye", Color(String(row.get("eye", "#ffd36a"))))
	m.set_shader_parameter("ink", INK)
	var l: Dictionary = row.get("look", {}) if row.get("look") is Dictionary else {}
	m.set_shader_parameter("tone", float(l.get("tone", 0.0)))
	return m

## Second colour of the ramp: look.accent, mane, dress, shield, else a lighter body. Pure.
static func accent_of(row: Dictionary) -> Color:
	var l: Dictionary = row.get("look", {}) if row.get("look") is Dictionary else {}
	for key: String in ["accent", "mane", "dress", "shield"]:
		var v: Variant = l.get(key) if key == "accent" else row.get(key)
		if v is String:
			return Color(String(v))
	return Color(String(row.get("color", "#808080"))).lightened(0.35)

## Stretch of the base sheet for a kind of row `row` over base row `brow`:
## (w / base w, h' / base h) where h' leaves out the legs' lift. Pure.
static func size_k(row: Dictionary, brow: Dictionary) -> Vector2:
	var l: Dictionary = row.get("look", {}) if row.get("look") is Dictionary else {}
	var bw := maxf(float(brow.get("w", 1.0)), 1.0)
	var bh := maxf(float(brow.get("h", 1.0)), 1.0)
	return Vector2(float(row.get("w", bw)) / bw, (float(row.get("h", bh)) - lift_of(l)) / bh)

## Sprite lift of a long-legged kind (look.lift px), 0 for the others. Pure.
static func lift_of(l: Dictionary) -> float:
	return float(l.get("lift", 0.0))

func _process(_dt: float) -> void:
	# The feature goes with the body: hidden once the enemy is dead.
	visible = enemy != null and is_instance_valid(enemy) and not enemy.dead
	queue_redraw()

func _draw() -> void:
	if enemy == null or not is_instance_valid(enemy) or enemy.st == "gone":
		return
	var w := enemy.w
	var h := enemy.h
	var body := Color(String(enemy.stats.get("color", "#808080")))
	var acc := accent_of(enemy.stats)
	var a := enemy.anim
	match String(look.get("feature", "")):
		"mud_hump":
			_mud_hump(w, h, body, acc, a)
		"long_legs":
			_long_legs(w, h, body, acc, a)
		"fan_skirt":
			_fan_skirt(w, h, acc, a)
		"two_faces":
			_two_faces(w, h, acc)
		"hair":
			_hair(w, h, a)
		"banner":
			_banner(w, h, acc, a)

func _ink_poly(pts: PackedVector2Array, fill: Color, ink_w: float = INK_W) -> void:
	PaintFx.colored_polygon(self, pts, fill)
	PaintFx.polyline(self, pts + PackedVector2Array([pts[0]]), INK, ink_w)

## Багник: a high mud hump on the back, two reed tufts out of it, a mud drip.
func _mud_hump(w: float, h: float, body: Color, acc: Color, a: float) -> void:
	var rear := 6.0 if enemy.st == "wind" or enemy.st == "crouch" else 0.0
	var hump := PackedVector2Array([Vector2(-w * 0.42, -h * 0.55), Vector2(-w * 0.34, -h * 1.15), Vector2(-w * 0.12, -h * 1.5 - rear),
		Vector2(w * 0.08, -h * 1.38 - rear), Vector2(w * 0.2, -h * 0.85), Vector2(w * 0.05, -h * 0.6)])
	_ink_poly(hump, acc.darkened(0.25).lerp(body, 0.3))
	# mud lumps
	PaintFx.circle(self, Vector2(-w * 0.2, -h * 1.05), 4.0, body.darkened(0.3))
	PaintFx.circle(self, Vector2(-w * 0.02, -h * 1.15), 3.0, body.darkened(0.3))
	var reed := Color(String(look.get("reed", "#8a9a4a")))
	for i in 2:
		var root := Vector2(-w * 0.2 + i * w * 0.18, -h * 1.35 - rear)
		for j in 3:
			var sway := sin(a * 2.0 + i + j * 0.7) * 3.0
			var tip := root + Vector2((j - 1) * 6.0 + sway, -h * (0.55 + 0.12 * j))
			PaintFx.line(self, root, tip, INK, INK_W + 2.0)
			PaintFx.line(self, root, tip, reed, 2.0)
		var head := root + Vector2(sin(a * 2.0 + i) * 3.0, -h * 0.7)
		draw_set_transform(head, 0.0, Vector2(0.55, 1.0))
		PaintFx.circle(self, Vector2.ZERO, 5.5, INK)
		PaintFx.circle(self, Vector2.ZERO, 4.0, Color("#5a3a22"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# a drip running down the side
	var d := fmod(a * 0.8, 1.0)
	PaintFx.circle(self, Vector2(w * 0.15, -h * (0.9 - 0.5 * d)), 2.5, Color(body.darkened(0.2), 1.0 - d))

## Ырка: long thin legs under a body lifted look.lift px (the sprite is lifted).
func _long_legs(w: float, h: float, body: Color, acc: Color, a: float) -> void:
	var lift := lift_of(look)
	if lift <= 0.0:
		return
	var run := enemy.st == "run" or enemy.st == "hop"
	for i in 4:
		var x := -w * 0.32 + i * w * 0.2
		var sw := sin(a * 14.0 + i * 1.7) * 6.0 if run else 0.0
		var top := Vector2(x, -lift - 4.0)
		var knee := Vector2(x + 4.0 + sw * 0.5, -lift * 0.5)
		var foot := Vector2(x + sw, 0.0)
		PaintFx.polyline(self, PackedVector2Array([top, knee, foot]), INK, 6.0)
		PaintFx.polyline(self, PackedVector2Array([top, knee, foot]), body.lightened(0.1), 3.0)
	# gaunt ribs over the lifted chest
	for r in 3:
		var x := -w * 0.05 + r * 5.0
		PaintFx.line(self, Vector2(x, -h * 0.55), Vector2(x - 3.0, -h * 0.4), Color(acc, 0.8), 1.5)

## Вьюжница: a wide torn skirt like a fan of snow; it opens in the cast (the telegraph).
func _fan_skirt(w: float, h: float, acc: Color, a: float) -> void:
	var k := 0.0
	if enemy.st == "cast":
		k = 1.0 - clampf(enemy.t / maxf(enemy.stat("cast"), 0.01), 0.0, 1.0)
	var spread := 0.55 + 0.6 * k
	var top := Vector2(0, -h * 0.55)
	var n := 7
	for i in n:
		var ang := PI / 2.0 + (float(i) - float(n - 1) / 2.0) / float(n - 1) * 2.0 * spread
		var len := h * (0.62 + 0.08 * sin(a * 3.0 + i))
		var tip := top + Vector2(cos(ang), sin(ang)) * len
		var side := Vector2(-sin(ang), cos(ang)) * (w * 0.38)
		var tooth := PackedVector2Array([top + side * 0.3, tip + side * 0.5, tip + Vector2(cos(ang), sin(ang)) * 6.0, tip - side * 0.5, top - side * 0.3])
		_ink_poly(tooth, acc.lerp(Color.WHITE, 0.25 + 0.25 * (i % 2)), INK_W * 0.6)
		PaintFx.circle(self, tip, 2.5, Color(1, 1, 1, 0.85))
	if k > 0.0:
		PaintFx.arc(self, top, h * 0.7, PI / 2.0 - spread, PI / 2.0 + spread, 24, Color(1, 1, 1, 0.35 + 0.5 * k), 3.0)

## Блуд: a second pale face on the back of the head (and the taller body of the sheet).
func _two_faces(w: float, h: float, acc: Color) -> void:
	var eye := Color(String(enemy.stats.get("eye", "#9fffb0")))
	if enemy.head_off:
		return
	for f: float in [-1.0]:
		var c := Vector2(f * w * float(look.get("face_dx", 0.3)), -h * float(look.get("face_y", 1.0)))
		draw_set_transform(c, 0.0, Vector2(0.8, 1.0))
		PaintFx.circle(self, Vector2.ZERO, 8.5, INK)
		PaintFx.circle(self, Vector2.ZERO, 7.0, acc)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var fx := f * 2.5
		PaintFx.circle(self, c + Vector2(-2.5 + fx * 0.4, -1.5), 1.8, eye)
		PaintFx.circle(self, c + Vector2(2.5 + fx * 0.4, -1.5), 1.8, eye)
		PaintFx.line(self, c + Vector2(-3.0, 3.5), c + Vector2(3.0, 3.5), INK, 1.5)

## Вештица: long hair trailing behind the body, waving.
func _hair(w: float, h: float, a: float) -> void:
	var col := Color(String(look.get("accent", "#1a1418")))
	var root := Vector2(-w * 0.05, -h * 0.75)
	var trail := 1.4 if enemy.st == "swoop" else 1.0
	for s in 5:
		var pts := PackedVector2Array()
		for i in 7:
			var u := float(i) / 6.0
			pts.append(root + Vector2(-u * w * 1.1 * trail, (s - 2) * 3.0 + u * h * 0.5 + sin(a * 5.0 + u * 5.0 + s) * 5.0 * u))
		PaintFx.polyline(self, pts, INK, 5.0)
		PaintFx.polyline(self, pts, col.lightened(0.08 * s), 2.5)

## Знаменосец: a tall ragged banner on a pole over the shield.
func _banner(w: float, h: float, acc: Color, a: float) -> void:
	var cloth := Color(String(look.get("cloth", "#1c1622")))
	var px := w * 0.55
	var top := Vector2(px, -h * 1.75)
	PaintFx.line(self, Vector2(px, -h * 0.2), top, INK, 6.0)
	PaintFx.line(self, Vector2(px, -h * 0.2), top, Color("#6a5a3a"), 3.0)
	PaintFx.circle(self, top, 4.0, Color(String(enemy.stats.get("shield_rim", "#c9b88a"))))
	# The cloth hangs from the pole at x 0: no extra point beside it (a point on
	# the top edge's first segment leaves a polygon that cannot be triangulated).
	var flag := PackedVector2Array()
	var n := 5
	for i in n + 1:
		var u := float(i) / float(n)
		flag.append(top + Vector2(-u * w * 0.9, 6.0 + sin(a * 3.0 + u * 4.0) * 3.0 * u))
	for i in n + 1:
		var u := 1.0 - float(i) / float(n)
		var rag := (8.0 if i % 2 == 0 else 0.0)
		flag.append(top + Vector2(-u * w * 0.9, h * 0.5 + rag + sin(a * 3.0 + u * 4.0) * 3.0 * u))
	_ink_poly(flag, cloth)
	PaintFx.polyline(self, flag, Color(String(enemy.stats.get("shield_rim", "#c9b88a")), 0.7), 1.5)
	# the host's sign: a pale ring with a bar on the cloth
	var mid := top + Vector2(-w * 0.45, h * 0.28)
	PaintFx.arc(self, mid, 7.0, 0.0, TAU, 16, acc.lightened(0.5), 2.5)
	PaintFx.line(self, mid + Vector2(0, -9), mid + Vector2(0, 9), acc.lightened(0.5), 2.0)
