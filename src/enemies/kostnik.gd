## Костник, a small skeleton of Кощеево царство (bestiary §3.5 Кощей 6,
## reassemble): walks up at `speed` and strikes with a bone after `swing_w` s.
## On a killing blow it falls apart into a pile of bones instead of dying, and
## after `pile_time` s it stands up again with `reassemble_hp` of its max hp, at
## most `reassemble_max` times. A down strike, a slam, the Вспышка, a wall blow
## or the combo finisher breaks the pile (or the standing body) for good. Embers
## come only with the final death. Stats: enemies.json "kostnik".
class_name Kostnik
extends Rootling

## Times it got up; seconds of the pile left (< 0 = not a pile); blow landed.
var reassembled: int = 0
var pile_t: float = -1.0
var struck: bool = false
## Hit points a pile holds at: above 0 so nothing counts it dead, any blow takes it to 0 again.
const PILE_HP: float = 0.01

func _load_stats() -> void:
	kind_id = "kostnik"
	_apply_row()

func is_winding() -> bool:
	return st == "swing_w" or st == "rise"

func is_under() -> bool:
	return false

func hurt_rect() -> Rect2:
	if st == "pile":
		return Rect2(position.x - w * 0.6, position.y - h * 0.35, w * 1.2, h * 0.35)
	return Rect2(position.x - w / 2.0, position.y - h, w, h)

func contact_damage() -> float:
	return 0.0 if st in ["pile", "rise"] else stat("contact")

## True when `hit` breaks the bones for good.
func breaks(hit: Hit) -> bool:
	var p := hero()
	var down := p != null and hit.kind == Hit.Kind.STRIKE and hit.source == p and p.atk_dir == "down"
	return BridgeKoscheiRules.pile_breaks(hit.kind, hit.finisher or (_brk != null and _brk.broken()), down)

## A killing blow lays the pile instead (Enemy.hurt asks before dying).
func _navi_lay_down(hit: Hit) -> bool:
	var br := breaks(hit)
	if st == "pile":
		if br:
			return false
		hp = PILE_HP
		return true
	if BridgeKoscheiRules.reassembles(reassembled, int(stat("reassemble_max")), br):
		hp = PILE_HP
		st = "pile"
		pile_t = stat("pile_time")
		vel = Vector2.ZERO
		kb = 0.0
		stun = 0.0
		Audio.play_at(&"ice_shatter", position, -1, 0.6)
		_mark().say("Рассыпался…", Tune.f("limb_word_time") * 0.6)
		return true
	return super(hit)

func think(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	cd -= dt
	var dx := hp_pos.x - position.x
	match st:
		"pile":
			vel.x = 0.0
			pile_t -= dt
			if pile_t <= 0.0:
				st = "rise"
				t = stat("rise_time")
		"rise":
			vel.x = 0.0
			if t <= 0.0:
				reassembled += 1
				hp = BridgeKoscheiRules.reassemble_hp(max_hp, stat("reassemble_hp"))
				pile_t = -1.0
				st = "recover"
				t = stat("recover")
				Audio.play_at(&"dirt_burst", position, -1, 1.4)
		"swing_w":
			vel.x = 0.0
			if t <= 0.0:
				st = "swing"
				t = stat("swing_time")
				struck = false
		"swing":
			vel.x = face * stat("swing_step")
			var r := Rect2(position.x + (0.0 if face > 0 else -stat("reach")), position.y - h, stat("reach"), h)
			if not struck and r.intersects(Rect2(hp_pos.x - Player.W / 2.0, hp_pos.y - Player.H, Player.W, Player.H)):
				struck = true
				hurt_hero(stat("swing_dmg"), Hit.Kind.CONTACT)
			if st == "swing" and t <= 0.0:
				st = "recover"
				t = stat("recover")
				vel.x = 0.0
		"recover":
			vel.x = 0.0
			if t <= 0.0:
				st = "walk"
				cd = _stat_range("cd_min", "cd_max")
		_:
			st = "walk"
			face = int(signf(dx)) if dx != 0.0 else face
			vel.x = face * stat("speed") if absf(dx) > stat("reach") * 0.7 else 0.0
			if cd <= 0.0 and SwampRules.in_reach(dx, hp_pos.y - position.y, stat("reach") + 20.0, stat("range_y")):
				st = "swing_w"
				t = navi_wind(stat("swing_w"))
				vel.x = 0.0

func _draw() -> void:
	if st == "pile" and not dead:
		var left := clampf(pile_t / maxf(stat("pile_time"), 0.01), 0.0, 1.0)
		var c := Color(String(stats.get("eye", "#9fff5a")))
		var ink := Color(0.05, 0.03, 0.02)
		# the window to finish it: a shrinking ring over the bones
		draw_arc(Vector2(0, -h * 0.55), 14.0, -PI / 2.0, -PI / 2.0 + TAU * left, 24, ink, 6.0)
		draw_arc(Vector2(0, -h * 0.55), 14.0, -PI / 2.0, -PI / 2.0 + TAU * left, 24, c, 3.0)
		_draw_glow(Vector2(0, -8), w * 0.7, c, 0.35 + 0.2 * sin(anim * 10.0))
	super()
