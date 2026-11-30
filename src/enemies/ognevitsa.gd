## Огневица, the fever sister of Калинов мост (bestiary §3.5 Мост 4,
## homing_ember): keeps her distance like the water maiden and pushes a hero who
## comes close, but instead of the song she shivers for `ember_w` s (the air
## wavers) and lets go an ember (HomingEmber) that follows the hero, at most
## `ember_max` alive. A strike breaks an ember; a parried one seeks the nearest
## enemy. Stats: enemies.json "ognevitsa".
class_name Ognevitsa
extends Vodyanitsa

## Embers she let go (alive ones count toward ember_max).
var embers: Array[HomingEmber] = []
var ember_cd: float = 0.0

func _load_stats() -> void:
	kind_id = "ognevitsa"
	_apply_row()

func _behave(dt: float) -> void:
	think(dt, hero_pos())

func is_winding() -> bool:
	return st == "ember_w" or super()

## Embers of hers still flying.
func live_embers() -> int:
	var n := 0
	for e in embers:
		if is_instance_valid(e) and e.life > 0.0:
			n += 1
	return n

func think(dt: float, hp_pos: Vector2, _allies: Array = []) -> void:
	ember_cd -= dt
	if st == "ember_w":
		t -= dt
		cd -= dt
		push_cd -= dt
		vel.x = 0.0
		if t <= 0.0:
			_let_go(hp_pos)
			st = "walk"
			ember_cd = stat("ember_cd")
		return
	# Her base without the song (no allies passed): walk, keep distance, push.
	super(dt, hp_pos, [])
	if st == "walk" and ember_cd <= 0.0 and live_embers() < int(stat("ember_max")) \
			and absf(hp_pos.x - position.x) < stat("ember_range") and in_view():
		st = "ember_w"
		t = navi_wind(stat("ember_w"))
		vel.x = 0.0

func _let_go(hp_pos: Vector2) -> void:
	var s := HomingEmber.new()
	s.turn = deg_to_rad(stat("ember_turn"))
	var from := position + Vector2(face * w * 0.3, -h * 0.8)
	var to := Vector2(hp_pos.x, hp_pos.y - Player.H / 2.0)
	var dir := (to - from).normalized() if to != from else Vector2(face, 0)
	fire_shot(s, from, dir * stat("ember_speed"), stat("ember_r"), stat("ember_dmg"), stat("ember_life"))
	s.color = Color(String(stats.get("ring", "#ff8a3c")))
	embers.append(s)
	Audio.play_at(&"fire_whoosh", from, -1, 1.3)

func _draw() -> void:
	if st == "ember_w" and not dead:
		# Heat shimmer: wavering rings rising off her.
		var k := 1.0 - clampf(t / maxf(stat("ember_w"), 0.01), 0.0, 1.0)
		var c := Color(String(stats.get("ring", "#ff8a3c")))
		for i in 3:
			var y := -h * (0.3 + 0.3 * i) - fmod(anim * 60.0, 20.0)
			draw_arc(Vector2(sin(anim * 18.0 + i) * 4.0, y), w * (0.5 + 0.2 * i), PI * 1.1, PI * 1.9, 12, Color(c, 0.35 + 0.45 * k), 2.0)
		_draw_glow(Vector2(face * w * 0.3, -h * 0.8), 10.0 + 14.0 * k, c, 0.9)
	super()
