## Решётка (LD-2, legend `Q`): a column of iron bars, solid in the dark and
## raised while a lit Svetets holds it in its light. It never shuts on the hero:
## while he stands in it, it stays up. open_in() is pure (tests).
class_name LightGrate
extends Node2D

var world: World
## Bars rect (world px).
var rect: Rect2 = Rect2()
var open: bool = false
var _body: CollisionShape2D
var _lift: float = 0.0

## LD-9 B6 art (PieceArt): a two-bar strip of the bone grate, closed, and its
## raised teeth.
const ART_CLOSED: String = "koschei/portcullis_closed"
const ART_RAISED: String = "koschei/portcullis_raised"
## Root of the art (tests point it elsewhere to check the fallback).
var art_root: String = PieceArt.DIR
var tex_closed: Texture2D
var tex_raised: Texture2D

## Loads the painted grate; false when it is missing (procedural fallback).
func load_art() -> bool:
	tex_closed = PieceArt.tex(ART_CLOSED, art_root)
	tex_raised = PieceArt.tex(ART_RAISED, art_root)
	return has_art()

## True when both states are painted.
func has_art() -> bool:
	return tex_closed != null and tex_raised != null

## The state texture shown when fully open / shut (null without art).
func state_tex() -> Texture2D:
	if not has_art():
		return null
	return tex_raised if open else tex_closed

## True when a light circle Vector3(x, y, r) of `lights` reaches the grate
## rect `r` (its nearest point within the radius). Pure.
static func open_in(r: Rect2, lights: Array) -> bool:
	for c: Vector3 in lights:
		var p := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
		if p.distance_to(Vector2(c.x, c.y)) <= c.z:
			return true
	return false

func _ready() -> void:
	load_art()
	var body := StaticBody2D.new()
	body.collision_layer = 1
	_body = CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	_body.shape = shape
	_body.position = rect.get_center()
	body.add_child(_body)
	add_child(body)

## Light circles of the lit svetets now.
func _lights() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group(Brazier.GROUP):
		var s := n as Svetets
		if s and s.lit:
			out.append(s.light_circle())
	return out

func _physics_process(dt: float) -> void:
	var want := open_in(rect, _lights())
	if not want and open:
		var p := world.player if world else null
		if p and is_instance_valid(p) and rect.grow_individual(Player.W / 2.0, Player.H, Player.W / 2.0, 0.0).has_point(p.position):
			want = true
	if want != open:
		open = want
		_body.set_deferred("disabled", open)
		Audio.play_at(&"gate_whoosh", rect.get_center())
	_lift = move_toward(_lift, 1.0 if open else 0.0, dt * 4.0)
	queue_redraw()

func _draw() -> void:
	if has_art():
		_draw_art()
		return
	var up := rect.size.y * 0.85 * _lift
	var r := Rect2(rect.position.x, rect.position.y - up, rect.size.x, rect.size.y)
	var iron := Color("#1a2220")
	var patina := Color("#9fe0c8", 0.55)
	draw_rect(Rect2(r.position.x + 2, r.position.y, r.size.x - 4, 6), iron)
	var n := 4
	for i in n:
		var x := r.position.x + 5.0 + i * (r.size.x - 10.0) / (n - 1)
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), iron, 5.0)
		draw_line(Vector2(x - 1, r.position.y), Vector2(x - 1, r.end.y), patina, 1.0)
	draw_line(Vector2(r.position.x, r.position.y + r.size.y * 0.5), Vector2(r.end.x, r.position.y + r.size.y * 0.5), iron, 4.0)

## The painted grate: the closed strip fitted to the column (the rect's width;
## a shorter column shows the strip's lower part, a taller one stretches it)
## slides up and fades as it lifts, the raised teeth fade in under the top.
func _draw_art() -> void:
	var w := rect.size.x
	var hc := w * float(tex_closed.get_height()) / float(tex_closed.get_width())
	var src := Rect2(0, 0, tex_closed.get_width(), tex_closed.get_height())
	if hc > rect.size.y:
		var keep := float(tex_closed.get_height()) * rect.size.y / hc
		src = Rect2(0, tex_closed.get_height() - keep, tex_closed.get_width(), keep)
	if _lift < 1.0:
		var up := rect.size.y * 0.35 * _lift
		draw_texture_rect_region(tex_closed, Rect2(rect.position.x, rect.position.y - up, w, rect.size.y), src, Color(1, 1, 1, 1.0 - _lift))
	if _lift > 0.0:
		var hr := w * float(tex_raised.get_height()) / float(tex_raised.get_width())
		draw_texture_rect(tex_raised, Rect2(rect.position.x, rect.position.y, w, minf(hr, rect.size.y)), false, Color(1, 1, 1, _lift))
