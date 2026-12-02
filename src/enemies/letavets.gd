## Летавец, the fire serpent of Калинов мост (bestiary §3.5 Мост 2,
## fire_bombard): flies straight back and forth `fly_h` px above its floor,
## turning `patrol` px past the hero, and over the hero (±`drop_dx`) drops an
## ember straight down after a `drop_w` wind-up (the tail flares, a dot marks the
## floor). An ember parried back into it knocks it down: it lies on the floor
## `downed` s, open to blows, then flies up again. Stats: enemies.json "letavets".
class_name Letavets
extends Bat

## Patrol direction (-1/1) and the drop cooldown, s.
var dir: int = 1
var drop_cd: float = 0.0
## Floor point the ember is aimed at (the dot of the wind-up).
var drop_at: Vector2 = Vector2.ZERO

func _load_stats() -> void:
	kind_id = "letavets"
	_apply_row()

func is_winding() -> bool:
	return st == "drop_w"

## Knocked down it burns nobody.
func contact_damage() -> float:
	return 0.0 if st == "downed" else super()

## Patrol turn: `dir` reversed when the body at `x` is past the hero at `hx` by
## more than `patrol` px in its flight direction. Pure.
static func patrol_dir(x: float, hx: float, dir_now: int, patrol: float) -> int:
	if dir_now > 0 and x > hx + patrol:
		return -1
	if dir_now < 0 and x < hx - patrol:
		return 1
	return dir_now

func think(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	drop_cd -= dt
	match st:
		"downed":
			flies = false
			vel.x = 0.0
			if t <= 0.0:
				flies = true
				st = "hover"
				vel.y = -stat("fly_speed")
				drop_cd = stat("drop_cd")
		"drop_w":
			vel = vel * pow(stat("wind_damp"), dt * 60.0)
			if t <= 0.0:
				var from := position + Vector2(0, -h * 0.3)
				fire(from, Vector2(0, stat("drop_speed")), stat("spit_r"), stat("drop_dmg"), stat("drop_life"))
				Audio.play_at(&"spit_wind", from, -1, 0.8)
				st = "hover"
				drop_cd = stat("drop_cd")
		_:
			st = "hover"
			flies = true
			dir = patrol_dir(position.x, hp_pos.x, dir, stat("patrol"))
			face = dir
			vel.x = dir * stat("fly_speed")
			var hy := ground() - stat("fly_h") + sin(anim * stat("hover_bob_freq")) * stat("hover_bob")
			vel.y = clampf((hy - position.y) * stat("hover_gain"), -stat("hover_max_y"), stat("hover_max_y"))
			if drop_cd <= 0.0 and absf(hp_pos.x - position.x) < stat("drop_dx") and in_view():
				st = "drop_w"
				t = stat("drop_w")
				drop_at = Vector2(position.x, hp_pos.y)

## A parried ember (the hero's projectile now) that hits it knocks it down.
func _after_hurt(hit: Hit) -> void:
	if hit and hit.kind == Hit.Kind.PROJECTILE and hit.source is Player and st != "downed" and not dead:
		st = "downed"
		t = stat("downed")
		flies = false
		vel = Vector2(0, 0)
		_mark().say("Сбит!", Tune.f("limb_word_time") * 0.6)

func _draw() -> void:
	if st == "drop_w" and not dead:
		var k := 1.0 - clampf(t / maxf(stat("drop_w"), 0.01), 0.0, 1.0)
		var c := Color(String(stats.get("ring", "#ff8a3c")))
		var at := Vector2(0.0, drop_at.y - position.y)
		draw_circle(at, 10.0 + 8.0 * k, Color(0.05, 0.03, 0.02, 0.5))
		draw_circle(at, 6.0 + 8.0 * k, Color(c, 0.4 + 0.5 * k))
		_draw_glow(Vector2(-face * w * 0.5, -h * 0.4), 16.0 + 14.0 * k, c, 0.9)
	super()
