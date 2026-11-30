## Костяной полонянин, Кощей's captive skeleton (bestiary §3.5 Кощей 1,
## unstoppable_swing): no shield, a two-handed sword. Its blow winds up long
## (`bash_wind`, magenta on the blade) and hits hard, and neither the wind-up
## nor the blow can be broken by blows: hits still hurt it, but give no stun, no
## knockback and no cancel. Only a parry stops it. Stats: enemies.json "bone_warrior".
class_name BoneWarrior
extends Sentry

func _load_stats() -> void:
	kind_id = "bone_warrior"
	_apply_row()

## True while the swing cannot be broken (the wind-up and its blow).
func unstoppable() -> bool:
	return st == "bash" and not dead

func hurt(hit: Hit) -> float:
	if not unstoppable():
		return super(hit)
	var keep_st := st
	var keep_t := t
	var keep_stun := stun
	var dmg := super(hit)
	if not dead:
		# Blows land, the swing goes on (a parry goes through parried(), not here).
		st = keep_st
		t = keep_t
		stun = keep_stun
		kb = 0.0
	return dmg

func _draw() -> void:
	if st == "bash" and not dead:
		var k := 1.0 - clampf(t / maxf(stat("bash_wind"), 0.01), 0.0, 1.0)
		var c := Color(String(stats.get("blade_colour", "#d23a9a")))
		var root := Vector2(face * w * 0.2, -h * 0.85)
		var tip := root + Vector2(-face * 20.0, -h * 0.55)
		draw_line(root, tip, Color(0.05, 0.03, 0.02, 0.8), 8.0)
		draw_line(root, tip, Color(c, 0.4 + 0.6 * k), 4.0)
		_draw_glow(tip, 14.0 + 16.0 * k, c, 0.6 + 0.4 * k)
	super()
