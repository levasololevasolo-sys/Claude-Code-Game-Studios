## Навий витязь (GDD enemies-and-elites §3.7): one per location. Walks at the
## hero, stops at `stop`; in range and level winds up (eyes flash white), lunges,
## holds his shield (front ×sentry_block damage), rests. Rage below rage_at hp:
## shorter wind-up, faster lunge, shorter guard and rest, ×rage_walk walking.
## Wakes on his own (own pack id), red "!". Stats: enemies.json "knight".
## Never an elite. His reward (three stones) is laid by RunDirector.
class_name Knight
extends Enemy

var _hit_done: bool = false
## Painted figure (tools/asset-pipeline/navart/knight.py), null = shapes.
var _tex: Texture2D

func _load_stats() -> void:
	kind_id = "knight"
	_apply_row()
	alert_colour = Color("#ff3b3b")
	mark = ""
	var path := String(Tune.data.get("knight_art", ""))
	if _tex == null and path != "" and ResourceLoader.exists(path):
		_tex = load(path) as Texture2D

## Wakes on his own with the bell line «Навий витязь!» (§3.7).
func wake() -> void:
	var was := asleep
	super.wake()
	if was and world and world.director:
		world.director._say("Навий витязь!")

## True below rage_at of max hp (§3.7 «Ярость»).
func raging() -> bool:
	return hp < max_hp * stat("rage_at")

func _p(key: String) -> float:
	return stat("rage_" + key) if raging() else stat(key)

func is_winding() -> bool:
	return st == "wind"

func hit_view() -> Dictionary:
	var v := super.hit_view()
	v.shield = st == "guard"
	return v

func _behave(dt: float) -> void:
	think(dt, hero_pos())

## One tick: walk -> wind -> lunge -> guard -> rest -> walk.
func think(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	cd -= dt
	var dx := hp_pos.x - position.x
	match st:
		"idle", "walk":
			st = "walk"
			face = 1 if dx > 0.0 else -1
			var sp := stat("speed") * (stat("rage_walk") if raging() else 1.0)
			vel.x = 0.0 if absf(dx) <= stat("stop") else signf(dx) * sp
			if cd <= 0.0 and absf(dx) < stat("range_x") and absf(hp_pos.y - position.y) < stat("range_y"):
				st = "wind"
				t = _p("wind")
				vel.x = 0.0
		"wind":
			vel.x = 0.0
			if t <= 0.0:
				st = "lunge"
				t = stat("lunge_time")
				_hit_done = false
				vel.x = face * _p("lunge")
		"lunge":
			vel.x = face * _p("lunge")
			var p := hero()
			if p and not _hit_done and absf(p.position.x - (position.x + face * w / 2.0)) < stat("lunge_hit_x") and absf(p.position.y - position.y) < h:
				_hit_done = true
				hurt_hero(stat("dmg"), Hit.Kind.CONTACT)
			if t <= 0.0:
				st = "guard"
				t = _p("guard")
				vel.x = 0.0
		"guard":
			vel.x = 0.0
			if t <= 0.0:
				st = "walk"
				cd = _p("cd")

## The painted Nav warrior: leans into the lunge, rears back in the wind-up,
## the top cut away once the head is off; flashes white on a hit.
func _draw_art() -> void:
	var dh := h * Tune.f("knight_art_scale")
	var dw := dh * _tex.get_width() / float(_tex.get_height())
	var lean := 0.0
	match st:
		"wind":
			lean = -0.08
		"lunge":
			lean = 0.16
		"guard":
			lean = 0.04
	draw_set_transform(Vector2.ZERO, lean * face, Vector2(face, 1))
	var mod := Color(3, 3, 3) if flash > 0.0 else (Color(1.15, 0.85, 0.85) if raging() else Color.WHITE)
	var cut := 0.2 if head_off else 0.0
	var src := Rect2(0, _tex.get_height() * cut, _tex.get_width(), _tex.get_height() * (1.0 - cut))
	draw_texture_rect_region(_tex, Rect2(-dw * 0.5, -dh * (1.0 - cut), dw, dh * (1.0 - cut)), src, mod)
	if st == "guard":  # the raised guard: a pale rim on the front
		draw_line(Vector2(w * 0.55, -h * 0.8), Vector2(w * 0.55, -h * 0.2), Color(0.8, 0.85, 1.0, 0.7), 4.0)
	var eye := 4.0 if st == "wind" else 2.5
	_draw_eyes(Vector2(dw * 0.2, -dh * 0.885), Vector2(dw * 0.3, -dh * 0.885), eye, face)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_windup_outline(PackedVector2Array([Vector2(-w / 2, 0), Vector2(-w / 2, -h), Vector2(w / 2, -h), Vector2(w / 2, 0)]))
	_draw_overlay()
	draw_string(ThemeDB.fallback_font, Vector2(-80, -h - 34), "Навий витязь", HORIZONTAL_ALIGNMENT_CENTER, 160, 18, Color("#ff8a8a"))

func _draw() -> void:
	_draw_windup_glow()
	if _tex:
		_draw_art()
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(face, 1))
	var c := Color.WHITE if flash > 0.0 else Color(String(stats.color))
	draw_rect(Rect2(-w / 2, -h * 0.78, w, h * 0.78), c)
	if not head_off:
		draw_rect(Rect2(-w / 2 + 4, -h, w - 8, h * 0.26), c.darkened(0.2))
		draw_rect(Rect2(-w / 2 - 2, -h * 1.02, w + 4, 6), Color("#7a1f24"))
		draw_line(Vector2(-4, -h), Vector2(-4, -h - 22), Color("#b0202a"), 6.0)
	var shield_x := w / 2 + (2.0 if st == "guard" else -6.0)
	draw_rect(Rect2(shield_x, -h * 0.75, 10, h * 0.5), Color("#8c8f9e") if st == "guard" else Color("#4a4d5a"))
	if not arm_off:
		var spear := 40.0 + (40.0 if st == "lunge" else 0.0)
		draw_line(Vector2(w / 2 - 4, -h * 0.55), Vector2(w / 2 + spear, -h * 0.55), Color("#c9c3b0"), 4.0)
	elif st == "lunge":
		# One-armed: a shoulder ram with the shield forward (limb-zones §3.2).
		draw_rect(Rect2(w / 2 + 2, -h * 0.75, 12, h * 0.5), Color("#8c8f9e"))
	_draw_windup_outline(PackedVector2Array([Vector2(-w / 2, 0), Vector2(-w / 2, -h), Vector2(w / 2, -h), Vector2(w / 2, 0)]))
	var eye := 4.0 if st == "wind" else 2.5
	_draw_eyes(Vector2(4, -h * 0.88), Vector2(14, -h * 0.88), eye, face)
	_draw_overlay()
	draw_string(ThemeDB.fallback_font, Vector2(-80, -h - 34), "Навий витязь", HORIZONTAL_ALIGNMENT_CENTER, 160, 18, Color("#ff8a8a"))
