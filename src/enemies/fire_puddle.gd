## Змеёныш's fire puddle (bestiary §3.5 Мост 1, fire_puddle): a patch of fire
## on the floor `half` px either side, burning `life` s and hurting the hero
## standing in it `dmg` every `tick` s. A FireTrail, so the room clear removes it.
class_name FirePuddle
extends FireTrail

## Half width, px; seconds it burns in all; damage per tick (tier applied by the spitter); tick, s.
var half: float = 60.0
var total: float = 3.0
var dmg: float = 5.0
var tick: float = 0.5
## The spitter (Hit.source), may be freed.
var source: Node = null

func _ready() -> void:
	life = total

## Sets the numbers from a row (puddle_w, puddle_time, puddle_dmg, puddle_tick)
## and `mult` (the spitter's dmg_mult()).
func setup_from(row: Dictionary, mult: float) -> void:
	half = float(row.get("puddle_w", 120.0)) / 2.0
	total = float(row.get("puddle_time", 3.0))
	life = total
	dmg = float(row.get("puddle_dmg", 5.0)) * mult
	tick = float(row.get("puddle_tick", 0.5))

## True when a hero with feet at `p` stands in the puddle at `at`. Pure.
static func covers(at: Vector2, half_w: float, p: Vector2) -> bool:
	return absf(p.x - at.x) < half_w + Player.W / 2.0 and p.y > at.y - 30.0 and p.y < at.y + 10.0

func _physics_process(dt: float) -> void:
	if world and world.hitstop > 0.0:
		return
	life -= dt
	_tick -= dt
	if life <= 0.0:
		queue_free()
		return
	var p := world.player if world else null
	if _tick <= 0.0 and p and is_instance_valid(p) and not p.dead and covers(position, half, p.position):
		var hit := Hit.make(Hit.Kind.CONTACT, dmg, position.x, 0.0)
		hit.source = source if is_instance_valid(source) else null
		p.hurt(hit)
		_tick = tick
	queue_redraw()

## Floor height under `p` in `w` (the level cell top, else ground_y). Pure on w.
static func floor_at(w: World, p: Vector2) -> float:
	if w and w.level_room:
		var lr := w.level_room
		var c := lr.cell_of(p)
		while c.y > 0 and lr.solid(Vector2i(c.x, c.y - 1)):
			c.y -= 1
		return float(c.y) * lr.cell
	return Tune.f("ground_y")

func light_spots() -> Array[Vector4]:
	return [Vector4(position.x, position.y - 10.0, half * 1.4, 0.5)]

func _draw() -> void:
	var k := clampf(life / maxf(total, 0.01), 0.0, 1.0)
	PaintFx.rect(self, Rect2(-half, -7, half * 2.0, 7), Color(0.05, 0.03, 0.02, 0.9))
	PaintFx.rect(self, Rect2(-half + 3, -6, half * 2.0 - 6, 5), Color(1.0, 0.42, 0.1, 0.55 * k + 0.25))
	var n := maxi(3, int(half / 18.0))
	for i in n:
		var fx := -half + 10 + i * (half * 2.0 - 20) / float(n - 1)
		var top := -26 * k - 6 - sin(life * 9.0 + i * 1.7) * 5
		PaintFx.colored_polygon(self, PackedVector2Array([Vector2(fx - 8, -4), Vector2(fx, top - 2), Vector2(fx + 8, -4)]), Color(0.05, 0.03, 0.02, 0.8 * k))
		PaintFx.colored_polygon(self, PackedVector2Array([Vector2(fx - 6, -4), Vector2(fx, top), Vector2(fx + 6, -4)]), Color(1.0, 0.62, 0.16, 0.85 * k))
