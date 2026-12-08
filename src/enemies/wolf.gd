## Снежный волк, the pack runner of Царство Морены (GDD enemies-and-elites §3.2:
## «бежит парой, кусает и отскакивает»; frost roster §3.3). Runs at the hero; in
## range it crouches (wind-up: flattens, the eye glows), bites forward with a low
## hop (touch ×bite_mult), then hops back away and recovers. Stats: enemies.json "wolf".
class_name Wolf
extends Enemy

## Direction of the current bite (-1/1).
var bdir: int = 1
## Витки Нави behind_hop (Ырка): this crouch is the high one, the hop goes over the hero.
var over: bool = false
## `anim` time from which the next hop over is allowed (behind_hop cd).
var over_ready: float = 0.0
## Air time of the current hop over, s.
var over_air: float = 0.0

func _load_stats() -> void:
	kind_id = "wolf"
	_apply_row()

func _behave(dt: float) -> void:
	think(dt, hero_pos())

func is_winding() -> bool:
	return st == "crouch"

## The bite hits harder on touch (§3.1 rule: ×1.5-ish in the dash).
func contact_damage() -> float:
	if st == "over":
		return 0.0  # The hop over the hero's head is not an attack (behind_hop).
	return stat("contact") * (stat("bite_mult") if st == "bite" else 1.0)

## One tick: run -> crouch (telegraph) -> bite -> hop (back off) -> recover -> run.
func think(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	cd -= dt
	var dx := hp_pos.x - position.x
	match st:
		"idle", "run":
			st = "run"
			face = int(signf(dx)) if dx != 0.0 else face
			vel.x = face * stat("speed") if absf(dx) > stat("stop") else 0.0
			if cd <= 0.0 and absf(dx) < stat("range_x") and absf(hp_pos.y - position.y) < stat("range_y") and not _navi_flank(hp_pos):
				st = "crouch"
				t = stat("crouch")
				vel.x = 0.0
				_navi_pick_over()
		"flank":
			_navi_flank_run(hp_pos)
		"crouch":
			vel.x = 0.0
			face = int(signf(dx)) if dx != 0.0 else face
			if t <= 0.0 and not _navi_start_over(hp_pos):
				st = "bite"
				bdir = face
				t = stat("bite_time")
				vel.y = -stat("bite_up")
		"bite":
			vel.x = bdir * stat("bite_speed")
			if t <= 0.0:
				st = "hop"
				t = stat("hop_time")
				vel.x = -bdir * stat("hop_speed")
				vel.y = -stat("hop_up")
		"hop":
			vel.x = -bdir * stat("hop_speed")
			if t <= 0.0:
				st = "recover"
				t = stat("recover")
				vel.x = 0.0
		"recover":
			vel.x = 0.0
			if t <= 0.0:
				st = "run"
				cd = _stat_range("cd_min", "cd_max")
		"over", "land":
			_navi_over_tick(hp_pos)

func _draw() -> void:
	_draw_over_mark()
	if _skin_draw():
		return
	_draw_windup_glow()
	var low := 10.0 if st == "crouch" else 0.0
	var stretch := 14.0 if st == "bite" else 0.0
	draw_set_transform(Vector2(0, low * 0.5), 0.0, Vector2(face, 1))
	var c := Color.WHITE if flash > 0.0 else Color(String(stats.color))
	var mane := Color(String(stats.get("mane", "#dde8f0")))
	var top := -h + low
	var body := PackedVector2Array([Vector2(-w * 0.5, top * 0.45), Vector2(-w * 0.35, top * 0.9), Vector2(w * 0.15, top * 0.95),
		Vector2(w * 0.35 + stretch, top * 1.05), Vector2(w * 0.6 + stretch, top * 0.7), Vector2(w * 0.4 + stretch, top * 0.45),
		Vector2(w * 0.3, top * 0.35), Vector2(-w * 0.4, top * 0.35)])
	draw_colored_polygon(body, c)
	# ears, snowy mane ridge, tail
	draw_colored_polygon(PackedVector2Array([Vector2(w * 0.3 + stretch, top * 1.0), Vector2(w * 0.36 + stretch, top * 1.35), Vector2(w * 0.44 + stretch, top * 0.95)]), c)
	draw_polyline(PackedVector2Array([Vector2(-w * 0.35, top * 0.9), Vector2(0, top * 0.98), Vector2(w * 0.3 + stretch, top * 1.02)]), mane, 4.0)
	draw_line(Vector2(-w * 0.5, top * 0.5), Vector2(-w * 0.75, top * 0.75 + sin(anim * 8.0) * 4.0), c, 6.0)
	# legs: run cycle, tucked in the crouch
	for i in 4:
		var lx := -w * 0.35 + i * w * 0.22
		var sw := 0.0 if st == "crouch" else sin(anim * 16.0 + i * 1.7) * 7.0
		draw_line(Vector2(lx, top * 0.4), Vector2(lx + sw, -2.0), c.darkened(0.25), 4.0)
	if st == "bite":
		draw_line(Vector2(w * 0.6 + stretch, top * 0.62), Vector2(w * 0.45 + stretch, top * 0.5), Color("#f3f6fa"), 2.0)
	_draw_windup_outline(body)
	_draw_eyes(Vector2(w * 0.42 + stretch, top * 0.82), Vector2(w * 0.5 + stretch, top * 0.8), 2.6, face)
	_draw_overlay()

# ---------------- Витки Нави: behind_hop (Ырка, navi-turns.md §3.3) ----------------

## A kind with behind_hop (navi.json) whose hop is ready makes this crouch the
## high one: it will hop over the hero instead of biting forward.
func _navi_pick_over() -> void:
	over = Navi.has(kind_id, "behind_hop") and anim >= over_ready

## End of a high crouch: jumps (hop_up) to hop_over_dx px behind the hero. True
## when it did (the bite waits for the landing).
func _navi_start_over(hp_pos: Vector2) -> bool:
	if not over:
		return false
	over = false
	var b := Navi.behaviour("behind_hop")
	var up := float(b.get("hop_up", stat("hop_up")))
	var to := NaviKindRules.over_x(position.x, hp_pos.x, float(b.get("hop_over_dx", stat("stop"))), room_w, w / 2.0 + Tune.f("wall_margin"))
	var dist := to - position.x
	st = "over"
	vel.y = -up
	vel.x = NaviKindRules.hop_vx(dist, up, Tune.f("gravity"))
	over_air = 2.0 * up / maxf(Tune.f("gravity"), 0.001)
	t = over_air
	over_ready = anim + float(b.get("cd", 0.0))
	return true

## Over: flies until it lands; land: turns to the hero, waits land_wait s, bites back.
func _navi_over_tick(hp_pos: Vector2) -> void:
	var dx := hp_pos.x - position.x
	if st == "over":
		# Landed: on the floor, falling, past the top of the arc (half the air time).
		if on_ground() and vel.y >= 0.0 and t < over_air * 0.5:
			st = "land"
			t = float(Navi.behaviour("behind_hop").get("land_wait", stat("crouch")))
			vel.x = 0.0
			face = int(signf(dx)) if dx != 0.0 else face
		return
	vel.x = 0.0
	face = int(signf(dx)) if dx != 0.0 else face
	if t <= 0.0:
		st = "bite"
		bdir = face
		t = stat("bite_time")
		vel.y = -stat("bite_up")

## The «high crouch» telegraph of behind_hop: a rising arc over the hero's side.
func _draw_over_mark() -> void:
	if dead or not ((st == "crouch" and over) or st == "land"):
		return
	var eye := Color(String(stats.get("eye", "#ffe27a")))
	var k := 1.0 - clampf(t / maxf(stat("crouch"), 0.01), 0.0, 1.0)
	if st == "crouch":
		draw_arc(Vector2(face * w * 0.6, -h), w * 0.7, PI, PI + PI * k, 16, Color(eye, 0.55), 3.0)
	else:
		draw_circle(Vector2(0, -h * 0.75), 4.0 + 3.0 * k, Color(eye, 0.9))
# ---------------- Витки Нави (design/gdd/navi-turns.md §3.3) ----------------

## Anim time before which this wolf starts no flank (flank cd).
var _flank_at: float = -INF
## X this flanker runs to, and its extra crouch (the second bite's gap).
var flank_x: float = 0.0
var _flank_extra: float = 0.0

## Running round to a flank side is a move, not an attack (fair touch).
func passive_touch() -> bool:
	return st == "flank" or super()

## Law 2 (flank): a wolf about to crouch with a free flanking mate near the
## hero splits the pair to both sides of him (side_dx px); both crouch `hold` s,
## the second bites sync_gap s later. True when the flank started.
func _navi_flank(hp_pos: Vector2) -> bool:
	if not navi_on("flank") or anim < _flank_at:
		return false
	var b := Navi.behaviour("flank")
	var mate: Wolf = null
	for o in _around(stat("range_x") + float(b.side_dx)):
		var wv := o as Wolf
		if wv == null or wv.st != "run" or wv.asleep or wv.stun > 0.0 or wv.navi_wait > 0.0 or not wv.navi_on("flank"):
			continue
		if absf(wv.position.x - hp_pos.x) >= wv.stat("range_x"):
			continue
		if mate == null or absf(wv.position.x - position.x) < absf(mate.position.x - position.x):
			mate = wv
	if mate == null:
		return false
	var sides := NaviHabits.flank_sides(position.x, mate.position.x, hp_pos.x)
	var fa := _navi_floor()
	var fb := mate._navi_floor()
	flank_begin(NaviHabits.flank_x(hp_pos.x, sides.x, float(b.side_dx), fa.x, fa.y), 0.0)
	mate.flank_begin(NaviHabits.flank_x(hp_pos.x, sides.y, float(b.side_dx), fb.x, fb.y), float(b.sync_gap))
	return true

## Starts the run to flank point `x`; `extra` s are added to the crouch.
func flank_begin(x: float, extra: float) -> void:
	var b := Navi.behaviour("flank")
	_flank_at = anim + float(b.cd)
	flank_x = x
	_flank_extra = extra
	st = "flank"
	# Never runs longer than the way at full speed plus the hold.
	t = absf(x - position.x) / maxf(stat("speed"), 1.0) + float(b.hold)

## One tick of the flank run: at the point (or out of time) it stops facing
## the hero and crouches hold (+ extra) s: the readable stand of the pair.
func _navi_flank_run(hp_pos: Vector2) -> void:
	var d := flank_x - position.x
	var step := stat("speed") / float(Engine.physics_ticks_per_second)
	if absf(d) <= step or t <= 0.0:
		vel.x = 0.0
		var dx := hp_pos.x - position.x
		face = int(signf(dx)) if dx != 0.0 else face
		st = "crouch"
		t = float(Navi.behaviour("flank").hold) + _flank_extra
		return
	face = 1 if d > 0.0 else -1
	vel.x = face * stat("speed")
