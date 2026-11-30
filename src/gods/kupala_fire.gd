## «Купальский костёр» of the Купальская ночь duo (Ярило + Купала, ТЗ SD-01):
## a steam while the hero is below half health leaves this circle of fire_r
## for fire_time s. Every `tick` s an enemy in it catches fire (fire_burn ×
## burn_time) and the hero in it heals heal_tick hp, at most heal_cap per room
## (GodPowers.heal_capped, key "kupala_night"). Numbers: the duo row in
## runes.json. Hits go through Enemy.hurt (ADR-0002).
class_name KupalaFire
extends Node2D

## The hero it heals and whose build the burn hits carry.
var hero: Player
## Radius px, seconds left, burn share of burn_time, heal per tick, room cap, tick s.
var r: float = 90.0
var life: float = 2.5
var burn: float = 0.6
var heal_tick: float = 1.0
var heal_cap: float = 10.0
var tick: float = 0.5
var _tick_t: float = 0.0
var _age: float = 0.0

## A bonfire at `at` (the floor under the steam) from the duo `row`.
static func make(p: Player, at: Vector2, row: Dictionary) -> KupalaFire:
	var f := KupalaFire.new()
	f.hero = p
	f.position = at
	f.r = float(row.get("fire_r", 90.0))
	f.life = float(row.get("fire_time", 2.5))
	f.burn = float(row.get("fire_burn", 0.6))
	f.heal_tick = float(row.get("heal_tick", 1.0))
	f.heal_cap = float(row.get("heal_cap", 10.0))
	f.tick = maxf(float(row.get("tick", 0.5)), 0.05)
	return f

func _ready() -> void:
	z_index = 2
	add_to_group(&"vfx_lights")

func _physics_process(dt: float) -> void:
	if hero and is_instance_valid(hero) and hero.world:
		if hero.world.hitstop > 0.0:
			return
		dt *= hero.world.time_mult()
	_age += dt
	life -= dt
	_tick_t -= dt
	if _tick_t <= 0.0 and life > 0.0:
		_tick_t = tick
		pulse()
	if life <= 0.0:
		queue_free()
	queue_redraw()

## True when the box `rect` touches the fire circle.
func touches(rect: Rect2) -> bool:
	var q := Vector2(clampf(position.x, rect.position.x, rect.end.x), clampf(position.y, rect.position.y, rect.end.y))
	return q.distance_to(position) <= r

## One tick: enemies in the circle catch fire, the hero in it heals.
func pulse() -> void:
	if not is_inside_tree():
		return
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.dead or not touches(e.hurt_rect()):
			continue
		var h := Hit.make(Hit.Kind.TICK, 0.0, position.x, 0.0)
		h.nested = true
		h.source = hero
		h.burn = Tune.f("burn_time") * burn
		e.hurt(h)
	if hero and is_instance_valid(hero) and not hero.dead and hero.powers \
			and touches(Rect2(hero.position.x - Player.W / 2.0, hero.position.y - Player.H, Player.W, Player.H)):
		hero.powers.heal_capped("kupala_night", heal_tick, heal_cap)

## Light of the fire for the darkness (vfx_lights).
func light_spots() -> Array[Vector4]:
	return [Vector4(position.x, position.y - 20.0, r + 30.0, 0.5)]

func _draw() -> void:
	var fc := Enemy.god_colour("kupala")
	var a := clampf(life / 0.4, 0.0, 1.0)
	# A dome of heat over the floor (the lower half sits in the ground).
	var dome := PackedVector2Array()
	for i in 21:
		dome.append(Vector2(cos(PI + PI * i / 20.0), sin(PI + PI * i / 20.0)) * r)
	draw_colored_polygon(dome, Color(fc, 0.12 * a))
	draw_arc(Vector2.ZERO, r, PI, TAU, 24, Color(fc, 0.6 * a), 3.0)
	for i in 5:
		var x := -r * 0.6 + r * 1.2 * float(i) / 4.0
		var fh := 22.0 + 8.0 * sin(_age * 12.0 + i * 1.9)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 8, 0), Vector2(x, -fh - 12), Vector2(x + 8, 0)]), Color(fc, 0.8 * a))
