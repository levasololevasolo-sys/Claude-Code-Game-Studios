## Sun shafts over the far layers of a day location (owner 2026-11-30: the
## forest «day with sun shafts through the canopy»): a view-sized quad with
## assets/shaders/canvas_sun_rays.gdshader, following the camera, drawn by the
## Backdrop between its far and middle layers. Shown in open-sky rooms only
## (World.surface), fading in and out over `fade` s. Visual only.
## Data: the "rays" block of a visuals.json style or its time_of_day row:
## {col, a, origin: [x, y], count, sharp, reach, drift, over_scale, fade}.
class_name SunRays
extends Node2D

const SHADER_PATH: String = "res://assets/shaders/canvas_sun_rays.gdshader"
## The quad is this many view sizes wide and tall (camera zoom margin).
const VIEW_K: float = 1.6

var spec: Dictionary = {}
## 0..1 visibility now.
var k: float = 1.0
var _rect: ColorRect
var _mat: ShaderMaterial

## z_index for the rays: just above the last layer whose scroll scale is at or
## under `over_scale` (the far layers), so the middle layers stand in front. Pure.
## E.g. layer_z([{"scale": 0.12}, {"scale": 0.35}, {"scale": 0.6}], 0.4) == 2.
static func layer_z(layers: Array, over_scale: float) -> int:
	var z := 0
	for i in layers.size():
		var l: Variant = layers[i]
		if l is Dictionary and float((l as Dictionary).get("scale", 0.5)) <= over_scale:
			z = i + 1
	return z

func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load(SHADER_PATH) as Shader
	var c := Color(String(spec.get("col", "#fff0b4")))
	c.a = float(spec.get("a", 0.35))
	_mat.set_shader_parameter("ray_col", c)
	var o: Array = spec.get("origin", [0.3, -0.25])
	_mat.set_shader_parameter("origin", Vector2(float(o[0]), float(o[1])))
	for key: String in ["count", "sharp", "reach", "drift"]:
		if spec.has(key):
			_mat.set_shader_parameter(key, float(spec[key]))
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)
	k = 1.0 if _on() else 0.0

func _on() -> bool:
	var w := _world()
	return w == null or w.surface

func _world() -> World:
	var n := get_parent()
	while n != null and not (n is World):
		n = n.get_parent()
	return n as World

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_2d()
	var view := get_viewport_rect().size / (cam.zoom if cam else Vector2.ONE)
	var size := view * VIEW_K
	var c := cam.get_screen_center_position() if cam else view / 2.0
	_rect.size = size
	global_position = c - size / 2.0
	k = move_toward(k, 1.0 if _on() else 0.0, dt / maxf(float(spec.get("fade", 1.0)), 0.01))
	_mat.set_shader_parameter("k", k)
	visible = k > 0.001
