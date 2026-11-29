## Bog puddle of the death echo (Витки Нави law 8, design/gdd/navi-turns.md
## §3.3 death_echo): a swamp kind dying not by a finisher leaves a patch of
## bog `half`×2 px wide for `life` s at its feet; the hero walking in it moves
## ×`slow` of his own speed (the frost-zone way, ColdSpirit._zone_on_hero).
## Looks like the Водяница song ring laid flat on dark mud (ink outline).
## Never hurts; it only slows. Numbers: navi.json behaviours.death_echo.
class_name NaviBog
extends Node2D

## Half width, px; seconds left; hero speed multiplier inside.
var half: float = 60.0
var life: float = 3.0
var slow: float = 0.6
## Ring colour (vodyanitsa "ring") and mud colour (death_echo "bog").
var ring: Color = Color("#6fe0b0")
var mud: Color = Color("#3d5a2a")
var world: World
## Hero injected in tests (else world.player).
var target: Player
var _age: float = 0.0

## The hero it slows, or null.
func hero() -> Player:
	if target:
		return target
	return world.player if world else null

## True when feet at `p` stand in the puddle (within half px, at its floor).
func covers(p: Vector2) -> bool:
	return life > 0.0 and absf(p.x - position.x) <= half and absf(p.y - position.y) <= Player.H * 0.5

## The speed the hero keeps of `vx` in the puddle at `p` (vx outside). Pure.
func slowed(vx: float, p: Vector2) -> float:
	return vx * slow if covers(p) else vx

func _physics_process(dt: float) -> void:
	if world and world.hitstop > 0.0:
		return
	if world:
		dt *= world.time_mult()
	step(dt)

## One tick: slows the hero inside, ages, frees itself when spent.
func step(dt: float) -> void:
	_age += dt
	life -= dt
	var p := hero()
	if p and not p.dead and covers(p.position):
		p.position.x -= p.velocity.x * dt * (1.0 - slow)
	if life <= 0.0:
		queue_free()
	queue_redraw()

func _draw() -> void:
	var fade := clampf(life, 0.0, 1.0)
	var ink := Color(0.05, 0.03, 0.02, 0.9 * fade)
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(Vector2(cos(a) * half, sin(a) * 10.0 - 2.0))
	draw_colored_polygon(pts, ink)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(p * Vector2(0.94, 0.7))
	draw_colored_polygon(inner, Color(mud, 0.95 * fade))
	# Rings of the bog breathing outward (the Водяница song look, flat).
	for i in 2:
		var k := fmod(_age * 0.8 + i * 0.5, 1.0)
		draw_arc(Vector2(0, -2), half * (0.2 + 0.75 * k), PI, TAU, 24, Color(ring, 0.8 * (1.0 - k) * fade), 2.5)
	for i in 3:
		var bx := (i - 1) * half * 0.5 + sin(_age * 3.0 + i) * 4.0
		draw_circle(Vector2(bx, -4.0 - fmod(_age * 10.0 + i * 3.0, 6.0)), 3.0, Color(ring, 0.6 * fade))
