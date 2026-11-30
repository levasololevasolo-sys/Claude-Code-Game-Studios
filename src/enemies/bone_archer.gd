## Костяной стрелец (bestiary §3.5 Кощей 2, ricochet_shot): keeps its distance
## like the thrower, draws for `aim` s showing a thin magenta aim line with its
## first bounce, then looses a straight arrow (RicochetShot) that bounces off
## walls `bounces` times. Stats: enemies.json "bone_archer".
class_name BoneArcher
extends Thrower

## Aim point locked at the start of the draw (the line shows it).
var aim_at: Vector2 = Vector2.ZERO

func _load_stats() -> void:
	kind_id = "bone_archer"
	_apply_row()

func think(dt: float, hp_pos: Vector2) -> void:
	var was := st
	super(dt, hp_pos)
	if st == "aim" and was != "aim":
		aim_at = Vector2(hp_pos.x, hp_pos.y - Tune.f("hero_aim_dy"))
	elif st == "aim":
		# The line follows the hero until the last third of the draw, then holds.
		if t > stat("aim") / 3.0:
			aim_at = Vector2(hp_pos.x, hp_pos.y - Tune.f("hero_aim_dy"))

## Arrow start: the bow at chest height.
func bow() -> Vector2:
	return position + Vector2(face * w * 0.5, -h * 0.62)

func _throw_shot(_from: Vector2, _to: Vector2) -> EnemyShot:
	var s := RicochetShot.new()
	s.bounces = int(stat("arrow_bounces"))
	var from := bow()
	var dir := (aim_at - from).normalized() if aim_at != from else Vector2(face, 0)
	fire_shot(s, from, dir * stat("arrow_speed"), stat("shot_r"), stat("shot_dmg"), stat("shot_life"))
	s.color = Color(String(stats.get("aim_colour", "#d23a9a")))
	Audio.play_at(&"bow_draw", from, -1, 1.4)
	return s

## Points of the aim line (up to the first bounce and a bit after it).
func aim_path() -> PackedVector2Array:
	var from := bow()
	var probe := RicochetShot.new()
	probe.world = world
	var path := BridgeKoscheiRules.ricochet_path(from, aim_at - from, 1, stat("sight_len"), 12.0, probe.blocked)
	probe.free()
	return path

func _draw() -> void:
	if st == "aim" and not dead:
		var pts := aim_path()
		var c := Color(String(stats.get("aim_colour", "#d23a9a")))
		var k := 1.0 - clampf(t / maxf(stat("aim"), 0.01), 0.0, 1.0)
		for i in pts.size() - 1:
			draw_line(pts[i] - position, pts[i + 1] - position, Color(0.05, 0.03, 0.02, 0.5), 4.0)
			draw_line(pts[i] - position, pts[i + 1] - position, Color(c, 0.35 + 0.55 * k), 1.6)
	super()
