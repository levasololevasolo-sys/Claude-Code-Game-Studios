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
class_name GorynychBoss
extends LairBoss

## Head art (whole-frame sheets, master style) when present:
## res://assets/art/sprites/bosses_giant/gorynych/head<look>_<anim>.png, listed
## in giant.json; code shapes otherwise.
const ART_ROOT: String = "res://assets/art/sprites/bosses_giant/gorynych/"

## The heads: {side (-1 left, 1 right, 0 top), st, t, p (centre), from, look,
## y (bite height), hit (blow already landed), tx (slam/bite target x), hurt_t}.
var heads: Array[Dictionary] = []
## Pending combo steps (triple): {t, head, attack, low}.
var combo: Array[Dictionary] = []
## Heads whose state changed this tick (debug / the boss check).
var head_log: Array[String] = []
var _art: Dictionary = {}
var _art_tried: bool = false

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
	if not dead and down_head().is_empty() and hit.kind != Hit.Kind.TICK:
		return 0.0
	var d := super(hit)
	var hd := down_head()
	if not hd.is_empty():
		hd.hurt_t = 0.2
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
	hd.hit = false
	head_log.append("%d:%s" % [int(hd.side), s])

## All heads at rest (the boss may pick the next attack).
func heads_free() -> bool:
	for hd in heads:
		if hd.st != "rest":
			return false
	return combo.is_empty()

## Starts `attack` on head `hd` (bite, breath, slam).
func _start(hd: Dictionary, attack: String, low: bool = true) -> void:
	var v := view_rect()
	match attack:
		"bite":
			hd.y = bite_y(ground(), low, stat("bite_low_y"), stat("bite_high_y"))
			if int(hd.side) == 0:
				_start(hd, "slam")
				return
			_head_to(hd, "bite_w", windup(stat("bite_warn"), fast(), stat("offscreen_warn")))
		"breath":
			if int(hd.side) == 0:
				_start(hd, "slam")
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
					hurt_hero(dmg * stat("bite_dmg_mult"), Hit.Kind.PROJECTILE)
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
					hurt_hero(dmg * stat("breath_dmg_mult"), Hit.Kind.PROJECTILE)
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
					hurt_hero(dmg * stat("slam_dmg_mult"), Hit.Kind.PROJECTILE)
				if absf((hd.p as Vector2).y - ly) < 1.0:
					if world:
						world.add_shake(stat("slam_shake"))
					_lie(hd)
			"down":
				hd.p = Vector2(p.x, move_toward(p.y, g - stat("head_h") * 0.35, 1200.0 * dt))
				hd.t = float(hd.t) - dt
				if hd.t <= 0.0:
					_head_to(hd, "back")
			"back":
				hd.p = p.move_toward(_rest_of(hd), stat("head_return_speed") * dt)
				if (hd.p as Vector2).distance_to(_rest_of(hd)) < 6.0:
					_head_to(hd, "rest")

## The head falls onto the bridge: open to blows for `time` s (bite_open).
func _lie(hd: Dictionary, time: float = -1.0) -> void:
	_head_to(hd, "down", (stat("bite_open") if time < 0.0 else time))
	if world:
		world.add_shake(stat("lie_shake"))

# ---------------- the cycle ----------------

func think(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	line_t -= dt
	vel = Vector2.ZERO
	_tick_heads(dt, hp_pos)
	_tick_combo(dt)
	match st:
		"idle":
			if t <= 0.0 and heads_free():
				if not summon_queue.is_empty():
					_summon(summon_queue.pop_front())
					_rest(0.0)
				else:
					_pick(hp_pos)
		"roar":
			if t <= 0.0:
				_rest(0.0)
	_tick_hazards(dt, hp_pos)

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
			_start(hd, String(c.attack), bool(c.low))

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
					hurt_hero(dmg * stat("tail_dmg_mult"), Hit.Kind.PROJECTILE)
				if absf(float(hz.t) - warn) < dt and world:
					world.add_shake(10.0)
			"rain":
				if not hz.hit and hz.t > warn and hz.t < warn + 0.15 \
						and absf(hp_pos.x - float(hz.x)) < stat("rain_r") + Player.W / 2.0 and hp_pos.y > g - stat("rain_r") * 2.0 and _hero_open():
					hz.hit = true
					hurt_hero(dmg * stat("rain_dmg_mult"), Hit.Kind.PROJECTILE)
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool:
		var end := float(hz.warn) + (stat("tail_act") if hz.kind == "tail" else 0.45)
		return float(hz.t) < end))

# ---------------- light and drawing ----------------

func light_spots() -> Array[Vector4]:
	var out: Array[Vector4] = []
	var g := ground()
	for hd in heads:
		var p: Vector2 = hd.p
		out.append(Vector4(p.x, p.y, stat("head_glow_r"), 0.55))
		if String(hd.st) in ["breath_w", "breath", "bite_w"]:
			out.append(Vector4(p.x + float(hd.dir) * stat("head_w") * 0.4, p.y, 140.0, 0.9))
		if hd.st == "breath":
			var span := breath_span(edge_of(view_rect(), int(hd.side)), -int(hd.side), stat("breath_sweep"), float(hd.k))
			out.append(Vector4((span.x + span.y) / 2.0, g - 30.0, (span.y - span.x) / 2.0 + 60.0, 0.8))
	for hz: Dictionary in hazards:
		out.append(Vector4(float(hz.x), g - 30.0, 90.0, 0.8))
	return out

func _draw() -> void:
	pass

func _load_art() -> void:
	_art_tried = true
	var reg_path := ART_ROOT + "giant.json"
	if not FileAccess.file_exists(reg_path):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(reg_path))
	if not d is Dictionary:
		return
	_art = d
	for key: String in (_art.get("anims", {}) as Dictionary).keys():
		for look in [1, 2, 3]:
			var path := ART_ROOT + "head%d_%s.png" % [look, key]
			if ResourceLoader.exists(path):
				_art["tex_%d_%s" % [look, key]] = load(path)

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
	if not _art_tried:
		_load_art()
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
					_fx.draw_rect(Rect2(x - tw / 2.0, g - 10.0, tw, 14.0), Color(c, zone_fill(k)))
					for i in 4:
						var cx := x - tw / 2.0 + tw * (float(i) + 0.5) / 4.0
						_fx.draw_line(Vector2(cx, g), Vector2(cx + sin(i * 2.1) * 14.0, g - 18.0 * k), c, 4.0)
				else:
					var up := clampf((float(hz.t) - warn) / 0.12, 0.0, 1.0) * stat("tail_h")
					_spike(Vector2(x, g), tw * 0.55, up)
			"rain":
				if float(hz.t) < 0.0:
					continue
				var r := stat("rain_r")
				if float(hz.t) < warn:
					_fx.draw_circle(Vector2(x, g - 4.0), r * (0.4 + 0.6 * k), Color(c, zone_fill(k)))
					_fx.draw_arc(Vector2(x, g - 4.0), r, 0.0, TAU, 28, c, 4.0)
					# the falling ball, already in view for the last part of the warning
					var by := lerpf(v.position.y - 60.0, g - r, maxf(0.0, (k - 0.55) / 0.45))
					if k > 0.55:
						_fireball(Vector2(x, by), r * 0.8)
				else:
					_fx.draw_circle(Vector2(x, g - r * 0.6), r * 1.3, Color(1.0, 0.55, 0.15, 0.7))
	for hd in heads:
		_draw_head(hd, v, g, th)

func _spike(base: Vector2, hw: float, up: float) -> void:
	var pts := PackedVector2Array([base + Vector2(-hw, 0), base + Vector2(-hw * 0.3, -up * 0.6), base + Vector2(0, -up), base + Vector2(hw * 0.35, -up * 0.55), base + Vector2(hw, 0)])
	_fx.draw_colored_polygon(pts, Color("#2e3a22"))
	pts.append(pts[0])
	_fx.draw_polyline(pts, Color(0.02, 0.02, 0.03), 5.0)

func _fireball(p: Vector2, r: float) -> void:
	_fx.draw_circle(p, r * 1.6, Color(1.0, 0.45, 0.1, 0.35))
	_fx.draw_circle(p, r, Color(1.0, 0.6, 0.15))
	_fx.draw_circle(p, r * 0.55, Color(1.0, 0.92, 0.6))
	_fx.draw_arc(p, r, 0.0, TAU, 20, Color(0.1, 0.02, 0.0), 3.0)

## Neck anchor beyond the edge the head comes out of.
func _anchor(hd: Dictionary, v: Rect2, g: float) -> Vector2:
	match int(hd.side):
		-1:
			return Vector2(v.position.x - 300.0, g - stat("rest_h") + 60.0)
		1:
			return Vector2(v.end.x + 300.0, g - stat("rest_h") + 60.0)
	return Vector2((hd.p as Vector2).x * 0.5 + v.get_center().x * 0.5, v.position.y - 300.0)

func _draw_head(hd: Dictionary, v: Rect2, g: float, th: Color) -> void:
	var p: Vector2 = hd.p
	var side := int(hd.side)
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
		_fx.draw_rect(band, Color(c, zone_fill(k)))
		_fx.draw_rect(band, c, false, 4.0)
		for i in 3:
			var ax := ex - side * (40.0 + i * 56.0 + 20.0 * sin(anim * 8.0))
			_fx.draw_colored_polygon(PackedVector2Array([Vector2(ax, ey - 22), Vector2(ax - side * 34.0, ey), Vector2(ax, ey + 22)]), Color(c, 0.9))
	elif hd.st == "slam_w":
		var c2 := threat_col(float(hd.t))
		var k2 := 1.0 - clampf(float(hd.t) / maxf(stat("slam_warn"), 0.01), 0.0, 1.0)
		var tx := float(hd.tx)
		_fx.draw_set_transform(Vector2(tx, g - 6.0), 0.0, Vector2(1.0, 0.25))
		_fx.draw_circle(Vector2.ZERO, hw * 0.45 * (0.5 + 0.5 * k2), Color(c2, zone_fill(k2)))
		_fx.draw_arc(Vector2.ZERO, hw * 0.45, 0.0, TAU, 32, c2, 12.0)
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_fx.draw_line(Vector2(tx, v.position.y + 8.0), Vector2(tx, v.position.y + 60.0), c2, 6.0)
	elif hd.st == "breath_w" or hd.st == "breath":
		var ex2 := edge_of(v, side)
		var c3 := threat_col(float(hd.t)) if hd.st == "breath_w" else Color(1.0, 0.5, 0.12)
		var kk := float(hd.k) if hd.st == "breath" else 1.0
		var span := breath_span(ex2, -side, stat("breath_sweep"), kk)
		if hd.st == "breath_w":
			var zone := Rect2(span.x, g - stat("fire_h"), span.y - span.x, stat("fire_h"))
			_fx.draw_rect(zone, Color(c3, 0.18))
			_fx.draw_rect(zone, c3, false, 3.0)
	# 2) the neck: a thick outlined curve from beyond the edge to the head
	var a := _anchor(hd, v, g)
	var col := _skin(look)
	var neck := PackedVector2Array()
	var mid := (a + p) / 2.0 + Vector2(0, -120.0 if side != 0 else 0.0) + Vector2(60.0 * side, 0)
	for i in 13:
		var s := float(i) / 12.0
		neck.append(a.lerp(mid, s).lerp(mid.lerp(p - dirv * hw * 0.2, s), s))
	var nw := stat("neck_w")
	_fx.draw_polyline(neck, Color(0.02, 0.02, 0.04), nw + 12.0, true)
	_fx.draw_polyline(neck, col, nw, true)
	_fx.draw_polyline(neck, Color(col.lightened(0.25), 0.9), nw * 0.35, true)
	for i in range(1, 12):
		var q := neck[i]
		_fx.draw_arc(q, nw * 0.36, 0.0, PI, 6, Color(0.02, 0.02, 0.04, 0.6), 3.0)
	# 3) the head: sheet frame when the art is in, else outlined code shapes
	var key := "tex_%d_%s" % [look, anim_for(String(hd.st))]
	if _art.has(key):
		_draw_sheet_head(hd, key, p, side)
	else:
		_draw_code_head(hd, p, side, look, col)
	# 4) fire of the breath over everything
	if hd.st == "breath":
		var span2 := breath_span(edge_of(v, side), -side, stat("breath_sweep"), float(hd.k))
		var mouth := p + dirv * hw * 0.45 + Vector2(0, hh * 0.15)
		var tip := Vector2(span2.x if side > 0 else span2.y, g - stat("fire_h") * 0.5)
		for i in 5:
			var wob := Vector2(0, sin(anim * 20.0 + i) * 10.0)
			_fx.draw_line(mouth, tip + wob, Color(1.0, 0.4 + 0.1 * i, 0.1, 0.5), 46.0 - i * 7.0)
		var fz := Rect2(span2.x, g - stat("fire_h"), span2.y - span2.x, stat("fire_h"))
		_fx.draw_rect(fz, Color(1.0, 0.45, 0.1, 0.55))
		var fx := fz.position.x
		while fx < fz.end.x:
			var fh := stat("fire_h") * (0.6 + 0.4 * sin(anim * 14.0 + fx * 0.05))
			_fx.draw_colored_polygon(PackedVector2Array([Vector2(fx, g), Vector2(fx + 18.0, g - fh), Vector2(fx + 36.0, g)]), Color(1.0, 0.75, 0.25, 0.85))
			fx += 30.0

static func _skin(look: int) -> Color:
	match look:
		2:
			return Color("#5d5a3a")
		3:
			return Color("#4a2a20")
	return Color("#3f5a2e")

func _draw_sheet_head(hd: Dictionary, key: String, p: Vector2, side: int) -> void:
	var tex: Texture2D = _art[key]
	var an := anim_for(String(hd.st))
	var meta: Dictionary = (_art.get("anims", {}) as Dictionary).get(an, {})
	var n := maxi(int(meta.get("frames", 4)), 1)
	var fps := float(meta.get("fps", 8))
	var fw := tex.get_width() / n
	var fh := tex.get_height()
	var fi := int(anim * fps) % n if bool(meta.get("loop", true)) else mini(int((stat("bite_warn") - float(hd.t)) * fps), n - 1)
	var sc := stat("head_w") * float(_art.get("head_scale", 1.6)) / float(fw)
	var rot := PI * 0.5 if side == 0 else 0.0
	var flip := -1.0 if side < 0 else 1.0
	var c := Color(1, 1, 1) if float(hd.hurt_t) <= 0.0 else Color(2, 2, 2)
	_fx.draw_set_transform(p, rot, Vector2(sc * flip, sc))
	_fx.draw_texture_rect_region(tex, Rect2(-fw * 0.5, -fh * 0.5, fw, fh), Rect2(fi * fw, 0, fw, fh), c)
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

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
		_fx.draw_colored_polygon(inside, Color(1.0, 0.45, 0.12) if hd.st in ["breath_w", "breath"] else Color(0.45, 0.06, 0.06))
	for poly: PackedVector2Array in [jaw2, top]:
		_fx.draw_colored_polygon(poly, hurt_c.darkened(0.15) if poly == jaw2 else hurt_c)
		var outl := poly.duplicate()
		outl.append(poly[0])
		_fx.draw_polyline(outl, line, 7.0, true)
	# teeth
	for i in 5:
		var tx := hw * (0.48 - i * 0.12)
		_fx.draw_colored_polygon(PackedVector2Array([Vector2(tx, hh * 0.02), Vector2(tx - 10, hh * 0.02), Vector2(tx - 5, hh * 0.14)]), Color("#efe6cf"))
	# brow crest, horns (look 2+), cracks (look 3)
	_fx.draw_polyline(PackedVector2Array([Vector2(-hw * 0.3, -hh * 0.46), Vector2(-hw * 0.5, -hh * 0.75), Vector2(-hw * 0.12, -hh * 0.5)]), line, 6.0)
	if look >= 2:
		for hx in [-0.32, -0.12]:
			var b := Vector2(hw * hx, -hh * 0.45)
			var horn := PackedVector2Array([b, b + Vector2(-hw * 0.28, -hh * 0.55), b + Vector2(hw * 0.08, -hh * 0.05)])
			_fx.draw_colored_polygon(horn, Color("#d9cfb0"))
			horn.append(b)
			_fx.draw_polyline(horn, line, 5.0)
		_fx.draw_rect(Rect2(-hw * 0.2, -hh * 0.42, hw * 0.3, hh * 0.18), Color("#c9bf9f"))
	if look >= 3:
		for i in 4:
			var cx := -hw * 0.35 + i * hw * 0.2
			_fx.draw_polyline(PackedVector2Array([Vector2(cx, -hh * 0.4), Vector2(cx + 14, -hh * 0.2), Vector2(cx - 4, 0)]), Color(1.0, 0.55 + 0.2 * sin(anim * 6.0 + i), 0.1), 5.0)
	# eye and nostril
	var eye := Color(String(stats.get("rage_eye" if look >= 2 else "eye", "#ffb03a")))
	var ep := Vector2(hw * 0.05, -hh * 0.26)
	if hd.st in ["down", "dead"]:
		_fx.draw_line(ep - Vector2(18, 0), ep + Vector2(18, 0), line, 6.0)
	else:
		_fx.draw_circle(ep, 20.0, line)
		_fx.draw_circle(ep, 15.0, eye)
		_fx.draw_rect(Rect2(ep.x - 3, ep.y - 12, 6, 24), line)
	_fx.draw_circle(Vector2(hw * 0.46, -hh * 0.13), 6.0, line)
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if hd.st == "down":
		# open-to-blows sign: pulsing ring on the lying head
		var pk := 0.6 + 0.4 * sin(anim * 8.0)
		_fx.draw_arc(p, hw * 0.55, 0.0, TAU, 40, Color(1.0, 0.95, 0.5, 0.5 * pk), 5.0)

## Boss bar and lines at the top of the view (the body is beyond the frame).
func _draw_ui() -> void:
	var v := view_rect()
	var font: Font = ThemeDB.fallback_font
	var at := Vector2(v.get_center().x, v.position.y + 70.0)
	if not dead:
		var bw := 420.0
		_ui.draw_rect(Rect2(at.x - bw / 2.0, at.y, bw, 10), Color(0, 0, 0, 0.7))
		_ui.draw_rect(Rect2(at.x - bw / 2.0, at.y, bw * maxf(hp, 0.0) / maxf(max_hp, 1.0), 10), Color("#c8503e") if phase >= 2 else Color("#7fae5a"))
		for m: Variant in stats.get("phase_marks", []):
			var mx := at.x - bw / 2.0 + bw * float(m)
			_ui.draw_line(Vector2(mx, at.y - 2), Vector2(mx, at.y + 12), Color.WHITE, 2.0)
		_ui.draw_string_outline(font, at + Vector2(-bw / 2.0, -6), title, HORIZONTAL_ALIGNMENT_CENTER, bw, 18, 4, Color.BLACK)
		_ui.draw_string(font, at + Vector2(-bw / 2.0, -6), title, HORIZONTAL_ALIGNMENT_CENTER, bw, 18, Color("#e8dcb8"))
	if line_t > 0.0 and line != "":
		var al := clampf(line_t * 2.0, 0.0, 1.0)
		var lp := at + Vector2(-360, 50)
		_ui.draw_string_outline(font, lp, "«%s»" % line, HORIZONTAL_ALIGNMENT_CENTER, 720, 24, 6, Color(0, 0, 0, al))
		_ui.draw_string(font, lp, "«%s»" % line, HORIZONTAL_ALIGNMENT_CENTER, 720, 24, Color(1.0, 0.85, 0.6, al))

## What the fight shows now, for the boss check's screenshots: "warn" while an
## off-screen telegraph shows, "open" while a head lies, "" otherwise.
func check_moment() -> String:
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
