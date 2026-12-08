## «Трофей хозяина» on the floor where a Хозяин места fell
## (design/gdd/mini-boss-rewards.md). The hero presses interact in front of it
## and Ждан picks it up (his line floats over him). With «Хозяйский выбор»
## (every host sealed, TrophyRules.choice_open) two medallions lie side by
## side: the normal trophy, and the «заветный» one (its boss mod at
## zavet_mult, no run passive); taking one leaves the other. The RunDirector
## records the take (RunState.trophies). Drawn in code, comic ink outline.
class_name TrophyPickup
extends Node2D

const INK: Color = Color("#0e0a08")

var director: RunDirector
var world: World
## Mini-boss id of the trophy and whether the «заветный» choice lies too.
var mb_id: String = ""
var choice: bool = false
var taken: bool = false
var _t: float = 0.0

func _row() -> Dictionary:
	return (Tune.table(MiniBossRules.TABLE).get(mb_id, {}) as Dictionary).get("trophy", {})

## World x of medallion `i` (0 = normal, 1 = заветный).
func slot_x(i: int) -> float:
	if not choice:
		return position.x
	return position.x + (float(i) - 0.5) * Tune.f("knight_stone_gap")

## Index of the medallion within door_reach of `x`, -1 when none.
func nearest(x: float) -> int:
	for i in (2 if choice else 1):
		if absf(x - slot_x(i)) < Tune.f("door_reach"):
			return i
	return -1

## Takes medallion `i` (once): the director records it.
func take(i: int) -> void:
	if taken:
		return
	taken = true
	if director:
		director.take_trophy(mb_id, i == 1)
	queue_free()

func _ready() -> void:
	add_to_group(UiState.HINT_GROUP)
	trophy_art(String(_row().get("icon", "")))

func _physics_process(dt: float) -> void:
	_t += dt
	var p := world.player if world else null
	if not taken and p and is_instance_valid(p) and not p.scripted and Input.is_action_just_pressed(&"interact"):
		var i := nearest(p.position.x)
		if i >= 0:
			take(i)
	queue_redraw()

## Painted trophy of a host (mini_bosses.json trophy.icon), drawn ART_H px
## tall: assets/art/props/trophy_<icon>.webp, null when missing.
const ART_PATH: String = "res://assets/art/props/trophy_%s.webp"
const ART_H: float = 64.0

static var _arts: Dictionary = {}

## Loaded once and kept: a texture first loaded inside _draw() stays blank
## (white) under the compatibility renderer, so callers warm it in _ready().
static func trophy_art(icon: String) -> Texture2D:
	if not _arts.has(icon):
		var p := ART_PATH % icon
		_arts[icon] = load(p) as Texture2D if icon != "" and ResourceLoader.exists(p) else null
	return _arts[icon]

func _draw() -> void:
	var r := _row()
	var col := Color(String(r.get("colour", "#ffffff")))
	var p := world.player if world else null
	for i in (2 if choice else 1):
		var c := Vector2(slot_x(i) - position.x, -46.0 + sin(_t * 2.6 + i) * 5.0)
		for k in 4:
			draw_circle(c, 46.0 - k * 8.0, Color(col, 0.06 * (k + 1)))
		var art := trophy_art(String(r.get("icon", "")))
		if art != null:
			# texture audit 2026-12-08: the painted trophy (trophy_<icon>.webp)
			# instead of a flat pentagon; the «заветный» one burns red
			var ah := ART_H
			var aw := ah * art.get_width() / float(art.get_height())
			draw_texture_rect(art, Rect2(c - Vector2(aw, ah) * 0.5, Vector2(aw, ah)), false, Color.WHITE if i == 0 else Color(1.0, 0.62, 0.5))
		else:
			var pts := PackedVector2Array([c + Vector2(0, -22), c + Vector2(17, -6), c + Vector2(11, 18), c + Vector2(-11, 18), c + Vector2(-17, -6)])
			draw_colored_polygon(pts, col if i == 0 else col.lerp(Color("#ff5a3a"), 0.45))
			var closed := pts.duplicate()
			closed.append(pts[0])
			draw_polyline(closed, INK, 4.0)
			draw_circle(c + Vector2(-4, -6), 4.0, Color(1, 1, 1, 0.6))
		if UiState.modal_open:
			continue  # UX-8: no world hint under a modal screen
		var label := String(r.get("name", "Трофей")) + ("" if i == 0 else " — заветный")
		WorldText.glow(self, c + Vector2(-110, -36), Loc.t(label), HORIZONTAL_ALIGNMENT_CENTER, 220, UiFont.px(16), col.lightened(0.35))
		if p and is_instance_valid(p) and absf(p.position.x - slot_x(i)) < Tune.f("door_reach"):
			WorldText.glow(self, c + Vector2(-80, 46), GameSettings.prompt("E — взять"), HORIZONTAL_ALIGNMENT_CENTER, 160, UiFont.px(15), Color.WHITE)
