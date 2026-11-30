## Кощеев истукан, a bronze statue of a captive (bestiary §3.5 Кощей 5,
## look_freeze): it moves only while the hero looks away. Watched, it stands
## still as stone (and takes full damage); unwatched, it slides toward the hero
## at `slide` px/s and swings its club after a short `poke_wind` (stone grinding).
## The hero turning to it during the wind-up cancels the blow: it freezes again.
## Stats: enemies.json "statue".
class_name Statue
extends Karachun

## True while the hero looks at it (set every tick; tests read it).
var seen: bool = false
## Facing of the hero to judge by (-1/1); 0 = read the hero node (tests set it).
var look_face: int = 0

func _load_stats() -> void:
	kind_id = "statue"
	_apply_row()

func is_winding() -> bool:
	return st == "poke_wind"

func think(dt: float, hp_pos: Vector2) -> void:
	var p := hero()
	var hero_face := look_face if look_face != 0 else (p.face if p else (1 if hp_pos.x < position.x else -1))
	seen = BridgeKoscheiRules.watched(position.x, hp_pos.x, hero_face)
	var dx := hp_pos.x - position.x
	match st:
		"poke_wind":
			if seen:
				_freeze()
				return
			t -= dt
			vel.x = 0.0
			if t <= 0.0:
				st = "poke"
				t = stat("poke_time")
				poked = false
			return
		"poke", "recover":
			super(dt, hp_pos)
			return
	cd -= dt
	if seen:
		_freeze()
		return
	if st == "frozen":
		Audio.play_at(&"heavy_thud", position, -1, 1.8)
	st = "walk"
	face = int(signf(dx)) if dx != 0.0 else face
	vel.x = face * stat("slide") if absf(dx) > stat("poke_range") * 0.7 else 0.0
	if cd <= 0.0 and SwampRules.in_reach(dx, hp_pos.y - position.y, stat("poke_range"), stat("range_y")):
		st = "poke_wind"
		t = stat("poke_wind")
		vel.x = 0.0

func _freeze() -> void:
	if st != "frozen":
		st = "frozen"
		Audio.play_at(&"heavy_thud", position, -1, 0.6)
	vel.x = 0.0
	t = 0.0

func _draw() -> void:
	if st == "frozen" and not dead:
		# Stone: a grey crust line at the feet and a cold glint on the face.
		var ink := Color(0.05, 0.03, 0.02, 0.7)
		draw_line(Vector2(-w * 0.55, -2), Vector2(w * 0.55, -2), ink, 4.0)
		draw_line(Vector2(-w * 0.5, -2), Vector2(w * 0.5, -2), Color("#9fe0c8", 0.6), 2.0)
	super()
