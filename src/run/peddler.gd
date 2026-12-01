## Коробейник at the Привал (redesign-plan С-10): the Офеня of the Застава with
## his box on his back. Reuses the drawn Офеня sheets (NpcSprite "ofenya") and
## draws his painted box (the PC art, navart/props_cut.py; shapes without it); without
## art, a procedural figure. E near him -> `used` (RunDirector opens the shop).
## Visual + trigger only: the goods and prices live in PeddlerRules.
class_name Peddler
extends Node2D

## The hero pressed E near the peddler.
signal used

const INK: Color = Color("#0e0a08")

var world: World
var reach: float = 110.0
var near: bool = false
## Goods left unsold (the box shows a lit lid while any are left).
var left: int = 3
var _sprite: NpcSprite
var _t: float = 0.0
## The painted box (the PC art, navart/props_cut.py), loaded in _ready; null = shapes.
var _box: Texture2D
const BOX_ART: String = "res://assets/art/props/peddler_box.webp"
const BOX_H: float = 74.0

func _ready() -> void:
	z_index = -1
	_box = load(BOX_ART) as Texture2D if ResourceLoader.exists(BOX_ART) else null
	if NpcSprite.has_art("ofenya"):
		_sprite = NpcSprite.new()
		_sprite.npc = "ofenya"
		_sprite.face = 1.0
		add_child(_sprite)

func _physics_process(dt: float) -> void:
	_t += dt
	var p := world.player if world else null
	near = p != null and is_instance_valid(p) and not p.dead and absf(p.position.x - position.x) < reach
	if near and not p.scripted and Input.is_action_just_pressed(&"interact"):
		used.emit()
	queue_redraw()

func _draw() -> void:
	var font: Font = UiFont.get_font()
	var h := NpcSprite.height_of("ofenya") if _sprite else 0.0
	if _sprite == null:  # placeholder figure: coat, hat, beard
		draw_rect(Rect2(-22, -110, 44, 110), INK)
		draw_rect(Rect2(-18, -106, 36, 104), Color("#3E4A5A"))
		draw_circle(Vector2(0, -126), 20.0, INK)
		draw_circle(Vector2(0, -126), 16.0, Color("#c8b49a"))
		draw_rect(Rect2(-24, -150, 48, 12), INK)
		h = 150.0
	# the peddler's box on the ground beside him
	var bx := Rect2(30, -54, 64, 54)
	if _box:
		var sz := _box.get_size() * (BOX_H / _box.get_height())
		bx = Rect2(Vector2(30, -sz.y + 2.0), sz)
		draw_texture_rect(_box, bx, false, Color.WHITE if left > 0 else Color(0.7, 0.68, 0.72))
	else:
		draw_rect(bx.grow(4.0), INK)
		draw_rect(bx, Color("#5a3e2a"))
		draw_rect(Rect2(bx.position, Vector2(bx.size.x, 12)), Color("#B3262E") if left > 0 else Color("#4a3a30"))
	if left > 0 and _box == null:
		var k := 0.5 + 0.5 * sin(_t * 3.0)
		draw_circle(bx.position + Vector2(bx.size.x / 2.0, -10), 10.0 + 3.0 * k, Color(0.55, 0.62, 1.0, 0.25 + 0.2 * k))
	if DeathPull.showing():
		return  # ТЗ N-3: no name tag over the death line
	var tag := "Коробейник" + ("  [E] товар" if near and left > 0 else "")
	var y := -h - 20.0
	draw_string_outline(font, Vector2(-160, y), Loc.t(tag), HORIZONTAL_ALIGNMENT_CENTER, 320, UiFont.px(24), 6, INK)
	draw_string(font, Vector2(-160, y), Loc.t(tag), HORIZONTAL_ALIGNMENT_CENTER, 320, UiFont.px(24), Color("#e8d8b8"))
