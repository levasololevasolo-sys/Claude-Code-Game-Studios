## Гнездо of the nest encounter (redesign plan У-2, EncounterSite): a mound of
## twigs and pale eggs that broods while it stands. Any hits_max hits (strike,
## shot, Flare) break it. An Enemy so every hit source finds it, but a `prop`
## like BreakableWall: it never wakes, acts, gives embers or counts for a clear.
## Look: a painted heap of twigs (the PC art cut by navart/props_cut.py: nest_back / nest_front, the
## eggs drawn between them so they sit in the bowl), art_w px wide; fewer eggs
## as it takes hits. Drawn procedurally only when the art is missing.
class_name EncounterNest
extends Enemy

## Hits taken / hits that break it (encounters.json kinds.nest.nest_hits).
var hits: int = 0
var hits_max: int = 9

func _load_stats() -> void:
	kind_id = "nest"
	prop = true
	stats = { "embers": 0, "color": "#5a4632", "eye": "#000000" }
	max_hp = 1.0
	weight = 99.0
	w = 110.0
	h = 70.0

## Painted layers (loaded on entering the tree: a texture first loaded in _draw
## stays blank on the compatibility renderer); null without art.
var _back: Texture2D
var _front: Texture2D
## Width the painted nest is drawn at, px.
const ART_W: float = 190.0
## Egg centre height in the painted nest, a fraction from its top: the
## egg_y navart/props_cut.py prints (just above the front rim's top edge).
const EGG_Y: float = 0.367

func _enter_tree() -> void:
	for k in ["back", "front"]:
		var f := "res://assets/art/props/nest_%s.webp" % k
		var tx := load(f) as Texture2D if ResourceLoader.exists(f) else null
		if k == "back":
			_back = tx
		else:
			_front = tx

func _behave(_dt: float) -> void:
	pass

func _physics_process(dt: float) -> void:
	flash -= dt
	anim += dt
	queue_redraw()

## Counts a hit; the hits_max-th breaks the nest. No numbers, no embers.
func hurt(_hit: Hit) -> float:
	if dead:
		return 0.0
	hits += 1
	flash = Tune.f("enemy_flash_time")
	if world:
		world.add_shake(Tune.f("shake_hit"))
	if hits >= hits_max:
		dead = true
		remove_from_group("enemies")
		if world:
			world.add_ring(center(), 120.0)
		visible = false
	return 0.0

## A pale speckled egg at `c`, `s` px tall.
func _egg(c: Vector2, s: float) -> void:
	var ink := Color("#0e0a08")
	draw_set_transform(c, 0.0, Vector2(0.78, 1.0))
	draw_circle(Vector2.ZERO, s * 0.5 + 2.5, ink)
	draw_circle(Vector2.ZERO, s * 0.5, Color("#e8dfc8"))
	draw_circle(Vector2(s * 0.08, s * 0.1), s * 0.38, Color("#d2c6a8"))
	draw_circle(Vector2(-s * 0.15, -s * 0.18), s * 0.14, Color(1, 1, 0.95, 0.85))
	for i in 4:
		draw_circle(Vector2(sin(i * 2.4) * s * 0.28, cos(i * 1.7) * s * 0.25), 1.6, Color("#8a6a4a", 0.8))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw() -> void:
	var left := hits_max - hits
	var eggs := mini(3, maxi(1, ceili(3.0 * left / maxf(1.0, hits_max))))
	if _back and _front:
		var sz := _back.get_size() * (ART_W / _back.get_width())
		var r := Rect2(Vector2(-sz.x * 0.5, -sz.y + 4.0), sz)
		var mod := Color(1.6, 1.6, 1.6) if flash > 0.0 else Color.WHITE
		draw_texture_rect(_back, r, false, mod)
		for i in eggs:
			_egg(Vector2(-26 + i * 26, -sz.y * (1.0 - EGG_Y) + 4.0 + sin(anim * 3.0 + i) * 1.5), 26.0)
		draw_texture_rect(_front, r, false, mod)
		return
	var ink := Color("#0e0a08")
	var twig := Color.WHITE if flash > 0.0 else Color(String(stats.color))
	var mound := PackedVector2Array([Vector2(-w / 2, 0), Vector2(-w * 0.38, -h * 0.6), Vector2(-w * 0.1, -h), Vector2(w * 0.2, -h * 0.9), Vector2(w * 0.45, -h * 0.5), Vector2(w / 2, 0)])
	draw_colored_polygon(mound, twig)
	draw_polyline(mound + PackedVector2Array([mound[0]]), ink, 5.0)
	for i in 7:
		var a := Vector2(-w * 0.45 + i * w * 0.14, -h * (0.15 + 0.1 * (i % 3)))
		draw_line(a, a + Vector2(26, -14 + (i % 2) * 20), ink, 4.0)
		draw_line(a, a + Vector2(26, -14 + (i % 2) * 20), twig.lightened(0.25), 2.0)
	for i in eggs:
		var e := Vector2(-18 + i * 18, -h * 0.72 + sin(anim * 3.0 + i) * 2.0)
		draw_circle(e, 11, ink)
		draw_circle(e, 8, Color("#c9c2e8"))
		draw_circle(e + Vector2(-2, -3), 2.5, Color("#ffffff", 0.8))
