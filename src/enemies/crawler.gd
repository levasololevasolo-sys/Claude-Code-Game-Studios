## Трясинник, the ram (GDD enemies-and-elites §3.2, §3.4). Crawls at the hero;
## in range and level with him it rears up (wind-up), rushes, then rests. From
## tier 2 it crouches and leaps at a hero standing above it. Stats: enemies.json "crawler".
class_name Crawler
extends Enemy

## Витки Нави charge_leap (Багник): this crouch ends a charge and leaps at the hero.
var mud_leap: bool = false

func _load_stats() -> void:
	kind_id = "crawler"
	_apply_row()

func _behave(dt: float) -> void:
	think(dt, hero_pos())

func is_winding() -> bool:
	return st == "wind" or st == "crouch"

## ×charge_contact_mult while rushing or leaping (GDD §3.2).
func contact_damage() -> float:
	var c := stat("contact")
	return c * stat("charge_contact_mult") if st == "charge" or st == "leap" else c

## One tick of the state machine: walk -> wind -> charge -> recover -> walk,
## or (tier >= leap_tier) walk -> crouch -> leap -> recover.
func think(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	cd -= dt
	var dx := hp_pos.x - position.x
	var adx := absf(dx)
	match st:
		"idle", "walk":
			st = "walk"
			face = int(signf(dx)) if dx != 0.0 else face
			vel.x = face * stat("speed")
			if cd <= 0.0 and tier >= int(stat("leap_tier")) and hp_pos.y < position.y - stat("leap_dy") and adx < stat("leap_range_x"):
				st = "crouch"
				t = stat("crouch")
				vel.x = 0.0
			elif cd <= 0.0 and adx < stat("range_x") and absf(hp_pos.y - position.y) < stat("range_y"):
				st = "wind"
				t = stat("wind")
				vel.x = 0.0
				_navi_pair_call(hp_pos)
		"wind":
			vel.x = 0.0
			if t <= 0.0:
				st = "charge"
				t = stat("charge_time")
		"charge":
			vel.x = face * stat("charge")
			var at_wall := room_w > 0.0 and (position.x < stat("wall_stop") or position.x > room_w - stat("wall_stop"))
			if (t <= 0.0 or at_wall) and not _navi_charge_leap():
				st = "recover"
				t = stat("recover")
		"crouch":
			vel.x = 0.0
			if t <= 0.0:
				mud_leap = false
				st = "leap"
				vel.y = -stat("leap_up")
				vel.x = clampf(dx * stat("leap_side_mult"), -stat("leap_side_max"), stat("leap_side_max"))
				t = stat("leap_time")
		"leap":
			if on_ground() and vel.y >= 0.0 and t < stat("leap_time") - stat("leap_min_air"):
				st = "recover"
				t = stat("leap_recover")
				vel.x = 0.0
		"recover":
			vel.x *= pow(stat("recover_damp"), dt * 60.0)
			if t <= 0.0:
				st = "walk"
				cd = _stat_range("cd_min", "cd_max")

func _draw() -> void:
	_draw_mud_ring()
	if _skin_draw():
		return
	_draw_windup_glow()
	var rear := 0.0
	if st == "wind":
		rear = 8.0 + sin(anim * 60.0) * 2.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(face, 1))
	var body := PackedVector2Array([Vector2(-w / 2, 0), Vector2(-w / 2 + 6, -h * 0.7), Vector2(-4, -h), Vector2(w / 2 - 8, -h * 0.9 - rear), Vector2(w / 2, -h * 0.35 - rear * 0.5), Vector2(w / 2 - 4, 0)])
	var c := Color.WHITE if flash > 0.0 else Color(String(stats.color))
	draw_colored_polygon(body, c)
	for i in 4:
		var lx := -w / 2 + 10 + i * 12
		draw_line(Vector2(lx, -4), Vector2(lx - 6 + sin(anim * 12 + i) * 3, 0), Color("#2b3527"), 3.0)
	_draw_windup_outline(body)
	_draw_eyes(Vector2(w / 2 - 12, -h * 0.75 - rear), Vector2(w / 2 - 4, -h * 0.6 - rear), 3.0, face)
	_draw_overlay()

# ---------------- Витки Нави: charge_leap (Багник, navi-turns.md §3.3) ----------------

## At the end of a charge a kind with charge_leap (navi.json) may crouch (its
## crouch s, a mud ring under it) and leap at the hero (the tier-2 leap). True
## when it did; the rng is drawn only for such a kind, so виток 0 is unchanged.
func _navi_charge_leap() -> bool:
	if not Navi.has(kind_id, "charge_leap"):
		return false
	var b := Navi.behaviour("charge_leap")
	if not NaviKindRules.charge_leaps(rng.randf(), float(b.get("chance", 0.0))):
		return false
	st = "crouch"
	t = float(b.get("crouch", stat("crouch")))
	vel.x = 0.0
	mud_leap = true
	return true

## The charge_leap telegraph: a ring of mud (mud_ring_r) closing under it.
func _draw_mud_ring() -> void:
	if not mud_leap or st != "crouch" or dead:
		return
	var b := Navi.behaviour("charge_leap")
	var r := float(b.get("mud_ring_r", w))
	var k := 1.0 - clampf(t / maxf(float(b.get("crouch", 0.3)), 0.01), 0.0, 1.0)
	var mud := Color(String(stats.get("eye", "#b6e36b")))
	draw_set_transform(Vector2(0, -2), 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, r, Color("#1c2418", 0.55))
	draw_arc(Vector2.ZERO, r * (1.0 - 0.35 * k), 0.0, TAU, 32, Color(mud, 0.5 + 0.5 * k), 4.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
# ---------------- Витки Нави (design/gdd/navi-turns.md §3.3) ----------------

## Anim time before which this ram calls no partner (pair_charge cd).
var _pair_at: float = -INF

## Law 2 (pair_charge): a ram winding up calls the nearest free ram of the
## habit within pair_r; it rears up follow_gap s later and rams the same line.
func _navi_pair_call(hp_pos: Vector2) -> void:
	if not navi_on("pair_charge") or anim < _pair_at:
		return
	var b := Navi.behaviour("pair_charge")
	_pair_at = anim + float(b.cd)
	var best: Crawler = null
	for o in _around(float(b.pair_r)):
		var c := o as Crawler
		if c == null or c.st != "walk" or c.asleep or c.stun > 0.0 or c.navi_wait > 0.0 or not c.navi_on("pair_charge"):
			continue
		if best == null or absf(c.position.x - position.x) < absf(best.position.x - position.x):
			best = c
	if best == null:
		return
	best._pair_at = best.anim + float(b.cd)
	best.face = 1 if hp_pos.x > best.position.x else -1
	best.navi_queue(float(b.follow_gap), best._navi_pair_wind)

## The partner's own wind-up (after its hold): rears up, then rams.
func _navi_pair_wind() -> void:
	st = "wind"
	t = stat("wind")
	vel.x = 0.0

## Law 8 (death_echo): a bog puddle where it died.
func _death_echo() -> void:
	navi_bog()
