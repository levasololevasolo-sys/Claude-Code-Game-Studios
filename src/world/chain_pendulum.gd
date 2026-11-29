## Цепной маятник (LD-2, legend `M`): a weight on a chain hung from the
## ceiling cell, swinging with period pendulum_period s over ±pendulum_arc rad;
## the weight hurts the hero for trap_dmg × pendulum_dmg_mult (once per pass).
## Numbers in tuning.json "level". bob_at() is pure (tests).
class_name ChainPendulum
extends Node2D

var world: World
var cell: float = 40.0
var offset: float = 0.0
var t: float = 0.0
var _cd: float = 0.0

## Weight offset from the hang point at time `time`. Pure.
static func bob_at(time: float, period: float, arc: float, length: float) -> Vector2:
	var a := arc * sin(TAU * time / maxf(period, 0.01))
	return Vector2(sin(a), cos(a)) * length

func _lv() -> Dictionary:
	return Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}

func _bob() -> Vector2:
	var lv := _lv()
	return bob_at(t + offset, float(lv.get("pendulum_period", 2.4)), float(lv.get("pendulum_arc", 0.9)), float(lv.get("pendulum_len_cells", 4)) * cell)

## Player-facing name (the run summary's «killed by»).
func title() -> String:
	return "Цепной маятник"

func _physics_process(dt: float) -> void:
	t += dt
	_cd = maxf(0.0, _cd - dt)
	var p := world.player if world else null
	if _cd <= 0.0 and p and is_instance_valid(p) and not p.dead:
		var b := position + _bob()
		if (p.position + Vector2(0, -Player.H * 0.5)).distance_to(b) < 34.0:
			_cd = float(_lv().get("pendulum_period", 2.4)) * 0.5
			var h := Hit.make(Hit.Kind.CONTACT, Tune.f("trap_dmg") * float(_lv().get("pendulum_dmg_mult", 1.2)), b.x, 0.0)
			h.source = self
			p.hurt(h)
	queue_redraw()

func _draw() -> void:
	var b := _bob()
	var n := 10
	for i in n:
		var a := b * float(i) / n
		draw_circle(a, 3.0, Color("#3a4440"))
	draw_line(Vector2.ZERO, b, Color("#1a2220"), 2.0)
	draw_circle(b, 18.0, Color("#0f1414"))
	draw_circle(b, 15.0, Color("#3a4440"))
	draw_arc(b, 15.0, 0.0, TAU, 20, Color("#9fe0c8", 0.5), 2.0)
