## Змеёныш's spit (bestiary §3.5 Мост 1): a lobbed glob that, where it meets the
## floor, leaves a FirePuddle. Reflected by a parry it flies back and the puddle
## is laid under the spitter instead.
class_name PuddleShot
extends EnemyShot

## The spitter's row (puddle_* numbers) and damage multiplier.
var row: Dictionary = {}
var mult: float = 1.0
## True once its puddle was laid.
var laid: bool = false
## Puddles laid with no world (tests).
var orphan_puddles: Array[FirePuddle] = []

func step(dt: float) -> void:
	var was := life
	super(dt)
	if laid or was <= 0.0 or life > 0.0 or reflected:
		return
	# It ended this tick: on the floor (not on the hero, not timed out in the air).
	if World.shot_blocked(world, position, Tune.f("shot_floor")) or (world == null and position.y >= Tune.f("ground_y")):
		lay(Vector2(position.x, FirePuddle.floor_at(world, position - vel.normalized() * 4.0)))

## Lays the puddle at `at` (once).
func lay(at: Vector2) -> FirePuddle:
	if laid:
		return null
	laid = true
	var f := FirePuddle.new()
	f.world = world
	f.source = source if is_instance_valid(source) else null
	f.setup_from(row, mult)
	f.position = at
	if world:
		world.add_child.call_deferred(f)
	else:
		orphan_puddles.append(f)
	Audio.play_at(&"fire_whoosh", at)
	return f

func reflect(v: Vector2, dmg_now: float, by: Node) -> void:
	# Before the reflection the source is still the spitter: the puddle goes under it.
	var sp := source as Enemy
	super(v, dmg_now, by)
	if sp and is_instance_valid(sp):
		lay(Vector2(sp.position.x, sp.ground()))

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for f in orphan_puddles:
			if is_instance_valid(f) and not f.is_inside_tree():
				f.free()
