## Змей Горыныч, giant boss of Калинов мост (design/gdd/boss-fights.md §3.4).
## The body stays beyond the frame: only necks and heads come into the arena,
## out of the view edges. Phase 1: one head (right), phase 2: two (left and
## right), phase 3: three (the third from above). Each phase changes the heads'
## look (1 green, 2 bone plates and horns, 3 burnt with glowing cracks).
## A head can be hurt only while it lies on the bridge (state "down": after a
## bite, a slam, or a breath). Every blow from beyond the frame shows a glowing
## stripe at the view edge at the height of the blow for at least
## offscreen_warn s (low stripe: jump, high stripe: stay on the floor; the roll
## goes through anything). Attacks: bite, breath, slam, tail (from under the
## bridge), cross (two heads at once), rain (fireballs from above), triple
## (bites from the left, the right and above in turn). Weights per phase in
## bosses.json "gorynych" (attacks order = "attacks"). All numbers there.
## Навья стадия «Отрастающие головы» (виток 7+, design/gdd/navi-turns.md §3.6):
## see the stage section at the end (numbers: navi.json boss_stages.gorynych).
class_name GorynychBoss
extends LairBoss

## Head art (whole-frame sheets, master style, BossSheets) when present:
## forms head1..head3, code shapes otherwise.
const ART_ROOT: String = "res://assets/art/sprites/bosses_giant/gorynych/"

## The heads: {side (-1 left, 1 right, 0 top), st, t, p (centre), from, look,
## y (bite height), hit (blow already landed), tx (slam/bite target x), hurt_t}.
## Seconds every head has been back at rest (boss pace 2026-12-02, free_rest()).
var free_t: float = 0.0
var heads: Array[Dictionary] = []
## Pending combo steps (triple): {t, head, attack, low}.
var combo: Array[Dictionary] = []
## Heads whose state changed this tick (debug / the boss check).
var head_log: Array[String] = []
var _sheets: BossSheets

# ---------------- pure helpers (unit-tested) ----------------

## The view edge a head of `side` comes out of: x for -1/1, y for 0 (top).
static func edge_of(view: Rect2, side: int) -> float:
	if side < 0:
		return view.position.x
	if side > 0:
		return view.end.x
	return view.position.y

## Where a head of `side` waits, peeking in from its edge: `peek` px inside.
static func rest_pos(view: Rect2, side: int, ground_y: float, peek: float, rest_h: float, top_x: float) -> Vector2:
	if side == 0:
		return Vector2(top_x, view.position.y + peek * 0.6)
	return Vector2(edge_of(view, side) - side * peek, ground_y - rest_h)

## Bite height: low (centre bite_low_y above the floor; jump over it) or high
## (bite_high_y; stay on the floor). Pure.
static func bite_y(ground_y: float, low: bool, low_y: float, high_y: float) -> float:
	return ground_y - (low_y if low else high_y)

## Hit box of a head centred at `p` (w × h). Pure.
static func head_box(p: Vector2, hw: float, hh: float) -> Rect2:
	return Rect2(p.x - hw / 2.0, p.y - hh / 2.0, hw, hh)

## Heads in phase `ph`: [1], [1, -1], [1, -1, 0]. Pure.
static func sides_for(ph: int) -> Array[int]:
	var out: Array[int] = [1]
	if ph >= 2:
		out.append(-1)
	if ph >= 3:
		out.append(0)
	return out

## Fire on the floor of a breath from `edge_x` toward the centre (dir -1 from
## the right edge, +1 from the left), k of the sweep done: [x0, x1]. Pure.
static func breath_span(edge_x: float, dir: int, sweep: float, k: float) -> Vector2:
	var far := edge_x + dir * sweep * clampf(k, 0.0, 1.0)
	return Vector2(minf(edge_x, far), maxf(edge_x, far))

## True while the off-screen warning still shows: the blow lands at warn_t.
static func warning_left(t_in_state: float, warn_t: float) -> float:
	return maxf(warn_t - t_in_state, 0.0)

# ---------------- Enemy hooks ----------------

func _load_stats() -> void:
	super()
	# The giant has no drawn whole-body skin (its heads draw themselves).
	kind_id = "gorynych_giant"
	w = stat("head_w")
	h = stat("head_h")

func _ready() -> void:
	super()
	_fx.z_index = int(stat("heads_z"))

func contact_damage() -> float:
	return 0.0

## Only a head lying on the bridge can be hit: its box; far away otherwise.
func hurt_rect() -> Rect2:
	var hd := down_head()
	if hd.is_empty():
		return Rect2(-100000.0, -100000.0, 1.0, 1.0)
	return head_box(hd.p, stat("head_w"), stat("head_h"))

func hurt(hit: Hit) -> float:
	if not dead and not gate_off and down_head().is_empty() and hit.kind != Hit.Kind.TICK:
		return 0.0
	var d := super(hit)
	var hd := down_head()
	if not hd.is_empty():
		hd.hurt_t = 0.2
		if d > 0.0:
			hd.struck = true
	return d

## The lying head nearest the hero, {} when none lies.
func down_head() -> Dictionary:
	var best: Dictionary = {}
	var hx := hero_pos().x
	for hd in heads:
		if hd.st == "down" and (best.is_empty() or absf(hd.p.x - hx) < absf(best.p.x - hx)):
			best = hd
	return best

func _behave(dt: float) -> void:
	if heads.is_empty():
		_spawn_heads()
	if intro_hold(dt):
		_tick_heads(dt, hero_pos(), true)
		return
	think(dt, hero_pos())
	_redraw_fx()

func _dead_tick(dt: float) -> void:
	for hd in heads:
		if hd.st != "dead":
			hd.st = "dead"
			hd.t = 0.0
		hd.t += dt
		var fall := Vector2(hd.p.x, ground() - stat("head_h") * 0.35)
		hd.p = hd.p.move_toward(fall, 900.0 * dt)
	if not heads.is_empty():
		position = (heads[0].p as Vector2) + Vector2(0, stat("head_h") * 0.35)
	super(dt)

# ---------------- view ----------------

## The camera view in world space; the arena itself out of a world (tests).
func view_rect() -> Rect2:
	if world and is_inside_tree() and get_viewport():
		var r := get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
		if r.size.x > 10.0:
			return r
	var vw := room_w if room_w > 0.0 else 1280.0
	return Rect2(0.0, ground() - 640.0, vw, 720.0)

# ---------------- heads ----------------

func _new_head(side: int, look: int) -> Dictionary:
	var v := view_rect()
	var from := Vector2(edge_of(v, side) + side * 500.0, ground() - stat("rest_h")) if side != 0 else Vector2(v.get_center().x, v.position.y - 500.0)
	return { "side": side, "st": "rise", "t": 0.0, "p": from, "look": look, "y": 0.0, "hit": false, "tx": 0.0, "hurt_t": 0.0, "dir": -side if side != 0 else 1, "k": 0.0 }

func _spawn_heads() -> void:
	for s in sides_for(phase):
		heads.append(_new_head(s, phase))

func _head(side: int) -> Dictionary:
	for hd in heads:
		if int(hd.side) == side:
			return hd
	return {}

func _rest_of(hd: Dictionary) -> Vector2:
	var v := view_rect()
	var bob := sin(anim * 1.6 + float(hd.side) * 1.3) * stat("rest_bob")
	var top_x := clampf(hero_pos().x, v.position.x + 260.0, v.end.x - 260.0)
	return rest_pos(v, int(hd.side), ground(), stat("peek"), stat("rest_h"), top_x) + Vector2(0, bob)

func _head_to(hd: Dictionary, s: String, time: float = 0.0) -> void:
	hd.st = s
	hd.t = time
	hd.t0 = time
	hd.at = 0.0
	hd.hit = false
	head_log.append("%d:%s" % [int(hd.side), s])

## All heads at rest (the boss may pick the next attack).
func heads_free() -> bool:
	for hd in heads:
		if hd.st != "rest":
			return false
	return combo.is_empty()

## Starts `attack` on head `hd` (bite, breath, slam). `dmgk` >= 0: the blow's
## damage multiplier instead of the row's (a Навья стадия move), -1 = the row's.
func _start(hd: Dictionary, attack: String, low: bool = true, dmgk: float = -1.0) -> void:
	var v := view_rect()
	hd.dmgk = dmgk
	match attack:
		"bite":
			hd.y = bite_y(ground(), low, stat("bite_low_y"), stat("bite_high_y"))
			if int(hd.side) == 0:
				_start(hd, "slam", true, dmgk)
				return
			_head_to(hd, "bite_w", windup(stat("bite_warn"), fast(), stat("offscreen_warn")))
		"breath":
			if int(hd.side) == 0:
				_start(hd, "slam", true, dmgk)
				return
			_head_to(hd, "breath_w", windup(stat("breath_warn"), fast(), stat("offscreen_warn")))
		"slam":
			hd.tx = clampf(hero_pos().x, v.position.x + 120.0, v.end.x - 120.0)
			_head_to(hd, "slam_w", windup(stat("slam_warn"), fast(), stat("offscreen_warn")))
	attack_log.append(attack)

## One tick of every head. `hold`: they only drift to rest (the poster).
func _tick_heads(dt: float, hp_pos: Vector2, hold: bool = false) -> void:
	var v := view_rect()
	var g := ground()
	var hero_box := Rect2(hp_pos.x - Player.W / 2.0, hp_pos.y - Player.H, Player.W, Player.H)
	var dmg := stat("dmg")
	for hd in heads:
		hd.hurt_t = maxf(float(hd.hurt_t) - dt, 0.0)
		hd.at = float(hd.get("at", 0.0)) + dt
		var side := int(hd.side)
		var p: Vector2 = hd.p
		match String(hd.st):
			"rise":
				hd.p = p.move_toward(_rest_of(hd), stat("head_return_speed") * dt)
				if (hd.p as Vector2).distance_to(_rest_of(hd)) < 4.0:
					_head_to(hd, "rest")
			"rest":
				hd.p = p.lerp(_rest_of(hd), minf(1.0, dt * 4.0))
			"bite_w":
				# pulls back beyond the edge at the bite height; the stripe glows
				var off := Vector2(edge_of(v, side) + side * stat("head_w") * 0.8, float(hd.y))
				hd.p = p.move_toward(off, stat("head_return_speed") * 1.5 * dt)
				hd.t = float(hd.t) - dt
				if hd.t <= 0.0 and not hold:
					_head_to(hd, "bite")
					hd.p = off
					if world:
						world.add_shake(stat("bite_shake"))
			"bite":
				var stop := edge_of(v, -side) + side * stat("bite_stop")
				hd.p = Vector2(move_toward(p.x, stop, stat("bite_speed") * dt), float(hd.y))
				if not hd.hit and head_box(hd.p, stat("head_w") * 0.8, stat("bite_box_h")).intersects(hero_box) and _hero_open():
					hd.hit = true
					hurt_hero(dmg * _head_k(hd, "bite_dmg_mult"), Hit.Kind.PROJECTILE)
				if absf((hd.p as Vector2).x - stop) < 1.0:
					_lie(hd)
			"breath_w":
				hd.p = p.lerp(_rest_of(hd) + Vector2(0, -stat("breath_rear")), minf(1.0, dt * 5.0))
				hd.t = float(hd.t) - dt
				if hd.t <= 0.0 and not hold:
					_head_to(hd, "breath", stat("breath_time"))
			"breath":
				hd.t = float(hd.t) - dt
				hd.k = 1.0 - float(hd.t) / maxf(stat("breath_time"), 0.01)
				var span := breath_span(edge_of(v, side), -side, stat("breath_sweep"), hd.k)
				if not hd.hit and hp_pos.x > span.x and hp_pos.x < span.y and hp_pos.y > g - stat("fire_h") and _hero_open():
					hd.hit = true
					hurt_hero(dmg * _head_k(hd, "breath_dmg_mult"), Hit.Kind.PROJECTILE)
				if hd.t <= 0.0:
					hd.p = Vector2(edge_of(v, side) - side * stat("peek") * 0.9, p.y)
					_lie(hd, stat("breath_open"))
			"slam_w":
				hd.p = p.move_toward(Vector2(float(hd.tx), v.position.y - stat("head_h") * 0.2), stat("head_return_speed") * 1.5 * dt)
				hd.t = float(hd.t) - dt
				if hd.t <= 0.0 and not hold:
					_head_to(hd, "slam")
			"slam":
				var ly := g - stat("head_h") * 0.35
				hd.p = Vector2(float(hd.tx), move_toward(p.y, ly, stat("slam_speed") * dt))
				if not hd.hit and head_box(hd.p, stat("head_w") * 0.6, stat("head_h")).intersects(hero_box) and _hero_open():
					hd.hit = true
					hurt_hero(dmg * _head_k(hd, "slam_dmg_mult"), Hit.Kind.PROJECTILE)
				if absf((hd.p as Vector2).y - ly) < 1.0:
					if world:
						world.add_shake(stat("slam_shake"))
					_lie(hd)
			"down":
				hd.p = Vector2(p.x, move_toward(p.y, g - stat("head_h") * 0.35, 1200.0 * dt))
				hd.t = float(hd.t) - dt
				if hd.t <= 0.0:
					if in_stage() and not bool(hd.get("struck", true)):
						_regrow(hd)
					_head_to(hd, "back")
			"back":
				hd.p = p.move_toward(_rest_of(hd), stat("head_return_speed") * dt)
				if (hd.p as Vector2).distance_to(_rest_of(hd)) < 6.0:
					_head_to(hd, "rest")

## The head falls onto the bridge: open to blows for `time` s (bite_open).
func _lie(hd: Dictionary, time: float = -1.0) -> void:
	if in_stage():
		# Отрастающие головы: it lies down_time s; not struck in that time, it regrows
		time = float((stage_row.get("regrow", {}) as Dictionary).get("down_time", 3.0))
		hd.struck = false
	_head_to(hd, "down", (stat("bite_open") if time < 0.0 else time))
	if world:
		world.add_shake(stat("lie_shake"))

# ---------------- the cycle ----------------

func think(dt: float, hp_pos: Vector2) -> void:
	if in_stage():
		vel = Vector2.ZERO
		_tick_heads(dt, hp_pos)
		_tick_combo(dt)
		navi_think(dt, hp_pos)
		return
	t -= dt
	line_t -= dt
	_tick_line_queue()
	vel = Vector2.ZERO
	_tick_heads(dt, hp_pos)
	_tick_combo(dt)
	free_t = free_t + dt if heads_free() else 0.0
	match st:
		"idle":
			if t <= 0.0 and heads_free() and free_t >= free_rest():
				if not summon_queue.is_empty():
					_summon(summon_queue.pop_front())
					_rest(0.0)
				else:
					_pick(hp_pos)
		"roar":
			if t <= 0.0:
				_rest(0.0)
	_tick_hazards(dt, hp_pos)

## Boss pace 2026-12-02: the pause once every head is back at rest before the
## next attack. His rest timer runs while a head still strikes and lies, so it
## never held him back; the bot counted the same ~16 attacks a minute before
## and after boss_rest_mult. Same formula as the others' (LairBoss.rest_time).
func free_rest() -> float:
	return rest_time(stat("rest"), 0.0, fast(), -1.0, Tune.data)

## Next attack by the phase's weight row (vary_weights memory).
func _pick(hp_pos: Vector2) -> void:
	var names: Array = stats.get("attacks", [])
	var rows: Array = stats.get("weights", [])
	var a := String(names[roll_attack(rows[mini(phase, rows.size()) - 1])])
	var r := _head(1)
	var l := _head(-1)
	var top := _head(0)
	var any: Dictionary = heads[rng.randi() % heads.size()]
	var low := rng.randf() < 0.5
	match a:
		"bite", "breath":
			var hd := any if int(any.side) != 0 else r
			_start(hd, a, low)
		"slam":
			_start(top if not top.is_empty() else any, "slam")
		"tail":
			attack_log.append("tail")
			var x := clampf(hp_pos.x, 80.0, (room_w if room_w > 0.0 else 1280.0) - 80.0)
			hazards.append({ "kind": "tail", "x": x, "t": 0.0, "warn": windup(stat("tail_warn"), fast(), stat("min_windup")), "hit": false })
			_rest(stat("tail_rest_add"))
			return
		"cross":
			if l.is_empty():
				_start(r, "bite", low)
			else:
				attack_log.append("cross")
				var burn := r if rng.randf() < 0.5 else l
				var bite := l if burn == r else r
				_start(burn, "breath")
				_start(bite, "bite", false)
		"rain":
			attack_log.append("rain")
			var v := view_rect()
			var n := int(stat("rain_n"))
			var gap := (v.size.x - 160.0) / float(n)
			var hero_i := int(clampf((hp_pos.x - v.position.x - 80.0) / gap, 0, n - 1))
			for i in n:
				var x := v.position.x + 80.0 + gap * (float(i) + 0.5)
				if i == hero_i:
					x = hp_pos.x
				hazards.append({ "kind": "rain", "x": x, "t": -i * stat("rain_step"), "warn": windup(stat("rain_warn"), fast(), stat("offscreen_warn")), "hit": false })
			_rest(stat("rain_rest_add"))
			return
		"triple":
			attack_log.append("triple")
			var step := stat("triple_gap")
			combo.append({ "t": 0.0, "side": -1, "attack": "bite", "low": true })
			combo.append({ "t": step, "side": 1, "attack": "bite", "low": false })
			combo.append({ "t": step * 2.0, "side": 0, "attack": "slam", "low": true })
	_rest(0.0)

func _tick_combo(dt: float) -> void:
	for c in combo:
		c.t = float(c.t) - dt
	var due := combo.filter(func(c: Dictionary) -> bool: return float(c.t) <= 0.0)
	for c: Dictionary in due:
		combo.erase(c)
		var hd := _head(int(c.side))
		if hd.is_empty():
			hd = _head(1)
		if hd.st in ["rest", "back", "rise"]:
			_start(hd, String(c.attack), bool(c.low), float(c.get("dmgk", -1.0)))

func _enter_rage() -> void:
	super()
	hazards.clear()
	combo.clear()
	for hd in heads:
		hd.look = phase
		if hd.st != "rest":
			_head_to(hd, "back")
	for s in sides_for(phase):
		if _head(s).is_empty():
			heads.append(_new_head(s, phase))

# ---------------- hazards ----------------

func _tick_hazards(dt: float, hp_pos: Vector2) -> void:
	var g := ground()
	var dmg := stat("dmg")
	for hz: Dictionary in hazards:
		hz.t = float(hz.t) + dt
		var warn := float(hz.warn)
		match String(hz.kind):
			"tail":
				if not hz.hit and hz.t > warn and hz.t < warn + stat("tail_act") \
						and absf(hp_pos.x - float(hz.x)) < stat("tail_w") / 2.0 + Player.W / 2.0 and hp_pos.y > g - stat("tail_h") and _hero_open():
					hz.hit = true
					hurt_hero(dmg * float(hz.get("dmgk", stat("tail_dmg_mult"))), Hit.Kind.PROJECTILE)
				if absf(float(hz.t) - warn) < dt and world:
					world.add_shake(10.0)
					BossFx.impact(_fx, Vector2(float(hz.x), g + 6.0), BossFx.row(fx_id(), "tail_sweep").get("impact", {}))
			"rain":
				if not hz.get("boom", false) and hz.t >= warn:
					hz.boom = true
					fx_burst("fireball", Vector2(float(hz.x), g + 8.0), "hit", BossFx.FOOT, stat("rain_r") * 3.6)
				if not hz.hit and hz.t > warn and hz.t < warn + 0.15 \
						and absf(hp_pos.x - float(hz.x)) < stat("rain_r") + Player.W / 2.0 and hp_pos.y > g - stat("rain_r") * 2.0 and _hero_open():
					hz.hit = true
					hurt_hero(dmg * float(hz.get("dmgk", stat("rain_dmg_mult"))), Hit.Kind.PROJECTILE)
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool:
		var end := float(hz.warn) + (stat("tail_act") if hz.kind == "tail" else 0.45)
		return float(hz.t) < end))

# ---------------- light and drawing ----------------

func _draw() -> void:
	pass

## Sheet anim name for a head state.
static func anim_for(st_name: String) -> String:
	match st_name:
		"bite_w", "slam_w":
			return "bite_w"
		"bite", "slam":
			return "bite"
		"breath_w":
			return "breath_w"
		"breath":
			return "breath"
		"down", "dead":
			return "down"
	return "idle"

func _draw_fx() -> void:
	if _sheets == null:
		_sheets = BossSheets.open(ART_ROOT)
	var v := view_rect()
	var g := ground()
	var th := GameSettings.threat()
	# hazards under the heads
	for hz: Dictionary in hazards:
		var x := float(hz.x)
		var warn := float(hz.warn)
		var k := clampf(float(hz.t) / maxf(warn, 0.01), 0.0, 1.0)
		var c := threat_col(warn - float(hz.t))
		match String(hz.kind):
			"tail":
				var tw := stat("tail_w")
				if float(hz.t) < warn:
					PaintFx.rect(_fx, Rect2(x - tw / 2.0, g - 10.0, tw, 14.0), Color(c, zone_fill(k)))
					for i in 4:
						var cx := x - tw / 2.0 + tw * (float(i) + 0.5) / 4.0
						PaintFx.line(_fx, Vector2(cx, g), Vector2(cx + sin(i * 2.1) * 14.0, g - 18.0 * k), c, 4.0)
				else:
					var tr := BossFx.row(fx_id(), "tail_sweep")
					var tk := (float(hz.t) - warn) / maxf(stat("tail_act"), 0.01)
					var env := BossFx.envelope(tk)
					if not BossFx.draw(_fx, fx_id(), "tail_sweep", BossFx.frame_k(tr, "", tk), Vector2(x, g + 6.0), stat("tail_h") * 1.1 * env.x, 0.0,
							x > v.get_center().x, BossFx.FOOT, Color(1, 1, 1, env.y)):
						var up := clampf((float(hz.t) - warn) / 0.12, 0.0, 1.0) * stat("tail_h")
						_spike(Vector2(x, g), tw * 0.55, up)
			"rain":
				if float(hz.t) < 0.0:
					continue
				var r := stat("rain_r")
				if float(hz.t) < warn:
					PaintFx.circle(_fx, Vector2(x, g - 4.0), r * (0.4 + 0.6 * k), Color(c, zone_fill(k)))
					PaintFx.arc(_fx, Vector2(x, g - 4.0), r, 0.0, TAU, 28, c, 4.0)
					# the falling ball, already in view for the last part of the warning
					var by := lerpf(v.position.y - 60.0, g - r, maxf(0.0, (k - 0.55) / 0.45))
					if k > 0.55:
						var fr := BossFx.row(fx_id(), "fireball")
						if not BossFx.draw_shot(_fx, fx_id(), "fireball", BossFx.frame_loop(fr, "fall", anim, 12.0), Vector2(x, by), r * 4.0, PI * 0.25, false,
								Vector2(0.8, 0.75), Vector2(0.0, 900.0), BossFx.shot_hue(fx_id(), "fireball"), anim):
							_fireball(Vector2(x, by), r * 0.8)
				elif not BossFx.has(fx_id(), "fireball"):
					PaintFx.circle(_fx, Vector2(x, g - r * 0.6), r * 1.3, Color(1.0, 0.55, 0.15, 0.7))
	for hd in heads:
		_draw_head(hd, v, g, th)

func _spike(base: Vector2, hw: float, up: float) -> void:
	var pts := PackedVector2Array([base + Vector2(-hw, 0), base + Vector2(-hw * 0.3, -up * 0.6), base + Vector2(0, -up), base + Vector2(hw * 0.35, -up * 0.55), base + Vector2(hw, 0)])
	PaintFx.colored_polygon(_fx, pts, Color("#2e3a22"))
	pts.append(pts[0])
	PaintFx.polyline(_fx, pts, Color(0.02, 0.02, 0.03), 5.0)

func _fireball(p: Vector2, r: float) -> void:
	PaintFx.circle(_fx, p, r * 1.6, Color(1.0, 0.45, 0.1, 0.35))
	PaintFx.circle(_fx, p, r, Color(1.0, 0.6, 0.15))
	PaintFx.circle(_fx, p, r * 0.55, Color(1.0, 0.92, 0.6))
	PaintFx.arc(_fx, p, r, 0.0, TAU, 20, Color(0.1, 0.02, 0.0), 3.0)

## Neck anchor beyond the edge the head comes out of.
func _anchor(hd: Dictionary, v: Rect2, g: float) -> Vector2:
	match int(hd.side):
		-1:
			return Vector2(v.position.x - 300.0, g - stat("rest_h") + 60.0)
		1:
			return Vector2(v.end.x + 300.0, g - stat("rest_h") + 60.0)
	return Vector2((hd.p as Vector2).x * 0.5 + v.get_center().x * 0.5, v.position.y - 300.0)

func _draw_head(hd: Dictionary, v: Rect2, g: float, th: Color) -> void:
	var side := int(hd.side)
	# where the head is drawn: its place plus the wind-up, the thrust and the
	# shudder of the blow (looks only; hits use hd.p)
	var p: Vector2 = (hd.p as Vector2) + pose_offset(String(hd.st), float(hd.get("t", 0.0)), float(hd.get("t0", 0.0)),
		float(hd.get("at", 0.0)), side, anim)
	var look := int(hd.look)
	var hw := stat("head_w")
	var hh := stat("head_h")
	var dirv := Vector2(-side, 0) if side != 0 else Vector2(0, 1)
	# 1) the off-screen warning stripe at the edge (bite) / the shadow (slam)
	if hd.st == "bite_w":
		var left := float(hd.t)
		var c := threat_col(left)
		var ey := float(hd.y)
		var ex := edge_of(v, side)
		var k := 1.0 - clampf(left / maxf(stat("bite_warn"), 0.01), 0.0, 1.0)
		var bh := stat("bite_box_h")
		var band := Rect2(minf(ex, ex - side * 220.0), ey - bh / 2.0, 220.0, bh)
		PaintFx.rect(_fx, band, Color(c, zone_fill(k)))
		PaintFx.rect(_fx, band, c, false, 4.0)
		for i in 3:
			var ax := ex - side * (40.0 + i * 56.0 + 20.0 * sin(anim * 8.0))
			PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(ax, ey - 22), Vector2(ax - side * 34.0, ey), Vector2(ax, ey + 22)]), Color(c, 0.9))
	elif hd.st == "slam_w":
		var c2 := threat_col(float(hd.t))
		var k2 := 1.0 - clampf(float(hd.t) / maxf(stat("slam_warn"), 0.01), 0.0, 1.0)
		var tx := float(hd.tx)
		_fx.draw_set_transform(Vector2(tx, g - 6.0), 0.0, Vector2(1.0, 0.25))
		PaintFx.circle(_fx, Vector2.ZERO, hw * 0.45 * (0.5 + 0.5 * k2), Color(c2, zone_fill(k2)))
		PaintFx.arc(_fx, Vector2.ZERO, hw * 0.45, 0.0, TAU, 32, c2, 12.0)
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		PaintFx.line(_fx, Vector2(tx, v.position.y + 8.0), Vector2(tx, v.position.y + 60.0), c2, 6.0)
	elif hd.st == "breath_w" or hd.st == "breath":
		var ex2 := edge_of(v, side)
		var c3 := threat_col(float(hd.t)) if hd.st == "breath_w" else Color(1.0, 0.5, 0.12)
		var kk := float(hd.k) if hd.st == "breath" else 1.0
		var span := breath_span(ex2, -side, stat("breath_sweep"), kk)
		if hd.st == "breath_w":
			var zone := Rect2(span.x, g - stat("fire_h"), span.y - span.x, stat("fire_h"))
			PaintFx.rect(_fx, zone, Color(c3, 0.18))
			PaintFx.rect(_fx, zone, c3, false, 3.0)
	# 2) the neck: a chain of bones from beyond the edge to the head, scaled
	# tiles laid bone by bone (else the old outlined curve)
	var a := _anchor(hd, v, g)
	var col := _skin(look)
	_collar = {}
	if not _draw_neck(hd, a, p, side, look):
		var neck := PackedVector2Array()
		var mid := (a + p) / 2.0 + Vector2(0, -120.0 if side != 0 else 0.0) + Vector2(60.0 * side, 0)
		for i in 13:
			var s := float(i) / 12.0
			neck.append(a.lerp(mid, s).lerp(mid.lerp(p - dirv * hw * 0.2, s), s))
		var nw := stat("neck_w")
		PaintFx.polyline(_fx, neck, Color(0.02, 0.02, 0.04), nw + 12.0, true)
		PaintFx.polyline(_fx, neck, col, nw, true)
		PaintFx.polyline(_fx, neck, Color(col.lightened(0.25), 0.9), nw * 0.35, true)
		for i in range(1, 12):
			var q := neck[i]
			PaintFx.arc(_fx, q, nw * 0.36, 0.0, PI, 6, Color(0.02, 0.02, 0.04, 0.6), 3.0)
	# 3) the head: sheet frame when the art is in, else outlined code shapes
	var mod := Color(1, 1, 1) if float(hd.hurt_t) <= 0.0 else Color(1.8, 1.8, 1.8)
	if not _sheets.draw(_fx, "head%d" % look, _sheets.fallback("head%d" % look, anim_for(String(hd.st))), float(hd.get("at", 0.0)), p, -side if side != 0 else 1, 1.0, mod, PI * 0.5 if side == 0 else 0.0):
		_draw_code_head(hd, p, side, look, col)
	else:
		_draw_collar()
	# 4) fire of the breath over everything
	if hd.st == "breath":
		var span2 := breath_span(edge_of(v, side), -side, stat("breath_sweep"), float(hd.k))
		var face := -side if side != 0 else 1
		var mp := cell_point(_sheets, "head%d" % look, _sheets.fallback("head%d" % look, "breath"), float(hd.get("at", 0.0)), p, face, 0.0, "mouth")
		var mouth: Vector2 = mp[0] if float(mp[1]) > 0.0 else p + dirv * hw * 0.45 + Vector2(0, hh * 0.15)
		var tip := Vector2(span2.x if side > 0 else span2.y, g)
		var fz := Rect2(span2.x, g - stat("fire_h"), span2.y - span2.x, stat("fire_h"))
		if _draw_breath_art(mouth, tip, fz, g, look):
			return
		for i in 5:
			var wob := Vector2(0, sin(anim * 20.0 + i) * 10.0)
			PaintFx.line(_fx, mouth, tip + wob, Color(1.0, 0.4 + 0.1 * i, 0.1, 0.5), 46.0 - i * 7.0)
		PaintFx.rect(_fx, fz, Color(1.0, 0.45, 0.1, 0.55))
		var fx := fz.position.x
		while fx < fz.end.x:
			var fh := stat("fire_h") * (0.6 + 0.4 * sin(anim * 14.0 + fx * 0.05))
			PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(fx, g), Vector2(fx + 18.0, g - fh), Vector2(fx + 36.0, g)]), Color(1.0, 0.75, 0.25, 0.85))
			fx += 30.0

## The fire tint of head `look` over the orange painted fire: 1 green-yellow,
## 2 orange, 3 red-white. Pure.
static func fire_tint(look: int) -> Color:
	match look:
		1:
			return Color(0.95, 1.08, 0.62)
		3:
			return Color(1.25, 0.85, 0.85)
	return Color.WHITE

## The painted breath: one stream from the jaws to the deck (narrow at the
## mouth, widening as it falls, two painted frames over each other so it
## churns), the splash and the glow where it hits, burning planks along the
## sweep, tinted per head. False when the art is missing.
func _draw_breath_art(mouth: Vector2, tip: Vector2, fz: Rect2, g: float, look: int) -> bool:
	var br := BossFx.row(fx_id(), "fire_breath")
	var tex := BossFx.texture(br)
	if tex == null:
		return false
	var tint := fire_tint(look)
	var fh := stat("fire_h")
	var pr := BossFx.row(fx_id(), "fire_pool")
	var step := fh * 1.5
	var x := fz.position.x + step * 0.5
	var i := 0
	while x < fz.end.x:
		BossFx.draw(_fx, fx_id(), "fire_pool", BossFx.frame_loop(pr, "loop", anim + i * 0.13, 10.0), Vector2(x, g + 6.0), fh * 1.4, 0.0, i % 2 == 1, BossFx.FOOT, tint)
		x += step
		i += 1
	# the glow it throws on the deck: flat, so it lights the planks, not the dark under them
	_fx.draw_set_transform(Vector2(tip.x, g - fh * 0.15), 0.0, Vector2(1.0, 0.42))
	for r: float in [fh * 2.6, fh * 1.7, fh * 1.0]:
		PaintFx.circle(_fx, Vector2.ZERO, r, Color(1.0, 0.55, 0.15, 0.12) * tint)
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var n := maxi(int(br.get("frames", 1)), 1)
	var w0 := fh * 0.45
	var w1 := fh * 1.7
	for layer in 2:
		var f := BossFx.frame_loop(br, "loop", anim + layer * 0.21, 14.0)
		var mod := tint if layer == 0 else Color(tint, 0.75)
		var wk := 1.0 if layer == 0 else 0.7
		var u0 := float(f) / float(n)
		var u1 := u0 + 1.0 / float(n)
		_fx.draw_primitive(jet_quad(mouth, tip, w0 * wk, w1 * wk), PackedColorArray([mod, mod, mod, mod]),
			PackedVector2Array([Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0)]), tex)
	var hr := BossFx.row(fx_id(), "fireball")
	BossFx.draw(_fx, fx_id(), "fireball", BossFx.frame_loop(hr, "hit", anim, 12.0), Vector2(tip.x, g + 8.0), fh * 2.4, 0.0, false, BossFx.FOOT, tint)
	PaintFx.circle(_fx, mouth, fh * 0.35, Color(1.0, 0.85, 0.5, 0.35) * tint)
	return true

## The four corners of a jet from `a` to `b`: `w0` wide at `a`, `w1` at `b`, in
## the order top-a, top-b, bottom-b, bottom-a (the painted strip runs a to b). Pure.
static func jet_quad(a: Vector2, b: Vector2, w0: float, w1: float) -> PackedVector2Array:
	var d := (b - a).normalized()
	if d == Vector2.ZERO:
		d = Vector2.RIGHT
	var nrm := Vector2(-d.y, d.x)
	return PackedVector2Array([a - nrm * w0 * 0.5, b - nrm * w1 * 0.5, b + nrm * w1 * 0.5, a + nrm * w0 * 0.5])

## The look-only offset of a head in state `st` (`t` left of `t0`, `at` s in
## the state, `side` it comes from, `clock` the boss's anim time): it rears back
## and up over a breath wind-up, thrusts at the first breath and shudders while
## it burns, lifts before a slam, and jolts as a bite or slam lands. Pure.
static func pose_offset(st: String, t: float, t0: float, at: float, side: int, clock: float) -> Vector2:
	var back := Vector2(side, 0.0) if side != 0 else Vector2(0.0, -1.0)
	var k := 1.0 - clampf(t / maxf(t0, 0.01), 0.0, 1.0)
	match st:
		"breath_w":
			var e := k * k * (3.0 - 2.0 * k)
			return back * 55.0 * e + Vector2(0.0, -35.0 * e)
		"breath":
			# a snap forward peaking at 1/12 s, then held leaning in while it burns
			var x := at * 12.0
			var thrust := 20.0 * minf(x, 1.0) + 45.0 * x * exp(1.0 - x)
			return -back * thrust + Vector2(sin(clock * 47.0) * 2.5, cos(clock * 39.0) * 2.5)
		"slam_w":
			return Vector2(0.0, -40.0 * k)
		"down":
			return back * 26.0 * exp(-at * 9.0) * cos(at * 30.0)
	return Vector2.ZERO

## The bones of a neck from `root` (beyond the edge) to `tip` (the back of the
## head), `n` + 1 joints along a quadratic curve through `bend`. A wave runs from
## the body to the head (amplitude `wave` px, `wave_len` waves over the neck,
## `wave_speed` waves/s at time `t`), pinned at both ends; `recoil` px pushes the
## head end back along `push` (a blow), fading toward the body. Pure.
static func neck_bones(root: Vector2, bend: Vector2, tip: Vector2, n: int, t: float, wave: float, wave_len: float,
		wave_speed: float, recoil: float = 0.0, push: Vector2 = Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	var m := maxi(n, 1)
	for i in m + 1:
		var s := float(i) / float(m)
		var q := root.lerp(bend, s).lerp(bend.lerp(tip, s), s)
		var d := (bend.lerp(tip, s) - root.lerp(bend, s)).normalized()
		var nrm := Vector2(-d.y, d.x)
		var pin := 4.0 * s * (1.0 - s)
		q += nrm * sin(TAU * (s * wave_len - t * wave_speed)) * wave * pin
		q += push * recoil * s * s * (1.0 - s) * 4.0
		out.append(q)
	return out

## Thickness of the neck at joint `s` (0 body .. 1 head): `taper` x at the body,
## 1 along the thin of the throat, widening to `flare` x over the last
## `flare_len` into the head's own cut, breathing by `breath` at `breath_speed`
## rad/s, still at the head so the join holds. Pure.
static func neck_thick(s: float, taper: float, t: float, breath: float, breath_speed: float, flare: float = 1.0,
		flare_len: float = 0.2) -> float:
	var k := clampf(s, 0.0, 1.0)
	# the throat widens over the last flare_len into the head's own cut (flare x)
	var f := lerpf(1.0, flare, smoothstep(1.0 - flare_len, 1.0, k)) if flare_len > 0.0 else 1.0
	return lerpf(taper, 1.0, k) * f * (1.0 + breath * (1.0 - k) * sin(t * breath_speed - k * 2.0))

## The back (top) and belly (bottom) edges of a neck through `bones`: each
## joint pushed half its thickness (neck_thick of `h` px) to either side, the
## back always on the upper side whichever way the bones run. [top, bottom]. Pure.
static func neck_edges(bones: PackedVector2Array, h: float, taper: float, t: float, breath: float,
		breath_speed: float, flare: float = 1.0, flare_len: float = 0.2) -> Array[PackedVector2Array]:
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	var n := bones.size()
	for i in n:
		var d := bones[mini(i + 1, n - 1)] - bones[maxi(i - 1, 0)]
		var up := Vector2(d.y, -d.x).normalized()
		if up.y > 0.0 or (absf(up.y) < 0.2 and up.x > 0.0):
			up = -up
		var s := float(i) / float(maxi(n - 1, 1))
		var half := h * neck_thick(s, taper, t, breath, breath_speed, flare, flare_len) * 0.5
		top.append(bones[i] + up * half)
		bot.append(bones[i] - up * half)
	return [top, bot]

## The cut end of the neck on the frame a BossSheets.draw(form, anim, time,
## feet, face, 1.0, _, rot) call shows: [world centre, unit vector from the cut
## into the head, world height]. Height 0 when the sheets carry no "stub" row.
static func neck_stub(sh: BossSheets, form: String, anim_name: String, time: float, feet: Vector2, face: int,
		rot: float) -> Array:
	var c := cell_point(sh, form, anim_name, time, feet, face, rot, "stub")
	return [c[0], Vector2(face, 0).rotated(rot), float(c[2]) * float(c[1])]

## The world place of a marked point of the frame BossSheets.draw(form, anim,
## time, feet, face, 1.0, _, rot) shows: the anim row's `key` list ([x, y, ...]
## in cell px per frame, from boss_redraw.py). [world point, cell-to-world
## scale, the third value of the mark or 0]; scale 0 when the row has no marks.
static func cell_point(sh: BossSheets, form: String, anim_name: String, time: float, feet: Vector2, face: int,
		rot: float, key: String) -> Array:
	var f: Dictionary = (sh.meta.get("forms", {}) as Dictionary).get(form, {})
	var row := sh.anim_row(form, anim_name)
	var marks: Array = row.get(key, [])
	var t2 := sh.tex(form, anim_name)
	if marks.is_empty() or t2 == null:
		return [feet, 0.0, 0.0]
	var n := maxi(int(row.get("frames", 1)), 1)
	var fi := clampi(BossSheets.frame_at(time, n, float(row.get("fps", 8)), bool(row.get("loop", true))), 0, marks.size() - 1)
	var fw := float(t2.get_width()) / n
	var fh := float(t2.get_height())
	var sc := float(f.get("h", fh)) / maxf(float(f.get("cell_h", fh)), 1.0)
	var foot := float(f.get("foot", 0.95))
	var c: Array = marks[fi]
	var local := Vector2((float(c[0]) - fw * 0.5) * sc * face, (float(c[1]) - fh * foot) * sc)
	return [feet + local.rotated(rot), sc, float(c[2]) if c.size() > 2 else 0.0]

## Tile coordinate of each joint: the length along the bones from the head end
## (u 0 at the cut, so the join shows the tile as cut) over `tile_w`. Pure.
static func neck_u(bones: PackedVector2Array, tile_w: float) -> PackedFloat32Array:
	var n := bones.size()
	var out := PackedFloat32Array()
	out.resize(n)
	var acc := 0.0
	for j in n:
		var i := n - 1 - j
		if i < n - 1:
			acc += bones[i].distance_to(bones[i + 1])
		out[i] = acc / maxf(tile_w, 0.001)
	return out

var _neck_tex: Dictionary = {}
## The join of the last neck drawn: {c, into, h, tex, w}, for _draw_collar.
var _collar: Dictionary = {}

## A short piece of neck over the line where the head's art was cut, opaque on
## the line and fading to either side, so the head reads as growing from it.
func _draw_collar() -> void:
	if _collar.is_empty() or float(_collar.w) <= 0.0:
		_collar = {}
		return
	var c: Vector2 = _collar.c
	var into: Vector2 = _collar.into
	var h := float(_collar.h)
	var w := h * float(_collar.w)
	var up := Vector2(into.y, -into.x)
	if up.y > 0.0 or (absf(up.y) < 0.2 and up.x > 0.0):
		up = -up
	var tex: Texture2D = _collar.tex
	var clear := Color(1, 1, 1, 0)
	# the slice of the tile as wide as the collar at the tile's own proportions,
	# so the scales across the cut are not squeezed
	var du := w * float(tex.get_height()) / maxf(h * float(tex.get_width()), 1.0)
	for k: float in [-1.0, 1.0]:
		var a := c + into * w * k
		var pts := PackedVector2Array([a + up * h * 0.5, c + up * h * 0.5, c - up * h * 0.5, a - up * h * 0.5])
		var u := 0.5 + du * k
		_fx.draw_primitive(pts, PackedColorArray([clear, Color.WHITE, Color.WHITE, clear]),
			PackedVector2Array([Vector2(u, 0.0), Vector2(0.5, 0.0), Vector2(0.5, 1.0), Vector2(u, 1.0)]), tex)
	_collar = {}

## The scaled neck of head `hd`: bones from `root` to the back of the head at
## `p`, each bone a slice of the neck tile turned along it, back up, belly down.
## Tuning: sheets.json "neck". False when the tile is missing.
func _draw_neck(hd: Dictionary, root: Vector2, p: Vector2, side: int, look: int) -> bool:
	var form := "head%d" % look
	var fm: Dictionary = (_sheets.meta.get("forms", {}) as Dictionary).get(form, {})
	var tp := String(fm.get("neck_tex", ""))
	if tp == "":
		return false
	if not _neck_tex.has(tp):
		_neck_tex[tp] = load(ART_ROOT + tp) as Texture2D if ResourceLoader.exists(ART_ROOT + tp) else null
	var tex: Texture2D = _neck_tex[tp]
	if tex == null:
		return false
	var nk: Dictionary = _sheets.meta.get("neck", {})
	# where this frame's own cut of the neck is: the neck ends just inside it
	var st := neck_stub(_sheets, form, _sheets.fallback(form, anim_for(String(hd.st))), float(hd.get("at", 0.0)), p,
		-side if side != 0 else 1, PI * 0.5 if side == 0 else 0.0)
	var stub_p: Vector2 = st[0]
	var into: Vector2 = st[1]
	var stub_h: float = st[2]
	if stub_h <= 1.0:
		return false
	var tip := stub_p + into * stub_h * float(nk.get("tuck", 0.3))
	_collar = { "c": stub_p, "into": into, "h": stub_h * float(nk.get("flare", 0.9)), "tex": tex, "w": float(nk.get("collar", 0.3)) }
	var reach := clampf(absf(root.x - tip.x) * 0.55, 160.0, 640.0) if side != 0 else clampf(absf(root.y - tip.y) * 0.5, 120.0, 500.0)
	var bend := tip - into * reach + (Vector2(0.0, -40.0) if side != 0 else Vector2.ZERO)
	var hurt_k := clampf(float(hd.hurt_t) / 0.2, 0.0, 1.0)
	var push := -into
	var n := int(nk.get("bones", 16))
	var tt := anim + float(look) * 0.7
	var bones := neck_bones(root, bend, tip, n, tt, float(nk.get("wave", 26.0)), float(nk.get("wave_len", 1.15)),
		float(nk.get("wave_speed", 0.55)), float(nk.get("recoil", 70.0)) * hurt_k, push)
	# the neck is thinner than the head's own cut and thickens toward the body
	# (sheets.json neck.thick at the head, x taper at the root), so the scales
	# shrink with it and the head reads as the bigger mass
	var base_h := stub_h * float(nk.get("thick", 1.0))
	var mod := Color(1, 1, 1) if hurt_k <= 0.0 else Color(1.5, 1.5, 1.5)
	var flare := float(nk.get("flare", 0.9)) / maxf(float(nk.get("thick", 1.0)), 0.05)
	var edges := neck_edges(bones, base_h, float(nk.get("taper", 1.35)), anim, float(nk.get("breath", 0.05)),
		float(nk.get("breath_speed", 1.7)), flare, float(nk.get("flare_len", 0.2)))
	var top: PackedVector2Array = edges[0]
	var bot: PackedVector2Array = edges[1]
	# the tile repeats along the neck at its own proportions (one tile = its
	# width at the cut's scale), so the scales are not stretched; the painted
	# tiles are seamless (period 96 px), so they repeat straight, not mirrored
	if _fx.texture_repeat != CanvasItem.TEXTURE_REPEAT_ENABLED:
		_fx.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var tile_w := maxf(float(tex.get_width()) * base_h / maxf(float(tex.get_height()), 1.0), 1.0)
	var u := neck_u(bones, tile_w)
	for i in n:
		_fx.draw_primitive(PackedVector2Array([top[i], top[i + 1], bot[i + 1], bot[i]]), PackedColorArray([mod, mod, mod, mod]),
			PackedVector2Array([Vector2(u[i], 0.0), Vector2(u[i + 1], 0.0), Vector2(u[i + 1], 1.0), Vector2(u[i], 1.0)]), tex)
	_draw_crest(fm, nk, top, bot, bones, mod)
	return true

## The painted spines (sheets.json forms.head<n>.crest_tex, seamless along X)
## along the back edge `top` of a neck whose belly edge is `bot`: neck.crest of
## the neck's height tall there, neck.crest_sink of them sunk into it.
func _draw_crest(fm: Dictionary, nk: Dictionary, top: PackedVector2Array, bot: PackedVector2Array, bones: PackedVector2Array, mod: Color) -> void:
	var cp := String(fm.get("crest_tex", ""))
	if cp == "":
		return
	if not _neck_tex.has(cp):
		_neck_tex[cp] = load(ART_ROOT + cp) as Texture2D if ResourceLoader.exists(ART_ROOT + cp) else null
	var ct: Texture2D = _neck_tex[cp]
	if ct == null:
		return
	var k := float(nk.get("crest", 0.42))
	var sink := float(nk.get("crest_sink", 0.3))
	var n := top.size()
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	outer.resize(n)
	inner.resize(n)
	var h0 := 0.0
	for i in n:
		var across := top[i] - bot[i]
		var h := across.length() * k
		var up := across / maxf(across.length(), 0.001)
		outer[i] = top[i] + up * h * (1.0 - sink)
		inner[i] = top[i] - up * h * sink
		h0 = maxf(h0, h)
	var cw := maxf(float(ct.get_width()) * h0 / maxf(float(ct.get_height()), 1.0), 1.0)
	var u := neck_u(bones, cw)
	for i in n - 1:
		_fx.draw_primitive(PackedVector2Array([outer[i], outer[i + 1], inner[i + 1], inner[i]]), PackedColorArray([mod, mod, mod, mod]),
			PackedVector2Array([Vector2(u[i], 0.0), Vector2(u[i + 1], 0.0), Vector2(u[i + 1], 1.0), Vector2(u[i], 1.0)]), ct)

static func _skin(look: int) -> Color:
	match look:
		2:
			return Color("#5d5a3a")
		3:
			return Color("#4a2a20")
	return Color("#3f5a2e")

## Comic head in code (thick dark outline, flat fill): snout toward `dir`.
func _draw_code_head(hd: Dictionary, p: Vector2, side: int, look: int, col: Color) -> void:
	var hw := stat("head_w")
	var hh := stat("head_h")
	var open := 0.0
	match String(hd.st):
		"bite_w", "slam_w", "breath_w":
			open = 0.35
		"bite", "slam", "breath":
			open = 1.0
		"down", "dead":
			open = 0.1
	var rot := PI * 0.5 if side == 0 else 0.0
	var fx := -1.0 if side >= 0 else 1.0
	if side == 0:
		fx = -1.0
	_fx.draw_set_transform(p, rot, Vector2(fx, 1.0))
	var line := Color(0.02, 0.02, 0.04)
	var hurt_c := Color(1.0, 0.85, 0.8) if float(hd.hurt_t) > 0.0 else col
	var jaw_a := 0.42 * open
	# skull + upper jaw (snout to +x)
	var top := PackedVector2Array([Vector2(-hw * 0.5, -hh * 0.15), Vector2(-hw * 0.35, -hh * 0.5), Vector2(0, -hh * 0.52),
		Vector2(hw * 0.32, -hh * 0.3), Vector2(hw * 0.55, -hh * 0.12), Vector2(hw * 0.55, hh * 0.02), Vector2(-hw * 0.5, hh * 0.12)])
	var jaw := PackedVector2Array([Vector2(-hw * 0.4, hh * 0.08), Vector2(hw * 0.5, hh * 0.04), Vector2(hw * 0.45, hh * 0.22), Vector2(-hw * 0.3, hh * 0.38)])
	var jt := Transform2D(jaw_a, Vector2(-hw * 0.3, hh * 0.1))
	var jaw2 := PackedVector2Array()
	for q in jaw:
		jaw2.append(jt * (q - Vector2(-hw * 0.3, hh * 0.1)))
	# mouth inside
	if open > 0.2:
		var inside := PackedVector2Array([Vector2(-hw * 0.3, hh * 0.06), Vector2(hw * 0.5, hh * 0.02), jaw2[1], jaw2[0]])
		PaintFx.colored_polygon(_fx, inside, Color(1.0, 0.45, 0.12) if hd.st in ["breath_w", "breath"] else Color(0.45, 0.06, 0.06))
	for poly: PackedVector2Array in [jaw2, top]:
		PaintFx.colored_polygon(_fx, poly, hurt_c.darkened(0.15) if poly == jaw2 else hurt_c)
		var outl := poly.duplicate()
		outl.append(poly[0])
		PaintFx.polyline(_fx, outl, line, 7.0, true)
	# teeth
	for i in 5:
		var tx := hw * (0.48 - i * 0.12)
		PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(tx, hh * 0.02), Vector2(tx - 10, hh * 0.02), Vector2(tx - 5, hh * 0.14)]), Color("#efe6cf"))
	# brow crest, horns (look 2+), cracks (look 3)
	PaintFx.polyline(_fx, PackedVector2Array([Vector2(-hw * 0.3, -hh * 0.46), Vector2(-hw * 0.5, -hh * 0.75), Vector2(-hw * 0.12, -hh * 0.5)]), line, 6.0)
	if look >= 2:
		for hx in [-0.32, -0.12]:
			var b := Vector2(hw * hx, -hh * 0.45)
			var horn := PackedVector2Array([b, b + Vector2(-hw * 0.28, -hh * 0.55), b + Vector2(hw * 0.08, -hh * 0.05)])
			PaintFx.colored_polygon(_fx, horn, Color("#d9cfb0"))
			horn.append(b)
			PaintFx.polyline(_fx, horn, line, 5.0)
		PaintFx.rect(_fx, Rect2(-hw * 0.2, -hh * 0.42, hw * 0.3, hh * 0.18), Color("#c9bf9f"))
	if look >= 3:
		for i in 4:
			var cx := -hw * 0.35 + i * hw * 0.2
			PaintFx.polyline(_fx, PackedVector2Array([Vector2(cx, -hh * 0.4), Vector2(cx + 14, -hh * 0.2), Vector2(cx - 4, 0)]), Color(1.0, 0.55 + 0.2 * sin(anim * 6.0 + i), 0.1), 5.0)
	# eye and nostril
	var eye := Color(String(stats.get("rage_eye" if look >= 2 else "eye", "#ffb03a")))
	var ep := Vector2(hw * 0.05, -hh * 0.26)
	if hd.st in ["down", "dead"]:
		PaintFx.line(_fx, ep - Vector2(18, 0), ep + Vector2(18, 0), line, 6.0)
	else:
		PaintFx.circle(_fx, ep, 20.0, line)
		PaintFx.circle(_fx, ep, 15.0, eye)
		PaintFx.rect(_fx, Rect2(ep.x - 3, ep.y - 12, 6, 24), line)
	PaintFx.circle(_fx, Vector2(hw * 0.46, -hh * 0.13), 6.0, line)
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if hd.st == "down":
		# open-to-blows sign: pulsing ring on the lying head
		var pk := 0.6 + 0.4 * sin(anim * 8.0)
		PaintFx.arc(_fx, p, hw * 0.55, 0.0, TAU, 40, Color(1.0, 0.95, 0.5, 0.5 * pk), 5.0)

## The bubble points at the living head nearest the middle of the view (the
## body is beyond the frame; a head off screen would push it to the edge).
func bubble_anchor() -> Vector2:
	var mid := view_rect().get_center().x
	var best: Variant = null
	for hd: Dictionary in heads:
		if String(hd.get("st", "")) == "dead":
			continue
		var p := hd.p as Vector2
		if best == null or absf(p.x - mid) < absf((best as Vector2).x - mid):
			best = p
	if best == null:
		return super()
	return (best as Vector2) + Vector2(0, -stat("head_h") * 0.6)

## The bar, name and line are the screen BossBar (UX-5); only the Навь ring here.
func _draw_ui() -> void:
	_draw_stage_ring(_ui)

## What the fight shows now, for the boss check's screenshots: "warn" while an
## off-screen telegraph shows, "open" while a head lies, "" otherwise.
func check_moment() -> String:
	if in_stage():
		return stage_moment()
	for hd in heads:
		if String(hd.st) in ["bite_w", "slam_w", "breath_w"] and float(hd.t) < 0.45:
			return "warn"
	for hz: Dictionary in hazards:
		if float(hz.t) > 0.0 and float(hz.t) < float(hz.warn):
			return "warn"
	for hd in heads:
		if hd.st == "breath":
			return "attack"
	return "open" if not down_head().is_empty() else ""

# ---------------- Навья стадия «Отрастающие головы» (navi-turns.md §3.6) ----------------
# All three heads fight. A head that lies on the bridge stays down
# regrow.down_time s; if no blow lands on it in that time it rises whole and
# heals regrow.hp_heal of the max hp (never back over the stage mark).
# - Перекрёсток трёх: edge stripes left (low: jump), right (high: stay), top
#   (shadow: step off) in that order, `gap` s apart; then the cross (one head
#   burns the floor, the other bites high).
# - Огненная река: the tail bursts up under the hero (jump), then `fireballs`
#   fall one after another, each aimed where he stands when its shadow shows
#   (keep moving: weave).
# - Мост качается: the two side heads rise and slam the bridge at its edges,
#   the bridge rocks: he is pushed toward the nearer edge for push_time s
#   (roll against it), then the top head bites down on his shadow.

## The step of Мост качается: "slam" (side heads coming down), "push", "top".
var nv_step: String = ""
var nv_push_dir: int = 1
var nv_t: float = 0.0
## Heads that regrew this fight (log and the check).
var regrows: int = 0

## Push of the rocking bridge: toward the nearer view edge. Pure.
static func push_dir(hx: float, view: Rect2) -> int:
	return 1 if hx >= view.get_center().x else -1

## Fireball xs of Огненная река are the hero's x when each shadow shows: the
## i-th one starts its shadow `start + i·gap` s into the move. Pure.
static func river_t(start: float, gap: float, i: int) -> float:
	return start + gap * i

func navi_plugged() -> bool:
	return true

## A head's damage multiplier: the stage move's (dmgk >= 0) or the row's `key`.
func _head_k(hd: Dictionary, key: String) -> float:
	var k := float(hd.get("dmgk", -1.0))
	return k if k >= 0.0 else stat(key)

## A head that lay its time unstruck rises whole: hp back (NaviStage.heal_capped).
func _regrow(hd: Dictionary) -> void:
	var rg: Dictionary = stage_row.get("regrow", {})
	hp = NaviStage.heal_capped(hp, max_hp, float(rg.get("hp_heal", 0.02)), stage_mark(stage_i))
	hd.regrow_t = 0.9
	regrows += 1
	attack_log.append("regrow")

func _stage_ready() -> bool:
	return heads_free()

func _stage_walk(_dx: float) -> void:
	vel.x = 0.0

func _on_stage_enter(_k: int) -> void:
	combo.clear()
	nv_step = ""
	for hd in heads:
		hd.look = 3
		hd.dmgk = -1.0
		if hd.st != "rest":
			_head_to(hd, "back")
	for s in sides_for(3):
		if _head(s).is_empty():
			heads.append(_new_head(s, 3))

func _stage_fire(id: String, hp_pos: Vector2) -> void:
	var v := view_rect()
	match id:
		"gor_n_triple_cross":
			var gap := nvv("gap", 0.8)
			var k := nvv("dmg", 1.0)
			combo.append({ "t": 0.0, "side": -1, "attack": "bite", "low": true, "dmgk": k })
			combo.append({ "t": gap, "side": 1, "attack": "bite", "low": false, "dmgk": k })
			combo.append({ "t": gap * 2.0, "side": 0, "attack": "slam", "low": true, "dmgk": k })
			nv_step = String(stage_move.get("then", "cross"))
			st = "nv_triple"
			t = 20.0
		"gor_n_fire_river":
			var tw := windup(stat("tail_warn"), fast(), stat("min_windup"))
			var x := clampf(hp_pos.x, v.position.x + 80.0, v.end.x - 80.0)
			for i in int(nvv("tail", 1)):
				hazards.append({ "kind": "tail", "x": x, "t": -i * (tw + stat("tail_act")), "warn": tw, "hit": false, "dmgk": nvv("dmg_tail", 1.0) })
			var n := int(nvv("fireballs", 9))
			var rw := windup(stat("rain_warn"), fast(), stat("offscreen_warn"))
			var start := tw + stat("tail_act")
			for i in n:
				hazards.append({ "kind": "rain", "x": x, "t": -river_t(start, nvv("fire_gap", 0.2), i), "warn": rw, "hit": false,
					"dmgk": nvv("dmg_fire", 0.8), "track": bool(stage_move.get("track", true)) })
			st = "nv_river"
			t = river_t(start, nvv("fire_gap", 0.2), n) + rw + 0.5
		"gor_n_bridge_slam":
			var inset := nvv("edge_in", 200.0)
			for s: int in [-1, 1]:
				var hd := _head(s)
				if hd.is_empty():
					continue
				_start(hd, "slam", true, nvv("dmg_slam", 1.3))
				hd.tx = v.position.x + inset if s < 0 else v.end.x - inset
			nv_step = "slam"
			st = "nv_bridge"
			t = 20.0
		_:
			_rest(0.0)

func _stage_tick(dt: float, hp_pos: Vector2) -> void:
	vel = Vector2.ZERO
	match st:
		"nv_triple":
			if combo.is_empty() and not _heads_striking():
				if nv_step == "cross":
					nv_step = ""
					var l := _head(-1)
					var r := _head(1)
					var burn := r if rng.randf() < 0.5 else l
					var bite := l if burn == r else r
					# the cross waits for its heads to be up again (they lie after the triple)
					if burn.st in ["rest", "back", "rise"] and bite.st in ["rest", "back", "rise"]:
						attack_log.append("cross")
						_start(burn, "breath", true, nvv("dmg", 1.0))
						_start(bite, "bite", false, nvv("dmg", 1.0))
					else:
						nv_step = "cross"
				else:
					_rest(0.0)
			if t <= 0.0:
				_rest(0.0)
		"nv_river":
			if t <= 0.0:
				_rest(0.0)
		"nv_bridge":
			var v := view_rect()
			match nv_step:
				"slam":
					var l2 := _head(-1)
					var r2 := _head(1)
					if (l2.is_empty() or l2.st != "slam_w" and l2.st != "slam") and (r2.is_empty() or r2.st != "slam_w" and r2.st != "slam"):
						nv_step = "push"
						nv_t = nvv("push_time", 0.6)
						nv_push_dir = push_dir(hp_pos.x, v)
						if world:
							world.add_shake(stat("slam_shake"))
				"push":
					nv_t -= dt
					var p := hero()
					if p and not p.dead:
						# toward the lying head at that edge, never under it (he stays in view)
						var stop := nvv("edge_in", 200.0) + stat("head_w") * 0.62
						p.position.x = clampf(p.position.x + nv_push_dir * nvv("push", 260.0) * dt, minf(p.position.x, v.position.x + stop), maxf(p.position.x, v.end.x - stop))
					if nv_t <= 0.0:
						nv_step = "top"
						var top := _head(0)
						if not top.is_empty():
							if top.st not in ["rest", "back", "rise"]:
								_head_to(top, "back")
							_start(top, "slam", true, nvv("dmg_bite", 1.2))
				"top":
					if not _heads_striking():
						nv_step = ""
						_rest(0.0)
			if t <= 0.0:
				_rest(0.0)
		_:
			_rest(0.0)

## True while a head is in a blow or its telegraph.
func _heads_striking() -> bool:
	for hd in heads:
		if String(hd.st) in ["bite_w", "bite", "breath_w", "breath", "slam_w", "slam"]:
			return true
	return false

func _stage_hazards(dt: float, hp_pos: Vector2) -> void:
	# Огненная река: each fireball aims at the hero until its shadow shows
	var v := view_rect()
	for hz: Dictionary in hazards:
		if bool(hz.get("track", false)) and float(hz.t) + dt < 0.0:
			hz.x = clampf(hp_pos.x, v.position.x + 60.0, v.end.x - 60.0)
	for hd in heads:
		hd.regrow_t = maxf(float(hd.get("regrow_t", 0.0)) - dt, 0.0)
	_tick_hazards(dt, hp_pos)

## The Навь aura on the heads (the body is beyond the frame) and the stage fx.
func _draw_navi_fx() -> void:
	if stage_i <= 0:
		return
	var glow: Color = stage_look.get("glow", Color.WHITE)
	if not dead:
		for hd in heads:
			var p: Vector2 = hd.p
			for i in 5:
				var ph := fmod(anim * 0.8 + float(i) / 5.0 + float(hd.side) * 0.3, 1.0)
				var at := p + Vector2((float(i) / 4.0 - 0.5) * stat("head_w") * 0.8, -ph * stat("head_h") * 0.9)
				var r := (1.0 - ph) * 10.0 + 3.0
				PaintFx.circle(_nfx, at, r + 3.0, Color(0.02, 0.02, 0.05, 0.5 * (1.0 - ph)))
				PaintFx.circle(_nfx, at, r, Color(glow, 0.75 * (1.0 - ph) * navi_k))
	_draw_stage_fx(_nfx)

func _draw_stage_fx(c: CanvasItem) -> void:
	if dead:
		return
	var v := view_rect()
	var g := ground()
	var ink := Color(0.02, 0.02, 0.04, 0.9)
	var id := String(stage_move.get("id", ""))
	var font := UiFont.get_font()
	# a lying head's regrow timer, and the green burst of a head that regrew
	for hd in heads:
		var p: Vector2 = hd.p
		if hd.st == "down" and not bool(hd.get("struck", true)):
			var down_t := float((stage_row.get("regrow", {}) as Dictionary).get("down_time", 3.0))
			var k := clampf(float(hd.t) / maxf(down_t, 0.1), 0.0, 1.0)
			PaintFx.arc(c, p + Vector2(0, -stat("head_h") * 0.6), 22.0, -PI * 0.5, -PI * 0.5 + TAU * k, 24, Color("#7dff6a"), 5.0)
		if float(hd.get("regrow_t", 0.0)) > 0.0:
			var kr := float(hd.regrow_t) / 0.9
			PaintFx.arc(c, p, stat("head_w") * (0.4 + 0.5 * (1.0 - kr)), 0.0, TAU, 40, Color(0.5, 1.0, 0.4, kr), 8.0)
		var heal_k := float((stage_row.get("regrow", {}) as Dictionary).get("hp_heal", 0.02))
		if float(hd.get("regrow_t", 0.0)) > 0.0 and heal_k > 0.0:
			c.draw_string_outline(font, p + Vector2(-60, -stat("head_h") * 0.7), "+%d%%" % roundi(100.0 * float((stage_row.get("regrow", {}) as Dictionary).get("hp_heal", 0.02))), HORIZONTAL_ALIGNMENT_CENTER, 120, UiFont.px(20), 5, ink)
			c.draw_string(font, p + Vector2(-60, -stat("head_h") * 0.7), "+%d%%" % roundi(100.0 * float((stage_row.get("regrow", {}) as Dictionary).get("hp_heal", 0.02))), HORIZONTAL_ALIGNMENT_CENTER, 120, UiFont.px(20), Color("#9dff8a"))
	if st != "nv_w":
		if st == "nv_bridge" and nv_step == "push":
			var th := Color(1.0, 0.85, 0.4)
			var hp2 := hero_pos()
			for i in 3:
				var ax := hp2.x + nv_push_dir * (30.0 + i * 40.0 + fposmod(anim * 300.0, 40.0))
				PaintFx.colored_polygon(c, PackedVector2Array([Vector2(ax, g - 50), Vector2(ax + nv_push_dir * 26.0, g - 34), Vector2(ax, g - 18)]), th)
		return
	var th2 := threat_col(t)
	match id:
		"gor_n_triple_cross":
			# the order of the stripes: 1 left low, 2 right high, 3 top
			var marks := [[Vector2(v.position.x + 40.0, bite_y(g, true, stat("bite_low_y"), stat("bite_high_y"))), "1"],
				[Vector2(v.end.x - 40.0, bite_y(g, false, stat("bite_low_y"), stat("bite_high_y"))), "2"],
				[Vector2(clampf(hero_pos().x, v.position.x + 120.0, v.end.x - 120.0), v.position.y + 60.0), "3"]]
			for m: Array in marks:
				var at: Vector2 = m[0]
				PaintFx.circle(c, at, 24.0, ink)
				PaintFx.circle(c, at, 20.0, Color(th2, 0.85))
				c.draw_string(font, at + Vector2(-20, 8), String(m[1]), HORIZONTAL_ALIGNMENT_CENTER, 40, UiFont.px(24), Color(0.05, 0.02, 0.0))
		"gor_n_fire_river":
			# glow under the bridge, sparks above
			PaintFx.rect(c, Rect2(v.position.x, g - 18.0, v.size.x, 22.0), Color(1.0, 0.45, 0.1, 0.35 + 0.25 * sin(anim * 9.0)))
			for i in 18:
				var sx := v.position.x + fposmod(i * 97.0 + anim * 40.0, v.size.x)
				var sy := v.position.y + 30.0 + fposmod(i * 37.0 + anim * 80.0, 160.0)
				PaintFx.circle(c, Vector2(sx, sy), 4.0, Color(1.0, 0.7, 0.2, 0.8))
			var hx := clampf(hero_pos().x, v.position.x + 80.0, v.end.x - 80.0)
			PaintFx.rect(c, Rect2(hx - stat("tail_w") / 2.0, g - 8.0, stat("tail_w"), 10.0), Color(th2, 0.6))
		"gor_n_bridge_slam":
			# two heads rise at both edges: glowing columns where they will come down
			for s: int in [-1, 1]:
				var x := v.position.x + nvv("edge_in", 200.0) if s < 0 else v.end.x - nvv("edge_in", 200.0)
				var r := Rect2(x - stat("head_w") * 0.3, v.position.y, stat("head_w") * 0.6, g - v.position.y)
				PaintFx.rect(c, r, Color(th2, 0.12))
				PaintFx.rect(c, r, th2, false, 3.0)
