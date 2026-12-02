## Костяной стрелец's arrow (bestiary §3.5 Кощей 2, ricochet_shot): flies
## straight and bounces off walls, floor and ceiling `bounces` times before it
## breaks. A parried arrow keeps bouncing and hurts enemies.
class_name RicochetShot
extends EnemyShot

## Bounces left.
var bounces: int = 2
## Bounces made (the checks read it).
var bounced: int = 0

## True when point `p` is inside a wall for this shot (level cells, room sides,
## the floor / ceiling lines of a plain room).
func blocked(p: Vector2) -> bool:
	if world and world.room and (p.x < 0.0 or p.x > world.room.layout.w):
		return true
	return World.shot_blocked(world, p, Tune.f("shot_floor")) or p.y < Tune.f("shot_top")

func step(dt: float) -> void:
	var q := position + vel * dt
	if bounces > 0 and blocked(q):
		bounces -= 1
		bounced += 1
		vel = BridgeKoscheiRules.ricochet(vel, blocked(Vector2(q.x, position.y)))
		Audio.play_at(&"shield_bash", position, -1, 1.6)
	super(dt)

func _draw() -> void:
	var d := vel.normalized() if vel.length_squared() > 1.0 else Vector2.RIGHT
	PaintFx.line(self, -d * 26.0, d * 6.0, Color(0.05, 0.03, 0.02), 6.0)
	PaintFx.line(self, -d * 24.0, d * 4.0, Color(color, 0.95), 3.0)
	PaintFx.circle(self, d * 6.0, 4.0, Color(1, 1, 1))
	PaintFx.circle(self, Vector2.ZERO, Tune.f("shot_glow_r") * 0.6, Color(color, 0.15))
