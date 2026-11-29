## Гнездо of the nest encounter (redesign plan У-2, EncounterSite): a mound of
## twigs and pale eggs that broods while it stands. Any hits_max hits (strike,
## shot, Flare) break it. An Enemy so every hit source finds it, but a `prop`
## like BreakableWall: it never wakes, acts, gives embers or counts for a clear.
## Drawn procedurally (ink outline #0e0a08).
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

func _behave(_dt: float) -> void:
	pass

func _physics_process(dt: float) -> void:
	flash -= dt
	anim += dt
	queue_redraw()

func light_spots() -> Array[Vector4]:
	return []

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

func _draw() -> void:
	var ink := Color("#0e0a08")
	var twig := Color.WHITE if flash > 0.0 else Color(String(stats.color))
	var mound := PackedVector2Array([Vector2(-w / 2, 0), Vector2(-w * 0.38, -h * 0.6), Vector2(-w * 0.1, -h), Vector2(w * 0.2, -h * 0.9), Vector2(w * 0.45, -h * 0.5), Vector2(w / 2, 0)])
	draw_colored_polygon(mound, twig)
	draw_polyline(mound + PackedVector2Array([mound[0]]), ink, 5.0)
	for i in 7:
		var a := Vector2(-w * 0.45 + i * w * 0.14, -h * (0.15 + 0.1 * (i % 3)))
		draw_line(a, a + Vector2(26, -14 + (i % 2) * 20), ink, 4.0)
		draw_line(a, a + Vector2(26, -14 + (i % 2) * 20), twig.lightened(0.25), 2.0)
	var left := hits_max - hits
	for i in mini(3, maxi(1, ceili(3.0 * left / maxf(1.0, hits_max)))):
		var e := Vector2(-18 + i * 18, -h * 0.72 + sin(anim * 3.0 + i) * 2.0)
		draw_circle(e, 11, ink)
		draw_circle(e, 8, Color("#c9c2e8"))
		draw_circle(e + Vector2(-2, -3), 2.5, Color("#ffffff", 0.8))
