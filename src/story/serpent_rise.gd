## Б6: the Змей Горыныч rising out of the river or the fire, painted on the PC
## (tools/asset-pipeline/navart/gorynych_rise.py): a strip of FRAMES cells,
## facing left, each cell's bottom edge the water line. Frames 0..RISE-1 rise
## with the scene's `serpent` share, the rest sway in a loop once he is up.
## A child of Prologue and Finale drawn behind the level (z_index -1), so the
## bridge deck hides where he leaves the water.
class_name SerpentRise
extends Node2D

const ART := "res://assets/art/sprites/enemies_drawn/gorynych/gorynych_rise.webp"
const CELL := Vector2(640, 457)
const FRAMES := 6
const RISE := 4

## Rise share 0..1 (the scene's `serpent`); 0 hides him.
var k: float = 0.0
## Where the water line of the cell sits (centre), local px.
var foot: Vector2 = Vector2.ZERO
## Drawn height, px.
var h: float = 520.0
## Frames per second of the risen sway loop.
var sway_fps: float = 3.0
## Tint (the fire's glow, a fade).
var mod: Color = Color.WHITE
var _tex: Texture2D

func _init() -> void:
	z_index = -1
	_tex = texture()

## Frame for the rise share `share` (0..1) at time `t` s; `fps` paces the
## loop of the risen frames. Pure (tested).
static func frame(share: float, t: float, fps: float) -> int:
	if share < 1.0:
		return clampi(int(floorf(maxf(share, 0.0) * RISE)), 0, RISE - 1)
	return RISE + int(floorf(t * fps)) % (FRAMES - RISE)

## The painted strip, or null when it is not shipped (the scenes keep their
## drawn stand-in then).
static func texture() -> Texture2D:
	return load(ART) as Texture2D if ResourceLoader.exists(ART) else null

## True when the painted strip is loaded.
func has_art() -> bool:
	return _tex != null

func _draw() -> void:
	if _tex == null or k <= 0.0:
		return
	var f := frame(k, Time.get_ticks_msec() / 1000.0, sway_fps)
	var w := CELL.x * h / CELL.y
	draw_texture_rect_region(_tex, Rect2(foot.x - w * 0.5, foot.y - h, w, h), Rect2(Vector2(CELL.x * f, 0), CELL), mod)
