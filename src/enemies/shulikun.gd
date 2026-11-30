## Шуликун, the cone-headed imp of Калинов мост (bestiary §3.5 Мост 6,
## hook_pull): comes in a crowd with a poker and a pot of coals. Farther than its
## swing it twirls the poker for `hook_w` s and throws the hook straight ahead up
## to `hook_reach` px; caught, the hero takes `hook_dmg` and is dragged `pull`
## px toward it, and the poker comes down at once after a short `hook_follow`
## wind-up. Close up it swings like the болванчик. Stats: enemies.json "shulikun".
class_name Shulikun
extends Balvan

## Seconds the hook has flown; whether it caught; px the pull still drags.
var hook_t: float = 0.0
var caught: bool = false
var pull_left: float = 0.0
var hook_cd: float = 0.0

func _load_stats() -> void:
	kind_id = "shulikun"
	_apply_row()

func is_winding() -> bool:
	return st == "hook_w" or super()

## World x of the hook tip now (its own x while not thrown).
func tip_x() -> float:
	if st != "hook" and st != "pull":
		return position.x
	if st == "pull" and hero():
		return hero().position.x - face * Player.W * 0.5
	return BridgeKoscheiRules.hook_tip(position.x + face * w * 0.4, face, hook_t, stat("hook_speed"), stat("hook_reach"))

func think(dt: float, hp_pos: Vector2) -> void:
	hook_cd -= dt
	var dx := hp_pos.x - position.x
	match st:
		"hook_w":
			t -= dt
			vel.x = 0.0
			if t <= 0.0:
				st = "hook"
				TetherLine.cast(world, self, _chain_ends, Color("#8a7a6a"), 0.0, 10.0)
				hook_t = 0.0
				caught = false
				Audio.play_at(&"lunge_whoosh", position, -1, 1.5)
			return
		"hook":
			hook_t += dt
			vel.x = 0.0
			var hr := Rect2(hp_pos.x - Player.W / 2.0, hp_pos.y - Player.H, Player.W, Player.H)
			if hero() != null and BridgeKoscheiRules.hook_caught(tip_x(), position.y - h * 0.55, stat("hook_band"), hr):
				var dmg := hurt_hero(stat("hook_dmg"), Hit.Kind.CONTACT)
				if st != "hook":
					return  # parried: Enemy.parried reset it
				if dmg > 0.0:
					caught = true
					st = "pull"
					pull_left = stat("pull")
					Audio.play_at(&"cling_latch", hp_pos)
					return
			if hook_t * stat("hook_speed") >= stat("hook_reach") + stat("hook_speed") * 0.08:
				st = "recover"
				t = stat("recover")
				hook_cd = stat("hook_cd")
			return
		"pull":
			hook_t += dt
			vel.x = 0.0
			var p := hero()
			if p and not p.dead and pull_left > 0.0:
				var nx := BridgeKoscheiRules.pull_step(p.position.x, position.x, stat("pull_speed"), dt, stat("swing_range") * 0.6)
				var moved := absf(nx - p.position.x)
				p.position.x = nx
				pull_left = 0.0 if moved < 0.01 else pull_left - moved
			else:
				pull_left = 0.0
			if pull_left <= 0.0:
				# The poker follows at once (bestiary: «сразу удар кочергой»).
				st = "wind"
				t = stat("hook_follow")
				hook_cd = stat("hook_cd")
			return
	if st in ["idle", "walk"] and hook_cd <= 0.0 and cd <= 0.0 and absf(dx) > stat("swing_range") \
			and absf(dx) < stat("hook_reach") and absf(hp_pos.y - position.y) < stat("range_y") and in_view():
		face = int(signf(dx)) if dx != 0.0 else face
		st = "hook_w"
		t = navi_wind(stat("hook_w"))
		vel.x = 0.0
		return
	super(dt, hp_pos)

## End points of the drawn chain (TetherLine) while the hook flies or pulls.
func _chain_ends() -> PackedVector2Array:
	if dead or not st in ["hook", "pull"]:
		return PackedVector2Array()
	var y := position.y - h * 0.55
	return PackedVector2Array([Vector2(position.x + face * w * 0.4, y), Vector2(tip_x(), y)])

func _draw() -> void:
	if not dead and st in ["hook_w", "hook", "pull"]:
		var hand := Vector2(face * w * 0.4, -h * 0.55)
		var ink := Color(0.05, 0.03, 0.02)
		var c := Color(String(stats.get("eye", "#ff6a3a")))
		if st == "hook_w":
			var a := anim * 18.0
			var tip := hand + Vector2(cos(a), sin(a)) * 26.0
			draw_line(hand, tip, ink, 5.0)
			draw_line(hand, tip, Color("#6a5a4e"), 2.5)
			_draw_glow(tip, 12.0, c, 0.8)
		else:
			# The chain itself is a TetherLine (above the darkness); the hook head stays here.
			var tip2 := Vector2(tip_x() - position.x, hand.y)
			draw_arc(tip2 + Vector2(-face * 6.0, 6.0), 8.0, -PI / 2.0, PI / 2.0 if face > 0 else PI * 1.5, 8, c, 3.0)
	super()

## The hook and its chain read in the dark (amulet-and-flare §3.9) while it flies
## and pulls, so a hook from the shadows can still be dodged.
func light_spots() -> Array[Vector4]:
	var out := super()
	if not dead and st in ["hook", "pull"]:
		var y := position.y - h * 0.55
		var x0 := position.x + face * w * 0.4
		var x1 := tip_x()
		var n := maxi(1, int(absf(x1 - x0) / 80.0))
		for i in n + 1:
			out.append(Vector4(lerpf(x0, x1, float(i) / float(n)), y, 30.0, 0.5))
		out.append(Vector4(x1, y, 40.0, 0.9))
	return out
