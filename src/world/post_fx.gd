## Full-screen post-processing layer (visual-upgrade-plan §2.4, §2.6): bloom,
## grading, vignette and grain from assets/shaders/post_fx.gdshader, set from the
## "post" block of a visuals.json style. Sits above the world and below the HUD.
class_name PostFx
extends CanvasLayer

const SHADER_PATH: String = "res://assets/shaders/post_fx.gdshader"
const LAYER: int = 1

## Group the layer is in, so the Vfx finds it for the parry wave.
const GROUP: StringName = &"post_fx"
## visuals.json "parry_wave" defaults: seconds, ring radius and width (share
## of the screen height), bend strength (screen uv).
const WAVE: Dictionary = { "dur": 0.35, "radius": 0.32, "width": 0.05, "amp": 0.018 }

var _mat: ShaderMaterial
var _wave_left: float = 0.0
var _wave_dur: float = 0.35

## Builds the layer for one visuals.json "post" block.
static func make(post: Dictionary) -> PostFx:
	var l := PostFx.new()
	l.layer = LAYER
	l.add_to_group(GROUP)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_PATH) as Shader
	m.set_shader_parameter("vignette", float(post.get("vignette", 0.3)))
	m.set_shader_parameter("vignette_col", Color(String(post.get("vignette_col", "#070a14"))))
	m.set_shader_parameter("shadow_tint", Color(String(post.get("shadow", "#1a2a50"))))
	m.set_shader_parameter("light_tint", Color(String(post.get("light", "#ffd8a0"))))
	m.set_shader_parameter("sat", float(post.get("sat", 0.95)))
	m.set_shader_parameter("tone", float(post.get("tone", 0.18)))
	m.set_shader_parameter("glow_thr", float(post.get("glow_thr", 0.65)))
	m.set_shader_parameter("glow", float(post.get("glow", 0.7)))
	m.set_shader_parameter("grain", float(post.get("grain", 0.035)))
	r.material = m
	l._mat = m
	l.add_child(r)
	return l

## Life 0..1 of a wave with `left` of `dur` s to go; -1 = off. Pure.
static func wave_k(left: float, dur: float) -> float:
	if left <= 0.0 or dur <= 0.0:
		return -1.0
	return clampf(1.0 - left / dur, 0.0, 1.0)

## Starts a shock wave ring at `screen_uv` (0..1 of the viewport).
func shockwave(screen_uv: Vector2) -> void:
	if _mat == null or GameSettings.reduce_motion_on:  # «Меньше движения» (И-10)
		return
	var w: Dictionary = WAVE.duplicate()
	if Tune.data:
		w.merge(Tune.table("visuals").get("parry_wave", {}) as Dictionary, true)
	_wave_dur = float(w.dur)
	_wave_left = _wave_dur
	_mat.set_shader_parameter("wave_center", screen_uv)
	_mat.set_shader_parameter("wave_r", float(w.radius))
	_mat.set_shader_parameter("wave_w", float(w.width))
	_mat.set_shader_parameter("wave_amp", float(w.amp))

func _process(dt: float) -> void:
	if _mat == null or _wave_left <= 0.0:
		return
	# Real time: hitstop freezes the world on a parry, the wave still spreads.
	_wave_left -= dt / maxf(Engine.time_scale, 0.01)
	_mat.set_shader_parameter("wave_t", wave_k(_wave_left, _wave_dur))
