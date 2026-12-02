## Баба Яга, the second master of Тёмный бор (design/gdd/boss-fights.md §3.6):
## she takes the forest lair in turn with Лихо once Лихо was beaten (RunDirector
## alt_boss). Three forms, three fights:
## - phase 1 «Старуха», on foot: pestle (a blow and two ground waves), brew
##   (flasks in arcs leave puddles: green poison, violet slows), crows (dive from
##   the view edges, each edge glows where a crow comes in);
## - phase 2 «Избушка»: she jumps into the hut on chicken legs. The hut stomps
##   (a shadow under the lifted foot), kicks low forward (jump), runs across the
##   arena (its legs hit low: jump or roll), and she throws flasks from the
##   window. Blows land only on the LEGS; both legs broken -> the hut kneels,
##   the door opens and she can be hit (×door_mult) for hut_open s, then the
##   legs heal;
## - phase 3 «Ступа»: the hut falls apart, she flies in the stupa: dives from
##   beyond an edge (a stripe at the edge at the dive height), sweeps the floor
##   with the broom (a fire trail), pounds from above (a shadow). After every
##   series of 2-3 attacks she LANDS and sits for ground_t s: full damage;
##   in the air ×air_mult.
## - Навья стадия «Навья Яга» (виток 3+, design/gdd/navi-turns.md §3.6): she
##   sets the stupa down on the floor in the Навь tint (full damage there);
##   Избушка, к лесу задом (a chicken-foot shadow follows the hero, locks, the
##   hut's foot comes down, ×3), Помело-круг (stripes at both edges, she sweeps
##   the floor there and back leaving fire in segments), Котёл (she stirs a
##   cauldron: a fan of flasks and two crows). Numbers: navi.json boss_stages.yaga.
## All numbers: bosses.json "yaga". Sheets: BossSheets forms yaga / hut / stupa.
class_name YagaBoss
extends LairBoss

const ART_ROOT: String = "res://assets/art/sprites/bosses_giant/yaga/"

## "foot", "hut", "stupa".
var mode: String = "foot"
## Hp of the hut's legs (back, front) in phase 2.
var legs: Array[float] = [0.0, 0.0]
## Attacks left in the current stupa series before she lands.
var series_left: int = 0
## Stupa: side she dives from (-1/1), dive height, sweep direction.
var dive_side: int = 1
var dive_y: float = 0.0
## Target x of a stomp / pound.
var tx: float = 0.0
## Seconds in the current state (sheet frames).
var st_t: float = 0.0
var _sheets: BossSheets
var _prev_st: String = ""
var _puddle_tick: float = 0.0

# ---------------- pure helpers (unit-tested) ----------------

## Which leg a blow from `from_x` hits: 0 = the one nearer that side. Pure.
static func leg_for(from_x: float, hut_x: float, face_dir: int) -> int:
	# leg 1 is the front leg (toward face_dir)
	return 1 if signf(from_x - hut_x) == float(face_dir) else 0

## True when both legs are broken (the hut kneels). Pure.
static func hut_down(leg_hp: Array[float]) -> bool:
	return leg_hp[0] <= 0.0 and leg_hp[1] <= 0.0

## Damage a stupa blow takes: full on the ground, ×air_mult in the air. Pure.
static func stupa_dmg(dmg: float, grounded: bool, air_mult: float) -> float:
	return dmg if grounded else dmg * air_mult

## Attack count of a stupa series: series_min..series_max by a roll in [0,1). Pure.
static func series_len(roll: float, lo: int, hi: int) -> int:
	return lo + mini(int(roll * float(hi - lo + 1)), hi - lo)

# ---------------- Enemy hooks ----------------

func _load_stats() -> void:
	super()
	_apply_form()

func _apply_form() -> void:
	match mode:
		"hut":
			w = stat("hut_w")
			h = stat("hut_h")
		"stupa":
			w = stat("stupa_w")
			h = stat("stupa_h")
		_:
			w = stat("w")
			h = stat("h")

func contact_damage() -> float:
	if mode == "foot" and st == "idle":
		return stat("dmg") * stat("contact_mult")
	return 0.0

func hurt_rect() -> Rect2:
	var g := ground()
	match mode:
		"hut":
			if st == "kneel":
				return Rect2(position.x - stat("door_w") / 2.0, g - stat("door_h"), stat("door_w"), stat("door_h"))
			if st in ["hut_enter", "collapse"]:
				return Rect2(-100000.0, -100000.0, 1.0, 1.0)
			var span := stat("legs_span")
			return Rect2(position.x - span / 2.0, g - stat("leg_box_h"), span, stat("leg_box_h"))
		"stupa":
			return Rect2(position.x - w / 2.0, position.y - h, w, h)
	return super()

func hurt(hit: Hit) -> float:
	if dead:
		return 0.0
	if mode == "hut" and st != "kneel" and not gate_off:
		if st in ["hut_enter", "collapse", "roar"]:
			return 0.0
		# blows land on the legs: the boss's own hp does not move
		var keep := hp
		hp = max_hp * 1000.0
		var d := super(hit)
		hp = keep
		var li := leg_for(hit.from_x, position.x, face)
		legs[li] = maxf(legs[li] - d, 0.0)
		if hut_down(legs) and st != "kneel":
			_kneel()
		return d
	if mode == "hut" and st == "kneel":
		hit.dmg *= stat("door_mult")
	if mode == "stupa":
		hit.dmg = stupa_dmg(hit.dmg, st == "grounded" or (in_stage() and not st in ["nv_sweep", "nv_turn"]), stat("air_mult"))
	return super(hit)

func _move(dt: float) -> void:
	match mode:
		"foot":
			super(dt)
		"hut":
			position.x += vel.x * dt
			position.y = ground()
			if room_w > 0.0 and st != "hut_enter":
				position.x = clampf(position.x, w * 0.4, room_w - w * 0.4)
		"stupa":
			position += vel * dt
			kb = 0.0

func _behave(dt: float) -> void:
	if intro_hold(dt):
		return
	think(dt, hero_pos())
	_redraw_fx()

func _dead_tick(dt: float) -> void:
	if mode != "foot":
		position.y = move_toward(position.y, ground(), 700.0 * dt)
	super(dt)

# ---------------- the cycle ----------------

func _to(s: String, time: float) -> void:
	st = s
	t = time

func think(dt: float, hp_pos: Vector2) -> void:
	if st != _prev_st:
		_prev_st = st
		st_t = 0.0
	st_t += dt
	if navi_think(dt, hp_pos):
		return
	t -= dt
	line_t -= dt
	var dx := hp_pos.x - position.x
	var mw := stat("min_windup")
	match mode:
		"foot":
			_think_foot(dt, hp_pos, dx, mw)
		"hut":
			_think_hut(dt, hp_pos, dx, mw)
		"stupa":
			_think_stupa(dt, hp_pos, dx, mw)
	_tick_hazards(dt, hp_pos)
	_tick_puddles(dt, hp_pos)

func _pick(names_key: String, row_i: int) -> String:
	var names: Array = stats.get(names_key, [])
	var rows: Array = stats.get("weights", [])
	var a := String(names[roll_attack(rows[mini(row_i, rows.size()) - 1])])
	attack_log.append(a)
	return a

func _think_foot(_dt: float, hp_pos: Vector2, dx: float, mw: float) -> void:
	if st != "pestle":
		face = int(signf(dx)) if dx != 0.0 else face
	match st:
		"idle":
			vel.x = face * stat("walk_speed") if absf(dx) > stat("walk_keep") else 0.0
			if t <= 0.0:
				vel.x = 0.0
				if not summon_queue.is_empty():
					_summon(summon_queue.pop_front())
					_rest(0.0)
					return
				var a := _pick("attacks_foot", 1)
				_to(a + "_w", windup(stat(a + "_wind"), fast(), mw))
		"pestle_w", "brew_w", "crows_w":
			vel.x = 0.0
			if t <= 0.0:
				match st:
					"pestle_w":
						_pestle(hp_pos)
					"brew_w":
						_flasks(Vector2(position.x + face * w * 0.4, position.y - h * 0.8), hp_pos, int(stat("brew_n")))
					"crows_w":
						_crows(hp_pos)
				_rest(0.0)
		"roar":
			vel.x = 0.0
			if t <= 0.0:
				_rest(0.0)
		"jump_in":
			vel.x = 0.0
			if t <= 0.0:
				_become("hut")

func _think_hut(_dt: float, hp_pos: Vector2, dx: float, mw: float) -> void:
	match st:
		"hut_enter":
			var stop := (room_w if room_w > 0.0 else 1600.0) * 0.6
			vel.x = signf(stop - position.x) * stat("hut_run")
			if absf(stop - position.x) < 20.0:
				vel.x = 0.0
				_rest(0.4)
		"idle", "roar":
			if st == "roar":
				vel.x = 0.0
				if t <= 0.0:
					_rest(0.0)
				return
			face = int(signf(dx)) if dx != 0.0 else face
			vel.x = face * stat("hut_walk") if absf(dx) > stat("stomp_reach") * 0.8 else 0.0
			if t <= 0.0:
				vel.x = 0.0
				var a := _pick("attacks_hut", 2)
				if a == "stomp":
					tx = clampf(hp_pos.x, position.x - stat("stomp_reach"), position.x + stat("stomp_reach"))
				_to(a + "_w", windup(stat(a + "_wind"), fast(), mw))
		"stomp_w":
			vel.x = 0.0
			if t <= 0.0:
				_to("stomp", stat("stomp_act"))
				fx_burst("stomp_dust", Vector2(tx, ground() + 10.0), "", BossFx.FOOT, stat("stomp_r") * 2.6)
				if absf(hp_pos.x - tx) < stat("stomp_r") + Player.W / 2.0 and hp_pos.y > ground() - stat("stomp_h") and _hero_open():
					hurt_hero(stat("dmg") * stat("stomp_dmg_mult"), Hit.Kind.PROJECTILE)
				if world:
					world.add_shake(stat("stomp_shake"))
		"kick_w":
			vel.x = 0.0
			if t <= 0.0:
				_to("kick", stat("kick_act"))
				var x0 := position.x + face * stat("legs_span") * 0.3
				var x1 := position.x + face * stat("kick_len")
				if hp_pos.x > minf(x0, x1) and hp_pos.x < maxf(x0, x1) and hp_pos.y > ground() - stat("kick_h") and _hero_open():
					hurt_hero(stat("dmg") * stat("kick_dmg_mult"), Hit.Kind.PROJECTILE)
		"run_w":
			vel.x = 0.0
			if t <= 0.0:
				_to("run", stat("run_time"))
		"run":
			vel.x = face * stat("hut_run")
			var hit_box := Rect2(position.x - stat("legs_span") / 2.0, ground() - stat("run_leg_h"), stat("legs_span"), stat("run_leg_h"))
			var hb := Rect2(hp_pos.x - Player.W / 2.0, hp_pos.y - Player.H, Player.W, Player.H)
			if hit_box.intersects(hb) and _hero_open() and st_t - float(stats.get("_run_hit", -9.0)) > 0.6:
				stats["_run_hit"] = st_t
				hurt_hero(stat("dmg") * stat("run_dmg_mult"), Hit.Kind.PROJECTILE)
			var wall := room_w > 0.0 and ((face < 0 and position.x <= w * 0.4 + 2.0) or (face > 0 and position.x >= room_w - w * 0.4 - 2.0))
			if wall or t <= 0.0:
				vel.x = 0.0
				if world:
					world.add_shake(stat("run_shake"))
				_rest(stat("run_rest_add"))
		"window_w":
			vel.x = 0.0
			if t <= 0.0:
				var before := hazards.size()
				_flasks(Vector2(position.x + face * 40.0, ground() - stat("window_y")), hp_pos, int(stat("window_n")))
				for i in range(before, hazards.size()):
					hazards[i]["win"] = true
				_rest(0.0)
		"stomp", "kick":
			if t <= 0.0:
				_rest(0.0)
		"kneel":
			vel.x = 0.0
			if t <= 0.0:
				legs = [stat("leg_hp"), stat("leg_hp")]
				_rest(0.3)
		"collapse":
			vel.x = 0.0
			if t <= 0.0:
				_become("stupa")

func _think_stupa(dt: float, hp_pos: Vector2, dx: float, mw: float) -> void:
	var g := ground()
	var v := view_rect()
	match st:
		"fly", "roar":
			var want := Vector2(clampf(hp_pos.x - signf(dx if dx != 0.0 else 1.0) * stat("hover_dx"), v.position.x + 120.0, v.end.x - 120.0),
				g - stat("hover_h") + sin(anim * 2.0) * 18.0)
			vel = (want - position) * 2.5
			face = int(signf(dx)) if dx != 0.0 else face
			if t <= 0.0:
				if st == "roar":
					_to("fly", 0.6)
					return
				if series_left <= 0:
					_to("land", 3.0)
					return
				series_left -= 1
				var a := _pick("attacks_stupa", 3)
				match a:
					"dive":
						dive_side = -1 if hp_pos.x > v.get_center().x else 1
						dive_y = g - (stat("dive_low") if rng.randf() < 0.6 else stat("dive_high"))
						_to("dive_out", 2.0)
					"sweep":
						dive_side = -1 if position.x < v.get_center().x else 1
						_to("sweep_w", windup(stat("sweep_wind"), fast(), mw))
					"pound":
						tx = clampf(hp_pos.x, v.position.x + 80.0, v.end.x - 80.0)
						_to("pound_w", windup(stat("pound_wind"), fast(), mw))
		"dive_out":
			# off beyond the edge she dives from
			var off := Vector2(edge_x(v, dive_side) + dive_side * 220.0, dive_y)
			vel = (off - position).normalized() * stat("dive_speed") * 0.8
			if (off - position).length() < stat("dive_speed") * 0.8 * dt + 2.0 or t <= 0.0:
				position = off
				vel = Vector2.ZERO
				_to("dive_w", windup(stat("dive_warn"), fast(), stat("offscreen_warn")))
		"dive_w":
			vel = Vector2.ZERO
			face = -dive_side
			if t <= 0.0:
				_to("dive", 3.0)
		"dive":
			vel = Vector2(-dive_side * stat("dive_speed"), 0.0)
			_body_hit(hp_pos, stat("dive_dmg_mult"))
			if (dive_side > 0 and position.x < v.position.x - 200.0) or (dive_side < 0 and position.x > v.end.x + 200.0) or t <= 0.0:
				_to("fly", stat("stupa_rest") / fast())
		"sweep_w":
			var lowp := Vector2(edge_x(v, dive_side) - dive_side * 100.0, g - stat("sweep_y"))
			vel = (lowp - position) * 4.0
			face = -dive_side
			if t <= 0.0:
				_to("sweep", 3.0)
		"sweep":
			vel = Vector2(-dive_side * stat("sweep_speed"), 0.0)
			position.y = g - stat("sweep_y")
			_body_hit(hp_pos, stat("sweep_dmg_mult"))
			if int(st_t / 0.06) != int((st_t - dt) / 0.06):
				hazards.append({ "kind": "fire", "x": position.x, "t": stat("fire_life"), "hit": false })
			if (dive_side > 0 and position.x < v.position.x + 80.0) or (dive_side < 0 and position.x > v.end.x - 80.0) or t <= 0.0:
				_to("fly", stat("stupa_rest") / fast())
		"pound_w":
			var up := Vector2(tx, v.position.y + stat("pound_top"))
			vel = (up - position) * 5.0
			if t <= 0.0:
				_to("pound", 2.0)
		"pound":
			vel = Vector2(0.0, stat("pound_speed"))
			_body_hit(hp_pos, stat("pound_dmg_mult"))
			if position.y >= g:
				position.y = g
				vel = Vector2.ZERO
				if world:
					world.add_shake(stat("pound_shake"))
				fx_burst("stomp_dust", Vector2(position.x, g + 10.0), "", BossFx.FOOT, 180.0)
				for d: int in [-1, 1]:
					hazards.append({ "kind": "wave", "x": position.x + d * 40.0, "dir": d, "t": stat("wave_life"), "hit": false })
				_ground()
		"land":
			var spot := Vector2(clampf(position.x, v.position.x + 120.0, v.end.x - 120.0), g)
			vel = (spot - position) * 3.0
			if position.distance_to(spot) < 10.0 or t <= 0.0:
				position = spot
				_ground()
		"grounded":
			vel = Vector2.ZERO
			if t <= 0.0:
				_to("fly", 0.4)
				series_left = series_len(rng.randf(), int(stat("series_min")), int(stat("series_max")))
		"collapse":
			vel = Vector2.ZERO

func _ground() -> void:
	vel = Vector2.ZERO
	position.y = ground()
	_to("grounded", stat("ground_t"))
	say(String((stats.get("lines", {}) as Dictionary).get("grounded", "")), 1.4)

func _body_hit(hp_pos: Vector2, mult: float) -> void:
	var hb := Rect2(hp_pos.x - Player.W / 2.0, hp_pos.y - Player.H, Player.W, Player.H)
	if hurt_rect().intersects(hb) and _hero_open() and st_t - float(stats.get("_body_hit", -9.0)) > 0.5:
		stats["_body_hit"] = st_t
		hurt_hero(stat("dmg") * mult, Hit.Kind.PROJECTILE)

func _kneel() -> void:
	_to("kneel", stat("hut_open"))
	vel.x = 0.0
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool: return hz.kind == "puddle"))
	say(String((stats.get("lines", {}) as Dictionary).get("kneel", "")), 1.6)
	if world:
		world.add_shake(stat("stomp_shake"))

## Changes the form (the phase's fight).
func _become(m: String) -> void:
	mode = m
	_apply_form()
	match m:
		"hut":
			legs = [stat("leg_hp"), stat("leg_hp")]
			var rw := room_w if room_w > 0.0 else 1600.0
			position = Vector2(rw + stat("hut_w") * 0.6 if hero_pos().x < rw * 0.5 else -stat("hut_w") * 0.6, ground())
			face = -1 if position.x > rw * 0.5 else 1
			_to("hut_enter", 4.0)
		"stupa":
			position.y = ground() - 10.0
			series_left = series_len(rng.randf(), int(stat("series_min")), int(stat("series_max")))
			_to("fly", 0.8)

func _enter_rage() -> void:
	super()
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool: return hz.kind == "puddle"))
	if phase == 2 and mode == "foot":
		_to("jump_in", stat("jump_in_time"))
		vel = Vector2(0, -stat("jump_in_v"))
	elif phase >= 3 and mode == "hut":
		_to("collapse", stat("collapse_time"))

static func edge_x(v: Rect2, side: int) -> float:
	return v.end.x if side > 0 else v.position.x

# ---------------- attacks of the old woman ----------------

func _pestle(hp_pos: Vector2) -> void:
	if absf(hp_pos.x - (position.x + face * stat("pestle_reach") * 0.5)) < stat("pestle_reach") * 0.5 + Player.W and hp_pos.y > ground() - 90.0 and _hero_open():
		hurt_hero(stat("dmg") * stat("pestle_dmg_mult"), Hit.Kind.STRIKE)
	for d: int in [-1, 1]:
		hazards.append({ "kind": "wave", "x": position.x + face * 60.0 + d * 30.0, "dir": d, "t": stat("wave_life"), "hit": false })
	if world:
		world.add_shake(stat("pestle_shake"))

## Flasks in arcs at the hero, `gap` px apart (brew_gap by default); `dmgk`
## (×boss dmg of a direct hit) overrides brew_dmg_mult when >= 0.
func _flasks(from: Vector2, hp_pos: Vector2, n: int, gap: float = -1.0, dmgk: float = -1.0) -> void:
	for i in n:
		var target_x := hp_pos.x + (float(i) - float(n - 1) / 2.0) * (stat("brew_gap") if gap < 0.0 else gap)
		var ft := stat("brew_flight") + i * 0.08
		var kind := "poison" if (i + attack_log.size()) % 2 == 0 else "slow"
		hazards.append({ "kind": "flask", "p": from, "v": Vector2((target_x - from.x) / ft, -stat("brew_up")), "t": 4.0, "brew": kind })
		if dmgk >= 0.0:
			hazards[-1]["dmgk"] = dmgk

## Crows from the view edges (crows_n by default); `dmgk` overrides crow_dmg_mult when >= 0.
func _crows(hp_pos: Vector2, count: int = -1, dmgk: float = -1.0) -> void:
	var v := view_rect()
	var n := int(stat("crows_n")) if count < 0 else count
	for i in n:
		var side := 1 if i % 2 == 0 else -1
		var y := v.position.y + 120.0 + i * 70.0
		var from := Vector2(edge_x(v, side) + side * 60.0, y)
		hazards.append({ "kind": "crow", "p": from, "side": side, "t": -i * stat("crow_step"), "warn": stat("crow_warn"),
			"aim": hp_pos + Vector2(0, -Player.H / 2.0), "hit": false, "life": 3.0 })
		if dmgk >= 0.0:
			hazards[-1]["dmgk"] = dmgk

# ---------------- hazards ----------------

func _tick_hazards(dt: float, hp_pos: Vector2) -> void:
	var g := ground()
	var hc := hp_pos - Vector2(0, Player.H / 2.0)
	var dmg := stat("dmg")
	var add: Array[Dictionary] = []
	for hz: Dictionary in hazards:
		match String(hz.kind):
			"flask":
				hz.t = float(hz.t) - dt
				var vv: Vector2 = hz.v
				vv.y += stat("brew_g") * dt
				hz.v = vv
				hz.p = (hz.p as Vector2) + vv * dt
				var shot_fx := "window_shot" if hz.get("win", false) else "flask"
				if (hz.p as Vector2).distance_to(hc) < stat("brew_r") + 14.0 and _hero_open():
					hurt_hero(dmg * float(hz.get("dmgk", stat("brew_dmg_mult"))), Hit.Kind.PROJECTILE)
					hz.t = 0.0
					fx_burst(shot_fx, hz.p, "hit", BossFx.MID, 80.0)
				if (hz.p as Vector2).y >= g - 4.0:
					hz.t = 0.0
					fx_burst(shot_fx, Vector2((hz.p as Vector2).x, g), "hit", BossFx.FOOT, 80.0)
					add.append({ "kind": "puddle", "x": (hz.p as Vector2).x, "t": stat("puddle_life"), "brew": hz.brew })
			"crow":
				hz.t = float(hz.t) + dt
				if float(hz.t) > float(hz.warn):
					var dir := ((hz.aim as Vector2) - (hz.p as Vector2))
					if not hz.has("dir"):
						hz.dir = dir.normalized()
					hz.p = (hz.p as Vector2) + (hz.dir as Vector2) * stat("crow_speed") * dt
					if not hz.hit and (hz.p as Vector2).distance_to(hc) < 26.0 and _hero_open():
						hz.hit = true
						hurt_hero(dmg * float(hz.get("dmgk", stat("crow_dmg_mult"))), Hit.Kind.PROJECTILE)
						fx_burst("crow", hz.p, "hit", BossFx.MID, 70.0, BossFx.flip_for(hz.dir))
					hz.life = float(hz.life) - dt
			"fire":
				hz.t = float(hz.t) - dt
				if not hz.hit and absf(hp_pos.x - float(hz.x)) < 22.0 and hp_pos.y > g - 30.0 and _hero_open():
					hz.hit = true
					hurt_hero(dmg * stat("fire_dmg_mult"), Hit.Kind.PROJECTILE)
			"puddle":
				hz.t = float(hz.t) - dt
			"wave":
				hz.t = float(hz.t) - dt
				hz.x = float(hz.x) + int(hz.dir) * stat("wave_speed") * dt
				if not hz.hit and absf(hp_pos.x - float(hz.x)) < stat("wave_w") and hp_pos.y > g - stat("wave_h") and _hero_open():
					hz.hit = true
					hurt_hero(dmg * stat("wave_dmg_mult"), Hit.Kind.PROJECTILE)
	hazards.append_array(add)
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool:
		match String(hz.kind):
			"crow":
				return float(hz.get("life", 1.0)) > 0.0
			"flask", "fire", "puddle", "wave", "clod":
				return float(hz.t) > 0.0
		return true))

## Puddles on the hero: poison ticks, the violet one slows his walk.
func _tick_puddles(dt: float, hp_pos: Vector2) -> void:
	var p := hero()
	if p == null or p.dead:
		return
	var in_poison := false
	var in_slow := false
	for hz: Dictionary in hazards:
		if hz.kind == "puddle" and absf(hp_pos.x - float(hz.x)) < stat("puddle_w") / 2.0 and hp_pos.y > ground() - 6.0:
			if hz.brew == "poison":
				in_poison = true
			else:
				in_slow = true
	if in_slow:
		p.position.x -= p.velocity.x * dt * (1.0 - stat("puddle_slow"))
	_puddle_tick = _puddle_tick + dt if in_poison else 0.0
	if _puddle_tick >= 0.5:
		_puddle_tick -= 0.5
		var keep := p.velocity
		hurt_hero(stat("puddle_dps") * 0.5, Hit.Kind.TICK)
		p.velocity = keep

# ---------------- debug / check ----------------

## What the fight shows now (boss check screenshots).
func check_moment() -> String:
	if in_stage():
		return stage_moment()
	if st in ["kneel", "grounded"]:
		return "open"
	if st == "hut_enter":
		return ""
	if st.ends_with("_w") and t < 0.35:
		return "warn"
	for hz: Dictionary in hazards:
		if hz.kind == "crow" and float(hz.t) > 0.1 and float(hz.t) < float(hz.warn):
			return "warn"
	if st in ["run", "dive", "sweep", "pound", "stomp"]:
		return "attack"
	return ""

# ---------------- drawing ----------------

## Sheet anim for the current state.
func sheet_anim() -> String:
	match mode:
		"hut":
			match st:
				"hut_enter", "run":
					return "run" if st == "run" else "walk"
				"idle":
					return "walk" if absf(vel.x) > 5.0 else "idle"
				"collapse":
					return "collapse"
			return st
		"stupa":
			if in_stage():
				return "sweep" if st in ["nv_sweep", "nv_turn"] else ("fly" if st == "nv_land" else "grounded")
			match st:
				"dive_out", "roar":
					return "fly"
				"sweep_w", "pound_w":
					return "dive_w"
				"pound":
					return "dive"
			return st
	if dead:
		return "death"
	match st:
		"idle":
			return "move" if absf(vel.x) > 5.0 else "idle"
		"roar":
			return "intro"
	return st

func _draw() -> void:
	if _sheets == null:
		_sheets = BossSheets.open(ART_ROOT)
	var mod := Color(1.8, 1.8, 1.8) if flash > 0.0 else Color.WHITE
	var form := { "foot": "yaga", "hut": "hut", "stupa": "stupa" }[mode] as String
	if _sheets.draw(self, form, _sheets.fallback(form, sheet_anim()), st_t, Vector2.ZERO, face, 1.0, mod):
		_draw_overlay()
		return
	match mode:
		"hut":
			_draw_hut()
		"stupa":
			_draw_stupa()
		_:
			_draw_hag(Vector2.ZERO, 1.0)
	_draw_overlay()

const INK: Color = Color(0.03, 0.02, 0.05)

func _outlined(pts: PackedVector2Array, c: Color, wdt: float = 5.0) -> void:
	PaintFx.colored_polygon(self, pts, c)
	var o := pts.duplicate()
	o.append(pts[0])
	PaintFx.polyline(self, o, INK, wdt, true)

## The old woman in code shapes (comic: flat fill, thick ink), feet at `at`,
## facing `face`, scaled `s`, turned `rot`.
func _draw_hag(at: Vector2, s: float, rot: float = 0.0) -> void:
	draw_set_transform(at, rot, Vector2(float(face) * s, s))
	var wind := st.ends_with("_w")
	var hunch := (8.0 if wind else 0.0) + sin(anim * 3.0) * 2.0
	var c_dress := Color("#2b3566").lerp(Color.WHITE, 0.5 if flash > 0.0 else 0.0)
	_outlined(PackedVector2Array([Vector2(-34, 0), Vector2(-26, -96), Vector2(10 + hunch, -118), Vector2(34, -60), Vector2(38, 0)]), c_dress)
	PaintFx.rect(self, Rect2(Vector2(-14, -50), Vector2(16, 14)), Color("#6b2a2a"))
	PaintFx.rect(self, Rect2(Vector2(6, -30), Vector2(14, 12)), Color("#3d6b4a"))
	var hp_ := Vector2(16 + hunch, -132)
	_outlined(PackedVector2Array([hp_ + Vector2(-22, 10), hp_ + Vector2(-18, -22), hp_ + Vector2(8, -28), hp_ + Vector2(22, -8), hp_ + Vector2(18, 14)]), Color("#9a2b24"))
	PaintFx.circle(self, hp_ + Vector2(10, 0), 13.0, Color("#c9b49a"))
	_outlined(PackedVector2Array([hp_ + Vector2(18, -6), hp_ + Vector2(42, 8), hp_ + Vector2(20, 6)]), Color("#b89a80"), 3.0)
	for i in 4:
		PaintFx.line(self, hp_ + Vector2(-14 + i * 4, 8), hp_ + Vector2(-20 + i * 3, 34), Color("#cfcfd6"), 3.0)
	var eye := Color(String(stats.get("rage_eye" if phase >= 2 else "eye", "#b6e36b")))
	PaintFx.circle(self, hp_ + Vector2(14, -4), 9.0, Color(eye, 0.25))
	PaintFx.circle(self, hp_ + Vector2(14, -4), 3.5, eye)
	var hand := Vector2(26, -84)
	var tip := hand + (Vector2(10, -110) if st == "pestle_w" else Vector2(60, 70))
	PaintFx.line(self, hand, tip, INK, 16.0)
	PaintFx.line(self, hand, tip, Color("#8a6a42"), 10.0)
	PaintFx.circle(self, tip, 13.0, INK)
	PaintFx.circle(self, tip, 9.0, Color("#a07c4e"))
	if st == "brew_w":
		PaintFx.circle(self, Vector2(-20, -100), 10.0, Color("#7dff6a"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_hut() -> void:
	var hw := stat("hut_w")
	var hh := stat("hut_h")
	var leg_h := stat("leg_len")
	var kneel := st == "kneel" or (dead and true)
	var drop := (leg_h * 0.75) if kneel else 0.0
	var walk := sin(anim * (12.0 if st == "run" else 5.0)) if absf(vel.x) > 5.0 else 0.0
	var lift := 0.0
	if st == "stomp_w":
		lift = 1.0
	var kick := 1.0 if st == "kick" else (-0.6 if st == "kick_w" else 0.0)
	var base_y := -leg_h + drop
	# legs (chicken): thigh, shin, toes; front leg = toward face
	for li in 2:
		var side := (1.0 if li == 1 else -1.0) * float(face)
		var hip := Vector2(side * hw * 0.18, base_y)
		var lf := 0.0
		var foot := Vector2(side * hw * 0.2 + walk * 30.0 * side, 0.0)
		if li == 1 and lift > 0.0:
			foot = Vector2(tx - position.x, -150.0)
		if li == 1 and kick != 0.0:
			foot = Vector2(face * (60.0 + kick * 160.0), -30.0)
		if kneel:
			foot = Vector2(side * hw * 0.35, 0.0)
		var knee := (hip + foot) / 2.0 + Vector2(-float(face) * 40.0, -10.0 + lf)
		var broken := legs[li] <= 0.0 and mode == "hut"
		var lc := Color("#c98a2e") if not broken else Color("#6a4a2a")
		for seg: Array in [[hip, knee, 26.0], [knee, foot, 18.0]]:
			PaintFx.line(self, seg[0], seg[1], INK, float(seg[2]) + 8.0)
			PaintFx.line(self, seg[0], seg[1], lc, float(seg[2]))
		for k in 3:
			var toe := foot + Vector2(float(face) * (22.0 + k * 6.0), 0).rotated(-0.5 + k * 0.5) * 1.0
			PaintFx.line(self, foot, toe, INK, 8.0)
			PaintFx.line(self, foot, toe, lc.darkened(0.2), 4.0)
		if broken:
			PaintFx.line(self, knee - Vector2(14, 14), knee + Vector2(14, 14), Color(1, 0.3, 0.2), 4.0)
	# the log house
	var body := Rect2(-hw / 2.0, base_y - hh * 0.62, hw, hh * 0.62)
	var wall_c := Color("#5a3e26").lerp(Color("#fff0e0"), 0.45 if flash > 0.0 else 0.0)
	_outlined(PackedVector2Array([body.position, body.position + Vector2(hw, 0), body.end, body.position + Vector2(0, body.size.y)]), wall_c, 7.0)
	for i in 7:
		var ly := body.position.y + body.size.y * (float(i) + 0.5) / 7.0
		PaintFx.line(self, Vector2(body.position.x, ly), Vector2(body.end.x, ly), Color(0.02, 0.01, 0.02, 0.55), 3.0)
		PaintFx.circle(self, Vector2(body.position.x, ly), 9.0, Color("#6e4c2e"))
		PaintFx.circle(self, Vector2(body.end.x, ly), 9.0, Color("#6e4c2e"))
	# thatched roof with a skull
	var rt := Vector2(0, body.position.y - hh * 0.36)
	_outlined(PackedVector2Array([Vector2(-hw * 0.62, body.position.y + 6), rt, Vector2(hw * 0.62, body.position.y + 6)]), Color("#7a6a3a"), 7.0)
	for i in 9:
		var sx := -hw * 0.55 + i * hw * 0.135
		PaintFx.line(self, Vector2(sx, body.position.y + 4), Vector2(sx * 0.3, rt.y + 40), Color("#5a4e2a"), 2.0)
	PaintFx.circle(self, rt + Vector2(0, -8), 15.0, INK)
	PaintFx.circle(self, rt + Vector2(0, -8), 11.0, Color("#e8e0cc"))
	# window with warm light and the hag
	var win := Rect2(float(face) * hw * 0.12 - 34.0, body.position.y + body.size.y * 0.18, 68.0, 52.0)
	PaintFx.rect(self, win, Color("#ffb347"))
	if st == "window_w" or st == "window":
		_draw_hag(Vector2(win.get_center().x, win.end.y + 40.0), 0.55)
	PaintFx.rect(self, win, INK, false, 6.0)
	# door: open while kneeling (she stands in it)
	var door := Rect2(-stat("door_w") * 0.35, body.end.y - 110.0, stat("door_w") * 0.7, 110.0)
	if kneel and not dead:
		PaintFx.rect(self, door, Color("#ffcf7a"))
		_draw_hag(Vector2(door.get_center().x, door.end.y), 0.7)
		var pk := 0.6 + 0.4 * sin(anim * 8.0)
		PaintFx.rect(self, door.grow(10.0), Color(1.0, 0.95, 0.5, 0.6 * pk), false, 5.0)
	else:
		PaintFx.rect(self, door, Color("#3a2616"))
	PaintFx.rect(self, door, INK, false, 6.0)

func _draw_stupa() -> void:
	var f := float(face)
	var tilt := 0.0
	match st:
		"dive", "sweep":
			tilt = 0.35 * f
		"pound":
			tilt = 0.0
	# the hag's upper body behind the mortar's rim
	_draw_hag(Vector2(0, -60).rotated(tilt), 0.75, tilt)
	draw_set_transform(Vector2.ZERO, tilt, Vector2.ONE)
	# the mortar
	var c := Color("#7a5634").lerp(Color.WHITE, 0.45 if flash > 0.0 else 0.0)
	_outlined(PackedVector2Array([Vector2(-44, -10), Vector2(-54, -92), Vector2(54, -92), Vector2(44, -10), Vector2(30, 0), Vector2(-30, 0)]), c, 6.0)
	for i in 3:
		PaintFx.line(self, Vector2(-50 + i * 4, -70 + i * 22), Vector2(50 - i * 4, -70 + i * 22), Color(0.02, 0.01, 0.02, 0.5), 3.0)
	# broom behind
	var b0 := Vector2(-f * 40.0, -40.0)
	var b1 := b0 + Vector2(-f * 90.0, 50.0)
	PaintFx.line(self, Vector2(10 * f, -110), b1, INK, 10.0)
	PaintFx.line(self, Vector2(10 * f, -110), b1, Color("#9a7a4a"), 6.0)
	for i in 6:
		PaintFx.line(self, b1, b1 + Vector2(-f * (30.0 + i * 4), -16.0 + i * 8), Color("#c9a860"), 4.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if st == "grounded":
		for i in 3:
			var a := anim * 4.0 + i * TAU / 3.0
			PaintFx.circle(self, Vector2(cos(a) * 30.0, -170.0 + sin(a) * 8.0), 6.0, Color(1.0, 0.95, 0.5))

func _draw_fx() -> void:
	var g := ground()
	var v := view_rect()
	for hz: Dictionary in hazards:
		match String(hz.kind):
			"flask":
				var p: Vector2 = hz.p
				var col := Color("#7dff6a") if hz.brew == "poison" else Color("#b77dff")
				PaintFx.circle(_fx, p, 18.0, Color(col, 0.3))
				var sf := "window_shot" if hz.get("win", false) else "flask"
				var fv: Vector2 = hz.v
				if BossFx.draw_shot(_fx, fx_id(), sf, BossFx.frame_loop(BossFx.row(fx_id(), sf), "fly", anim), p,
						56.0 if sf == "flask" else 52.0, BossFx.rot_for(fv) if sf == "window_shot" else 0.0,
						BossFx.flip_for(fv), BossFx.MID, fv, col if sf == "flask" else BossFx.shot_hue(fx_id(), sf), anim):
					continue
				PaintFx.circle(_fx, p, 10.0, INK)
				PaintFx.circle(_fx, p, 7.0, col)
			"puddle":
				var col2 := Color("#7dff6a") if hz.brew == "poison" else Color("#b77dff")
				var a := clampf(float(hz.t), 0.0, 1.0)
				var pw := stat("puddle_w")
				var pr := BossFx.row(fx_id(), "puddle")
				if not pr.is_empty():
					var age := stat("puddle_life") - float(hz.t)
					var pf := BossFx.frame_loop(pr, "loop", anim, 6.0)
					if age < 0.25:
						pf = BossFx.frame_k(pr, "in", age / 0.25)
					elif float(hz.t) < 0.45:
						pf = BossFx.frame_k(pr, "out", 1.0 - float(hz.t) / 0.45)
					# the violet (slowing) brew keeps its colour on the green painting
					var tint := Color.WHITE if hz.brew == "poison" else Color(1.25, 0.55, 1.6)
					if BossFx.draw(_fx, fx_id(), "puddle", pf, Vector2(float(hz.x), g + 8.0), pw * 1.15 * 96.0 / 147.0,
							0.0, false, BossFx.FOOT, tint):
						continue
				_fx.draw_set_transform(Vector2(float(hz.x), g - 2.0), 0.0, Vector2(1.0, 0.18))
				PaintFx.circle(_fx, Vector2.ZERO, pw / 2.0, Color(col2, 0.55 * a))
				PaintFx.arc(_fx, Vector2.ZERO, pw / 2.0, 0.0, TAU, 24, Color(col2.lightened(0.3), a), 10.0)
				_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				for i in 3:
					var bx := float(hz.x) + sin(anim * 2.0 + i * 2.0) * pw * 0.3
					PaintFx.circle(_fx, Vector2(bx, g - 6.0 - fmod(anim * 20.0 + i * 9.0, 20.0)), 4.0, Color(col2, a))
			"crow":
				var p2: Vector2 = hz.p
				if float(hz.t) < float(hz.warn):
					if float(hz.t) < 0.0:
						continue
					var th := threat_col(float(hz.warn) - float(hz.t))
					var ex := edge_x(v, int(hz.side))
					var ey := p2.y
					PaintFx.circle(_fx, Vector2(ex - int(hz.side) * 26.0, ey), 26.0, Color(th, 0.35))
					PaintFx.arc(_fx, Vector2(ex - int(hz.side) * 26.0, ey), 26.0, 0.0, TAU, 20, th, 4.0)
					PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(ex - int(hz.side) * 60.0, ey - 14.0), Vector2(ex - int(hz.side) * 84.0, ey), Vector2(ex - int(hz.side) * 60.0, ey + 14.0)]), th)
				else:
					var dv: Vector2 = hz.get("dir", Vector2.LEFT)
					if BossFx.draw_shot(_fx, fx_id(), "crow", BossFx.frame_loop(BossFx.row(fx_id(), "crow"), "fly", anim, 12.0), p2,
							72.0, BossFx.rot_for(dv), BossFx.flip_for(dv), BossFx.MID, dv * 500.0, BossFx.shot_hue(fx_id(), "crow"), anim):
						continue
					var flap := sin(anim * 22.0) * 12.0
					PaintFx.colored_polygon(_fx, PackedVector2Array([p2 + dv * 18.0, p2 + Vector2(-dv.y, dv.x) * 24.0 + Vector2(0, -flap), p2 - dv * 14.0, p2 - Vector2(-dv.y, dv.x) * 24.0 + Vector2(0, -flap)]), Color("#141018"))
					PaintFx.circle(_fx, p2 + dv * 10.0, 3.0, Color("#ff5a3a"))
			"fire":
				var fx := float(hz.x)
				var br := BossFx.row(fx_id(), "broom_fire")
				if not br.is_empty():
					var bf := BossFx.frame_loop(br, "loop", anim + fx * 0.01, 10.0)
					if float(hz.t) < 0.35:
						bf = BossFx.frame_k(br, "out", 1.0 - float(hz.t) / 0.35)
					BossFx.draw(_fx, fx_id(), "broom_fire", bf, Vector2(fx, g + 6.0), 62.0)
					continue
				var fh := 26.0 + 10.0 * sin(anim * 18.0 + float(hz.x))
				PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(fx - 14, g), Vector2(fx, g - fh), Vector2(fx + 14, g)]), Color(1.0, 0.55, 0.15, clampf(float(hz.t) * 2.0, 0.0, 0.9)))
	# telegraphs of the forms (none once she is down: a telegraph left from a
	# wind-up she died in stayed on screen through her finisher, 2026-12-01)
	match st if not dead else "":
		"stomp_w":
			var k := 1.0 - clampf(t / maxf(stat("stomp_wind"), 0.01), 0.0, 1.0)
			var th2 := threat_col(t)
			_fx.draw_set_transform(Vector2(tx, g - 4.0), 0.0, Vector2(1.0, 0.25))
			PaintFx.circle(_fx, Vector2.ZERO, stat("stomp_r") * (0.5 + 0.5 * k), Color(th2, zone_fill(k)))
			PaintFx.arc(_fx, Vector2.ZERO, stat("stomp_r"), 0.0, TAU, 28, th2, 12.0)
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"kick_w", "run_w":
			var th3 := threat_col(t)
			var len := stat("kick_len") if st == "kick_w" else 420.0
			var hgt := stat("kick_h") if st == "kick_w" else stat("run_leg_h")
			var x0 := position.x + face * stat("legs_span") * 0.3
			var zr := Rect2(minf(x0, x0 + face * len), g - hgt, len, hgt)
			PaintFx.rect(_fx, zr, Color(th3, 0.25))
			PaintFx.rect(_fx, zr, th3, false, 4.0)
			for i in 3:
				var ax := x0 + face * (60.0 + i * 70.0 + 16.0 * sin(anim * 9.0))
				PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(ax, g - hgt * 0.5 - 16), Vector2(ax + face * 26.0, g - hgt * 0.5), Vector2(ax, g - hgt * 0.5 + 16)]), th3)
		"dive_w":
			var th4 := threat_col(t)
			var ex2 := edge_x(v, dive_side)
			var band := Rect2(minf(ex2, ex2 - dive_side * 220.0), dive_y - stat("stupa_h"), 220.0, stat("stupa_h"))
			PaintFx.rect(_fx, band, Color(th4, 0.35))
			PaintFx.rect(_fx, band, th4, false, 4.0)
			for i in 3:
				var ax2 := ex2 - dive_side * (40.0 + i * 56.0 + 18.0 * sin(anim * 8.0))
				var cy := dive_y - stat("stupa_h") * 0.5
				PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(ax2, cy - 22), Vector2(ax2 - dive_side * 34.0, cy), Vector2(ax2, cy + 22)]), th4)
		"pound_w":
			var th5 := threat_col(t)
			_fx.draw_set_transform(Vector2(tx, g - 4.0), 0.0, Vector2(1.0, 0.25))
			PaintFx.circle(_fx, Vector2.ZERO, 70.0, Color(th5, 0.4))
			PaintFx.arc(_fx, Vector2.ZERO, 70.0, 0.0, TAU, 28, th5, 12.0)
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"sweep_w":
			var th6 := threat_col(t)
			PaintFx.rect(_fx, Rect2(v.position.x, g - stat("sweep_y") - 40.0, v.size.x, 50.0), Color(th6, 0.12))
			PaintFx.line(_fx, Vector2(v.position.x, g - stat("sweep_y") - 40.0), Vector2(v.end.x, g - stat("sweep_y") - 40.0), th6, 3.0)
	# waves (pestle, pound) use LairBoss's shapes
	var only_waves := hazards.filter(func(hz: Dictionary) -> bool: return hz.kind == "wave")
	for hz: Dictionary in only_waves:
		var wx := float(hz.x)
		var wh := stat("wave_h")
		var wr := BossFx.row(fx_id(), "pestle_wave")
		if not wr.is_empty():
			var wf := BossFx.frame_loop(wr, "loop", anim, 10.0)
			if float(hz.t) < 0.3:
				wf = BossFx.frame_k(wr, "out", 1.0 - float(hz.t) / 0.3)
			BossFx.draw(_fx, fx_id(), "pestle_wave", wf, Vector2(wx, g + 6.0), wh * 2.2, 0.0, int(hz.dir) < 0)
			continue
		PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(wx - stat("wave_w") * int(hz.dir), g), Vector2(wx, g - wh), Vector2(wx + stat("wave_w") * 0.6 * int(hz.dir), g)]), Color(0.55, 0.45, 0.3, 0.9))
		PaintFx.polyline(_fx, PackedVector2Array([Vector2(wx - stat("wave_w") * int(hz.dir), g), Vector2(wx, g - wh), Vector2(wx + stat("wave_w") * 0.6 * int(hz.dir), g)]), INK, 3.0)
	# leg health over the hut
	if mode == "hut" and not dead and st not in ["hut_enter", "collapse"]:
		for li in 2:
			var side := (1.0 if li == 1 else -1.0) * float(face)
			var bx := position.x + side * stat("hut_w") * 0.2 - 30.0
			var by := g - stat("leg_len") - 18.0
			PaintFx.rect(_fx, Rect2(bx, by, 60.0, 7.0), Color(0, 0, 0, 0.7))
			PaintFx.rect(_fx, Rect2(bx, by, 60.0 * legs[li] / maxf(stat("leg_hp"), 1.0), 7.0), Color("#ffb347"))

# ---------------- Навья стадия «Навья Яга» ----------------

## Seconds left of the hut's foot coming down (drawn), and the sweep's start x.
var foot_t: float = 0.0
var sweep_x0: float = 0.0

func navi_plugged() -> bool:
	return true

func _on_stage_enter(_k: int) -> void:
	if mode != "stupa":
		mode = "stupa"
		_apply_form()
	position.y = ground()
	vel = Vector2.ZERO
	foot_t = 0.0

func _stage_face_locked() -> bool:
	return st in ["nv_sweep", "nv_turn"]

func _stage_begin(id: String, hp_pos: Vector2) -> void:
	match id:
		"yaga_n_hut_call":
			tx = hp_pos.x
		"yaga_n_broom_ring":
			dive_side = -1 if position.x < view_rect().get_center().x else 1

func _stage_windup(_dt: float, hp_pos: Vector2) -> void:
	match String(stage_move.get("id", "")):
		"yaga_n_hut_call":
			tx = hp_pos.x
		"yaga_n_broom_ring":
			var v := view_rect()
			var lowp := Vector2(edge_x(v, dive_side) - dive_side * 100.0, ground() - stat("sweep_y"))
			vel = (lowp - position) * 4.0
			face = -dive_side

func _stage_fire(id: String, hp_pos: Vector2) -> void:
	match id:
		"yaga_n_hut_call":
			ng_n = int(nvv("stomps"))
			st = "nv_lock"
			t = maxf(nvv("warn"), stat("min_windup"))
		"yaga_n_broom_ring":
			ng_n = int(nvv("sweeps"))
			sweep_x0 = position.x
			st = "nv_sweep"
			t = 3.0
		"yaga_n_cauldron":
			var from := Vector2(position.x + face * 110.0, ground() - 70.0)
			_flasks(from, hp_pos, int(nvv("flasks")), stat("brew_gap") * nvv("fan"), nvv("dmg_flask"))
			_crows(hp_pos, int(nvv("crows")), nvv("dmg_crow"))
			_rest(stat("crow_warn"))
		_:
			_rest(0.0)

func _stage_tick(dt: float, hp_pos: Vector2) -> void:
	var g := ground()
	var v := view_rect()
	match st:
		"nv_track":
			vel = Vector2.ZERO
			tx = hp_pos.x
			if t <= 0.0:
				st = "nv_lock"
				t = maxf(nvv("warn"), stat("min_windup"))
		"nv_lock":
			vel = Vector2.ZERO
			if t <= 0.0:
				foot_t = stat("stomp_act")
				fx_burst("stomp_dust", Vector2(tx, g + 10.0), "", BossFx.FOOT, nvv("w") * 1.3)
				if absf(hp_pos.x - tx) < nvv("w") / 2.0 + Player.W / 2.0 and hp_pos.y > g - stat("stomp_h") and _hero_open():
					hurt_hero(nv_dmg("dmg"), Hit.Kind.STRIKE)
				if world:
					world.add_shake(stat("stomp_shake"))
				ng_n -= 1
				st = "nv_stomp"
				t = stat("stomp_act")
		"nv_stomp":
			vel = Vector2.ZERO
			if t <= 0.0:
				if ng_n > 0:
					st = "nv_track"
					t = nvv("gap")
				else:
					_rest(0.0)
		"nv_sweep":
			vel = Vector2(-dive_side * nvv("sweep_speed"), 0.0)
			position.y = g - stat("sweep_y")
			_body_hit(hp_pos, nvv("dmg"))
			var d := absf(position.x - sweep_x0)
			if fmod(d, nvv("trail_on") + nvv("trail_off")) < nvv("trail_on") and int(st_t / 0.06) != int((st_t - dt) / 0.06):
				hazards.append({ "kind": "fire", "x": position.x, "t": nvv("trail_time"), "hit": false })
			if (dive_side > 0 and position.x < v.position.x + 80.0) or (dive_side < 0 and position.x > v.end.x - 80.0) or t <= 0.0:
				vel = Vector2.ZERO
				ng_n -= 1
				if ng_n > 0:
					dive_side = -dive_side
					face = -dive_side
					st = "nv_turn"
					t = nvv("sweep_gap")
				else:
					st = "nv_land"
					t = 2.0
		"nv_turn":
			vel = Vector2.ZERO
			if t <= 0.0:
				sweep_x0 = position.x
				st = "nv_sweep"
				t = 3.0
		"nv_land":
			var spot := Vector2(position.x, g)
			vel = (spot - position) * 6.0
			if position.distance_to(spot) < 6.0 or t <= 0.0:
				position = spot
				vel = Vector2.ZERO
				_rest(0.0)
		_:
			_rest(0.0)

func _stage_hazards(dt: float, hp_pos: Vector2) -> void:
	foot_t -= dt
	_tick_hazards(dt, hp_pos)
	_tick_puddles(dt, hp_pos)

func _draw_stage_fx(c: CanvasItem) -> void:
	var g := ground()
	var v := view_rect()
	var glow: Color = stage_look.get("glow", Color.WHITE)
	var id := String(stage_move.get("id", ""))
	# Избушка: the chicken-foot shadow under the hero, then the foot
	var hut := (st == "nv_w" and id == "yaga_n_hut_call") or st in ["nv_track", "nv_lock", "nv_stomp"]
	if hut:
		var locked := st == "nv_lock"
		var th := threat_col(t) if locked else Color(glow, 0.8)
		var hw := nvv("w") / 2.0
		c.draw_set_transform(Vector2(tx, g - 4.0), 0.0, Vector2(1.0, 0.28))
		PaintFx.circle(c, Vector2.ZERO, hw + 6.0, Color(0.02, 0.01, 0.03, 0.7))
		PaintFx.circle(c, Vector2.ZERO, hw, Color(th, 0.55 if locked else 0.3))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for k in 3:
			var toe := Vector2(-0.8 + k * 0.8, -1.0).normalized() * hw * 0.9
			PaintFx.line(c, Vector2(tx, g - 4.0), Vector2(tx + toe.x, g - 4.0 + toe.y * 0.28), th, 6.0)
	if foot_t > 0.0 or st == "nv_lock":
		var k2 := 1.0 if foot_t > 0.0 else 1.0 - clampf(t / maxf(nvv("warn"), 0.01), 0.0, 1.0)
		var top := v.position.y - 40.0
		var fy := g if foot_t > 0.0 else lerpf(top, g - 150.0, k2 * k2)
		var lc := Color("#c98a2e")
		PaintFx.line(c, Vector2(tx + 30.0, top), Vector2(tx, fy - 40.0), INK, 34.0)
		PaintFx.line(c, Vector2(tx + 30.0, top), Vector2(tx, fy - 40.0), lc, 24.0)
		for k in 3:
			var toe2 := Vector2(tx - 50.0 + k * 50.0, fy - 6.0)
			PaintFx.line(c, Vector2(tx, fy - 40.0), toe2, INK, 16.0)
			PaintFx.line(c, Vector2(tx, fy - 40.0), toe2, lc.darkened(0.2), 9.0)
	# Помело-круг: stripes at both edges at the broom's height
	if (st == "nv_w" and id == "yaga_n_broom_ring") or st == "nv_turn":
		var th2 := threat_col(t)
		var y := g - stat("sweep_y") - 40.0
		for side: int in [-1, 1]:
			var ex := edge_x(v, side)
			var band := Rect2(minf(ex, ex - side * 260.0), y, 260.0, 50.0)
			PaintFx.rect(c, band, Color(th2, 0.35))
			PaintFx.rect(c, band, INK, false, 6.0)
			PaintFx.rect(c, band, th2, false, 3.0)
	# Котёл: the glowing cauldron she stirs; the edges glow where crows come in
	if st == "nv_w" and id == "yaga_n_cauldron":
		var cp := Vector2(position.x + face * 110.0, g)
		var k3 := 1.0 - clampf(t / maxf(nvv("wind"), 0.01), 0.0, 1.0)
		PaintFx.circle(c, cp + Vector2(0, -60), 70.0 + 20.0 * k3, Color(glow, 0.25))
		PaintFx.colored_polygon(c, PackedVector2Array([cp + Vector2(-60, -70), cp + Vector2(60, -70), cp + Vector2(44, -6), cp + Vector2(-44, -6)]), INK)
		PaintFx.colored_polygon(c, PackedVector2Array([cp + Vector2(-52, -66), cp + Vector2(52, -66), cp + Vector2(38, -12), cp + Vector2(-38, -12)]), Color("#2a2a34"))
		c.draw_set_transform(cp + Vector2(0, -68), 0.0, Vector2(1.0, 0.3))
		PaintFx.circle(c, Vector2.ZERO, 50.0, Color("#7dff6a").lerp(glow, 0.4))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var sp := cp + Vector2(cos(anim * 6.0) * 30.0, -70.0)
		PaintFx.line(c, sp, sp + Vector2(-face * 30.0, -90.0), INK, 10.0)
		PaintFx.line(c, sp, sp + Vector2(-face * 30.0, -90.0), Color("#9a7a4a"), 5.0)
		for i in int(nvv("crows")):
			var side2 := 1 if i % 2 == 0 else -1
			var ey := v.position.y + 120.0 + i * 70.0
			var ex2 := edge_x(v, side2) - side2 * 26.0
			PaintFx.circle(c, Vector2(ex2, ey), 26.0, Color(threat_col(t), 0.25 + 0.4 * k3))
			PaintFx.arc(c, Vector2(ex2, ey), 26.0, 0.0, TAU, 20, threat_col(t), 4.0)
