## Полкан, the half-horse spearman of Калинов мост (bestiary §3.5 Мост 3,
## rear_kick): dangerous from both sides. In front it pokes with the spear
## (`poke_w` wind-up, reach `poke_reach`); a hero behind it within `kick_r` px
## gets a kick of both hind hooves without the horse turning (`kick_w`, the
## croup drops and the hooves glow), a heavy push. It turns toward the hero only
## after `turn` s, so getting behind it is a trap, not a safe spot. Far away it
## trots up or charges like the crawler. Stats: enemies.json "polkan".
class_name Polkan
extends Crawler

## Seconds the hero has been on the other side (turns after `turn`).
var turn_t: float = 0.0
## Blow of the current poke/kick already landed.
var struck: bool = false

func _load_stats() -> void:
	kind_id = "polkan"
	_apply_row()

func is_winding() -> bool:
	return st in ["poke_w", "kick_w"] or super()

func contact_damage() -> float:
	return 0.0 if st in ["poke_w", "kick_w", "poke", "kick"] else super()

func think(dt: float, hp_pos: Vector2) -> void:
	if st in ["poke_w", "poke", "kick_w", "kick"]:
		_own(dt, hp_pos)
		return
	var dx := hp_pos.x - position.x
	var near_y := absf(hp_pos.y - position.y) < stat("range_y")
	if st in ["idle", "walk"]:
		# Slow turn: the hero behind it stays behind for `turn` s.
		var want := int(signf(dx)) if dx != 0.0 else face
		turn_t = turn_t + dt if want != face else 0.0
		if near_y and cd <= 0.0 and BridgeKoscheiRules.behind(position.x, face, hp_pos.x, stat("kick_r")):
			_start("kick_w", stat("kick_w"))
			return
		if near_y and cd <= 0.0 and BridgeKoscheiRules.in_front(position.x, face, hp_pos.x, stat("poke_reach") + stat("poke_step")):
			_start("poke_w", stat("poke_w"))
			return
		if want != face and turn_t < stat("turn"):
			# Keeps its heading while turning: trots on, the hero stays at its back.
			t -= dt
			cd -= dt
			st = "walk"
			vel.x = face * stat("trot") * 0.4
			return
		turn_t = 0.0
		face = want
		if absf(dx) < stat("poke_reach") + stat("poke_step") * 2.0:
			t -= dt
			cd -= dt
			st = "walk"
			vel.x = face * stat("trot")
			return
	super(dt, hp_pos)

func _start(s: String, time: float) -> void:
	st = s
	t = navi_wind(time) if s == "poke_w" else time
	vel.x = 0.0
	struck = false

func _own(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	cd -= dt
	var hr := Rect2(hp_pos.x - Player.W / 2.0, hp_pos.y - Player.H, Player.W, Player.H)
	match st:
		"poke_w":
			vel.x = 0.0
			if t <= 0.0:
				st = "poke"
				t = stat("poke_time")
				vel.x = face * stat("poke_step") / maxf(stat("poke_time"), 0.01)
		"poke":
			var r := Rect2(position.x + (0.0 if face > 0 else -stat("poke_reach")), position.y - h * 0.9, stat("poke_reach"), h * 0.8)
			if not struck and r.intersects(hr):
				struck = true
				hurt_hero(stat("poke_dmg"), Hit.Kind.CONTACT)
			if st == "poke" and t <= 0.0:
				_end()
		"kick_w":
			vel.x = 0.0
			if t <= 0.0:
				st = "kick"
				t = stat("kick_time")
				Audio.play_at(&"heavy_thud", position, -1, 1.3)
		"kick":
			vel.x = 0.0
			var back := -face
			var r2 := Rect2(position.x + (0.0 if back > 0 else -stat("kick_r")), position.y - h * 0.8, stat("kick_r"), h * 0.8)
			if not struck and r2.intersects(hr):
				struck = true
				var dmg := hurt_hero(stat("kick_dmg"), Hit.Kind.CONTACT)
				var p := hero()
				if dmg > 0.0 and p:
					p.velocity.x = back * stat("kick_push")
					p.velocity.y = -stat("kick_push") * 0.35
			if st == "kick" and t <= 0.0:
				_end()

func _end() -> void:
	st = "recover"
	t = stat("recover")
	vel.x = 0.0

func _draw() -> void:
	if st == "kick_w" and not dead:
		var k := 1.0 - clampf(t / maxf(stat("kick_w"), 0.01), 0.0, 1.0)
		for s in [0.25, 0.42]:
			_draw_glow(Vector2(-face * w * s, -6.0), 12.0 + 10.0 * k, Color("#ffb03a"), 0.5 + 0.5 * k)
	elif st == "poke_w" and not dead:
		var k2 := 1.0 - clampf(t / maxf(stat("poke_w"), 0.01), 0.0, 1.0)
		_draw_glow(Vector2(face * (w * 0.5 + stat("poke_reach") * 0.6), -h * 0.55), 10.0 + 8.0 * k2, Color("#ffd36a"), 0.4 + 0.5 * k2)
	super()
