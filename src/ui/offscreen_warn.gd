## Edge arrows for attacks from beyond the frame (review P0-2, accessibility):
## every enemy winding up an attack off screen gets a pulsing arrow at the
## screen edge on its side, in its wind-up colour. Display only: reads the
## enemies group. Numbers: tuning.json offscreen_arrow_* keys.
class_name OffscreenWarn
extends Control

## One per arrow this frame: Vector3(x, y, angle) in local px (reused).
var _arrows: Array[Vector3] = []
var _cols: Array[Color] = []
var _t: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

## Where on the screen rect `r` the arrow toward point `p` sits, inset by `inset`
## px, and its angle (pure, tested). Vector3(x, y, angle); p inside r gives the
## clamped point too.
## Nodes in this group that are not enemies but still come from beyond the
## frame (a floor wave, a thrown wave) and answer threat_point() -> Vector2 or
## null, and threat_color() -> Color.
const GROUP: StringName = &"offscreen_threats"

static func edge_point(r: Rect2, p: Vector2, inset: float) -> Vector3:
	var c := r.get_center()
	var inner := r.grow(-inset)
	var q := Vector2(clampf(p.x, inner.position.x, inner.end.x), clampf(p.y, inner.position.y, inner.end.y))
	return Vector3(q.x, q.y, (p - c).angle())

func _process(dt: float) -> void:
	_t += dt
	_arrows.clear()
	_cols.clear()
	if not is_visible_in_tree():
		return
	var inv := get_global_transform_with_canvas().affine_inverse()
	var view := inv * get_viewport().get_visible_rect()
	var inset := Tune.f("offscreen_arrow_inset")
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.dead or not e.is_winding():
			continue
		var p := inv * e.get_global_transform_with_canvas() * (e.center() - e.position)
		if view.has_point(p):
			continue
		_arrows.append(edge_point(view, p, inset))
		_cols.append(Color(String(e.stats.get("eye", "#ff6a3a"))))
	for n in get_tree().get_nodes_in_group(GROUP):
		var tp: Variant = n.call("threat_point") if n.has_method("threat_point") else null
		if not (tp is Vector2) or not (n is CanvasItem):
			continue
		var p2 := inv * (n as CanvasItem).get_global_transform_with_canvas() * ((tp as Vector2) - (n as Node2D).position)
		if view.has_point(p2):
			continue
		_arrows.append(edge_point(view, p2, inset))
		_cols.append(n.call("threat_color") if n.has_method("threat_color") else Color("#ff6a3a"))
	queue_redraw()

func _draw() -> void:
	var sz := Tune.f("offscreen_arrow_size")
	var pulse := 0.65 + 0.35 * sin(_t * 12.0)
	for i in _arrows.size():
		var a := _arrows[i]
		var at := Vector2(a.x, a.y)
		var dir := Vector2.from_angle(a.z)
		var side := dir.orthogonal()
		var tip := at + dir * sz * 0.6
		var pts := PackedVector2Array([tip, at - dir * sz * 0.5 + side * sz * 0.55, at - dir * sz * 0.5 - side * sz * 0.55])
		draw_colored_polygon(pts, Color(0.05, 0.02, 0.02, 0.7 * pulse))
		var inner := PackedVector2Array([tip - dir * 4.0, pts[1] * 0.85 + at * 0.15, pts[2] * 0.85 + at * 0.15])
		draw_colored_polygon(inner, Color(_cols[i], pulse))
