## Огневица's ember (bestiary §3.5 Мост 4, homing_ember): a slow spark that turns
## toward the hero up to `turn` rad/s and lives `life` s. A hero strike breaks
## it (EnemyShot swat); a parried one seeks the nearest enemy instead.
class_name HomingEmber
extends EnemyShot

## Turn rate, rad/s.
var turn: float = PI / 2.0

func step(dt: float) -> void:
	var to := _target()
	if to != Vector2.INF:
		vel = BridgeKoscheiRules.home(vel, position, to, turn, dt)
	super(dt)

## Point it steers to: the hero's middle, or (reflected) the nearest live enemy; INF = none.
func _target() -> Vector2:
	if reflected:
		var best := Vector2.INF
		var bd := INF
		var list: Array = targets
		if list.is_empty() and is_inside_tree():
			list = get_tree().get_nodes_in_group("enemies")
		for n in list:
			var e := n as Enemy
			if e == null or e.dead or not is_instance_valid(e):
				continue
			var d := e.center().distance_to(position)
			if d < bd:
				bd = d
				best = e.center()
		return best
	var p: Player = world.player if world else null
	if p == null or p.dead:
		return Vector2.INF
	return p.position - Vector2(0, Player.H / 2.0)

func reflect(v: Vector2, dmg_now: float, by: Node) -> void:
	var src := source as Enemy
	super(v.normalized() * maxf(vel.length(), 1.0) if v.length_squared() > 0.0 else v, dmg_now, by)
	if src and is_instance_valid(src) and src.stats.has("ember_reflect_dmg"):
		dmg = float(src.stats.ember_reflect_dmg)

func _draw() -> void:
	var f := 0.75 + 0.25 * sin(life * 22.0)
	PaintFx.circle(self, Vector2.ZERO, r * 2.6, Color(color, 0.18 * f))
	PaintFx.circle(self, Vector2.ZERO, r * 1.35, Color(0.05, 0.03, 0.02, 0.9))
	PaintFx.circle(self, Vector2.ZERO, r * f, color)
	PaintFx.circle(self, Vector2.ZERO, r * 0.45, Color(1.0, 0.95, 0.8))
	var tail := -vel.normalized() * r * 2.2 if vel.length_squared() > 1.0 else Vector2.ZERO
	PaintFx.line(self, Vector2.ZERO, tail, Color(color, 0.6), r * 0.8)
