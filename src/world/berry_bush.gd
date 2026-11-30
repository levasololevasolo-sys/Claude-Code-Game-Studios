## A berry bush of an overgrown room (redesign plan У-13 «заросло»): an Enemy
## prop like BreakableWall, so every hit source finds it; the first hit drops
## its berries and heals the hero heal_pct of max hp (mutators.json). Never
## wakes, acts, gives embers or counts for the room clear.
class_name BerryBush
extends Enemy

const INK: Color = Color("#0e0a08")
## Painted bush (tools/asset-pipeline/navart/berry_bush.py): with berries, picked.
const ART_FULL: String = "res://assets/art/props/berry_bush_full.webp"
const ART_PICKED: String = "res://assets/art/props/berry_bush_picked.webp"
## Drawn height in world px (the hit box stays w x h).
const ART_H: float = 74.0

var _full: Texture2D
var _picked: Texture2D

var heal_pct: float = 0.08
var picked: bool = false

func _load_stats() -> void:
	kind_id = "berry_bush"
	prop = true
	stats = { "embers": 0, "color": "#2e4a34", "eye": "#000000" }
	max_hp = 1.0
	weight = 99.0
	w = 56.0
	h = 44.0
	if ResourceLoader.exists(ART_FULL):
		_full = load(ART_FULL) as Texture2D
	if ResourceLoader.exists(ART_PICKED):
		_picked = load(ART_PICKED) as Texture2D

func _behave(_dt: float) -> void:
	pass

## Margin for the on-screen redraw check, px.
const VIEW_PAD: float = 200.0
var _was_near: bool = true

func _physics_process(dt: float) -> void:
	flash -= dt
	var near := ViewCull.near(self, Rect2(-120, -200, 240, 240), VIEW_PAD)
	if near or _was_near:
		queue_redraw()  # off screen it is not redrawn (180 FPS work)
	_was_near = near

## The first hit picks the berries: heals the hero once. No damage, no embers.
func hurt(_hit: Hit) -> float:
	if picked:
		return 0.0
	picked = true
	flash = Tune.f("enemy_flash_time")
	var p := world.player if world else null
	if p and is_instance_valid(p) and not p.dead:
		p.hp = Legacy.heal_pct(p.hp, heal_pct)  # balance pass 3: was capped at the bare 100 hp
		world.add_ring(position + Vector2(0, -20), 50.0)
	return 0.0

## The texture for the bush's state: picked or full; null without the art.
func art() -> Texture2D:
	return _picked if picked else _full

func _draw() -> void:
	var tex := art()
	if tex:
		var dw := ART_H * tex.get_width() / float(tex.get_height())
		var mod := Color(3, 3, 3) if flash > 0.0 else Color.WHITE
		draw_texture_rect(tex, Rect2(-dw * 0.5, -ART_H + 2.0, dw, ART_H), false, mod)
		return
	var leaf := Color("#3c6a4a") if flash <= 0.0 else Color.WHITE
	for k in 5:
		var c := Vector2(-20 + k * 10, -16 - (8 if k % 2 == 0 else 18))
		draw_circle(c, 17.0, INK)
	for k in 5:
		var c2 := Vector2(-20 + k * 10, -16 - (8 if k % 2 == 0 else 18))
		draw_circle(c2, 13.0, leaf)
	if not picked:
		for k in 6:
			var b := Vector2(-18 + k * 7, -18 - (k % 3) * 8)
			draw_circle(b, 4.5, INK)
			draw_circle(b, 3.0, Color("#d23a5a"))
