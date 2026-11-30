## Кладовик, the hoard keeper of Кощеево царство (bestiary §3.5 Кощей 4,
## debt_mark): squat and slow, it keeps `keep_dx` px off and every `debt_cd` s
## shakes its keys for `debt_w` s (a sign grows over the hero), then puts a debt
## on the hero: the next blow that hurts him counts ×`debt_mult`, once. The debt
## fades after `debt_time` s or with the Кладовик's death. Close up it swings
## the key ring. Stats: enemies.json "kladovik".
class_name Kladovik
extends Ringer

var debt_cd: float = 0.0

func _load_stats() -> void:
	kind_id = "kladovik"
	_apply_row()

func is_winding() -> bool:
	return st in ["debt_w", "keys_w"] or super()

func think(dt: float, hp_pos: Vector2) -> void:
	debt_cd -= dt
	var p := hero()
	if p:
		DebtMark.tick(p, dt)
	var dx := hp_pos.x - position.x
	var adx := absf(dx)
	match st:
		"debt_w":
			t -= dt
			vel.x = 0.0
			if t <= 0.0:
				if p and not p.dead:
					DebtMark.lay(p, stat("debt_mult"), stat("debt_time"), self)
					_mark().say("Долг!", Tune.f("limb_word_time") * 0.6)
					Audio.play_at(&"spirit_appear", hp_pos, -1, 0.7)
				st = "walk"
				debt_cd = stat("debt_cd")
				cd = maxf(cd, 0.6)
			return
		"keys_w":
			t -= dt
			vel.x = 0.0
			if t <= 0.0:
				st = "swipe"
				t = stat("swipe_time")
				swiped = false
			return
		"idle", "walk":
			t -= dt
			cd -= dt
			st = "walk"
			face = int(signf(dx)) if dx != 0.0 else face
			if adx > stat("keep_dx") + 40.0:
				vel.x = signf(dx) * stat("speed")
			elif adx < stat("keep_dx") - 60.0 and adx > stat("keys_range"):
				vel.x = -signf(dx) * stat("speed") * 0.7
			else:
				vel.x = 0.0
			var near_y := absf(hp_pos.y - position.y) < stat("range_y")
			if cd <= 0.0 and adx < stat("keys_range") and near_y:
				st = "keys_w"
				t = navi_wind(stat("keys_w"))
				vel.x = 0.0
			elif debt_cd <= 0.0 and adx < stat("range_x") and near_y and p != null and not DebtMark.owes(p) and in_view():
				st = "debt_w"
				t = stat("debt_w")
				vel.x = 0.0
			return
	# swipe / recover: the ringer's own.
	super(dt, hp_pos)

func _dead_tick(dt: float) -> void:
	var p := hero()
	if p:
		DebtMark.forgive(p, self)
	super(dt)

func _draw() -> void:
	var p := hero()
	if not dead and p and (st == "debt_w" or DebtMark.owes(p)):
		var at := p.position - position + Vector2(0, -Player.H - 34.0)
		var c := Color(String(stats.get("debt_colour", "#9fe0c8")))
		var k := 1.0
		if st == "debt_w":
			k = 1.0 - clampf(t / maxf(stat("debt_w"), 0.01), 0.0, 1.0)
		var r := 6.0 + 10.0 * k
		draw_circle(at, r + 3.0, Color(0.05, 0.03, 0.02, 0.8))
		draw_circle(at, r, Color(c, 0.4 + 0.5 * k))
		# a key: ring and bit
		draw_arc(at + Vector2(0, -2), r * 0.45, 0, TAU, 12, Color(0.05, 0.03, 0.02), 2.0)
		draw_line(at + Vector2(0, r * 0.1), at + Vector2(0, r * 0.8), Color(0.05, 0.03, 0.02), 2.0)
		if st == "debt_w":
			draw_line(center() - position, at, Color(c, 0.25 * k), 2.0)
	super()
