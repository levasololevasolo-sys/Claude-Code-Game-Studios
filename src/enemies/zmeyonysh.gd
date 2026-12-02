## Змеёныш, the drakeling of Калинов мост (bestiary §3.5 Мост 1, fire_puddle):
## the thrower's distance keeping, but the throat glows and it lobs a glob of
## fire (PuddleShot) that leaves a burning puddle where it lands. A parried glob
## lays the puddle under the drakeling. Stats: enemies.json "zmeyonysh".
class_name Zmeyonysh
extends Thrower

func _load_stats() -> void:
	kind_id = "zmeyonysh"
	_apply_row()

func _throw_shot(from: Vector2, to: Vector2) -> EnemyShot:
	var g := stat("lob_grav")
	var s := PuddleShot.new()
	s.row = stats
	s.mult = dmg_mult()
	fire_shot(s, from, lob_velocity(from, to, stat("lob_speed"), stat("lob_t_min"), stat("lob_t_max"), g), stat("shot_r"), stat("shot_dmg"), stat("shot_life"))
	s.grav = g
	Audio.play_at(&"fire_whoosh", from)
	return s

func _draw() -> void:
	if st == "aim":
		# The throat glows through the wind-up (the tell of the spit).
		var k := 1.0 - clampf(t / maxf(stat("aim"), 0.01), 0.0, 1.0)
		_draw_glow(Vector2(face * w * 0.35, -h * 0.75), 14.0 + 16.0 * k, Color("#ff8a3c"), 0.6 + 0.4 * k)
	super()
