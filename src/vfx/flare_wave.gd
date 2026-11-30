## The painted ring of the Flare light wave (CD-2; art assets/art/fx/
## fx_vspyshka_wave_alpha.png, 6 frames of 512 px, a ring that widens and
## melts). On Events.flare_fired it runs once from the hero: over `time` s the
## ring grows from the light radius at the shot (× from_k) to `to_px`, the sheet
## frames stepping with it, drawn additively above the darkness so it reads as
## light. Values: assets/data/vfx.json "flare_wave". Darkness adds it as its child.
## Example: `var fw := FlareWave.new(); fw.hero_of = func() -> Vector2: return hero.position; add_child(fw)`
class_name FlareWave
extends Node2D

## vfx.json "flare_wave" (file, frames, cell, ring_r per frame in cell px, time, from_k, to_px, alpha).
var spec: Dictionary = {}
## Where the ring is centred (the hero's light centre), asked each frame.
var hero_of: Callable
## Light radius px when the Flare fired (the ring starts there).
var r0: float = 200.0
## Seconds since the Flare, < 0 = idle.
var t: float = -1.0
var _tex: Texture2D

## Sheet frame for `p` (0..1 of the run) of `frames` frames.
static func frame_at(p: float, frames: int) -> int:
	return clampi(int(floor(clampf(p, 0.0, 0.9999) * frames)), 0, frames - 1)

## Ring radius px at `p` (0..1): from `from_r` out to `to_r`, fast then slow (ease-out).
static func radius_at(p: float, from_r: float, to_r: float) -> float:
	var k := clampf(p, 0.0, 1.0)
	return lerpf(from_r, to_r, 1.0 - (1.0 - k) * (1.0 - k))

func _ready() -> void:
	if spec.is_empty():
		spec = (Tune.table("vfx").get("flare_wave", {}) as Dictionary)
	var path := String(spec.get("file", ""))
	_tex = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_process(false)

## The Flare fired with the light at `radius` px: the ring starts.
func fire(radius: float) -> void:
	if _tex == null:
		return
	r0 = radius * float(spec.get("from_k", 1.0))
	t = 0.0
	set_process(true)
	queue_redraw()

func _process(dt: float) -> void:
	t += dt
	if t >= float(spec.get("time", 0.55)):
		t = -1.0
		set_process(false)
	queue_redraw()

func _draw() -> void:
	if t < 0.0 or _tex == null or not hero_of.is_valid():
		return
	var p := t / maxf(0.01, float(spec.get("time", 0.55)))
	var n := int(spec.get("frames", 6))
	var i := frame_at(p, n)
	var cell := float(spec.get("cell", 512))
	var rr: Array = spec.get("ring_r", [])
	var ring := float(rr[i]) if i < rr.size() else cell * 0.4
	var r := radius_at(p, r0, float(spec.get("to_px", 1100.0)))
	var s := r / maxf(1.0, ring)  # the painted ring lands on the wave front
	var c: Vector2 = hero_of.call()
	var half := cell * s * 0.5
	draw_texture_rect_region(_tex, Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0),
		Rect2(i * cell, 0, cell, cell), Color(1, 1, 1, float(spec.get("alpha", 0.9))))
