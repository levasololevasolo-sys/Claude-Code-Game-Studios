## Кикимора Болотная, boss of Топь (design/gdd/boss-fights.md §3.1): three
## different fights on LairBoss's cycle.
## - Phase 1 «Прядильщица»: LairBoss's own attacks (clods, pendulums, lunge).
## - Phase 2 «Под водой»: the bog rises (LairBoss water) and she dives. A
##   ripple hunts the hero across the water (p2_hunt_*), stops under him with a
##   green ring (p2_mark_t, the telegraph), and she bursts out grabbing
##   (p2_grab_r, reaches p2_reach up: low platforms are not safe, high ones
##   are). Then she stands in the water p2_open_t s: the window. Under water
##   she cannot be hit. Every p2_wave_every surfacing she adds a bog wave.
## - Phase 3 «Кудель»: the water drains, she climbs to the vault and hangs
##   upside down on her threads. Strands: glowing threads from her down to the
##   floor at and around the hero (p3_strand_warn), then a cutting pulse runs
##   down each. Every p3_drop_every s the threads snap: a shadow under her,
##   she falls (hits under her) and lies p3_open_t s, the window; then climbs back.
## - Навья стадия «Омутница» (виток 3+, design/gdd/navi-turns.md §3.6): she
##   comes down to the floor in the Навь tint; Омут (the water rises over a
##   green spiral, it pulls the hero toward her, two volleys of clods),
##   Тростниковый частокол (kudel columns march in from both edges to a safe gap
##   at the hero), Утянуть (a ripple hunts the hero, locks white, she bursts out
##   and stays stuck, open). Numbers: navi.json boss_stages.kikimora.
## Numbers: bosses.json "kikimora" (p2_*, p3_*).
class_name KikimoraBoss
extends LairBoss

## Surfacings so far in phase 2 (every p2_wave_every-th adds a wave).
var surfacings: int = 0
## Phase 3 timer to the next drop and the hang height (world y of her feet anchor).
var drop_t: float = 0.0
var hang_y: float = 0.0
## Ripple x (phase 2 under water).
var rip_x: float = 0.0
## Омутница: seconds of the whirl left (water up, the pull) and the volleys left.
var whirl_t: float = 0.0
var nv_n: int = 0

# ---------------- pure helpers (unit-tested) ----------------

## The ripple's next x: toward `hx` by at most speed·dt. Pure.
static func ripple_step(x: float, hx: float, speed: float, dt: float) -> float:
	return move_toward(x, hx, speed * dt)

## True when the burst at `x` catches a hero at `hp`: within r sideways and no
## higher than `reach` above the floor. Pure.
static func grab_hits(x: float, hp: Vector2, ground_y: float, r: float, reach: float) -> bool:
	return absf(hp.x - x) < r and hp.y > ground_y - reach

## Strand xs: the hero's x and ±gap around it, kept inside the room. Pure.
static func strand_xs(hx: float, n: int, gap: float, room_w: float, edge: float) -> Array[float]:
	var out: Array[float] = []
	for i in n:
		var k := (i + 1) / 2 * (1 if i % 2 == 1 else -1)
		var x := hx + float(k) * gap
		out.append(clampf(x, edge, room_w - edge) if room_w > 0.0 else x)
	return out

# ---------------- hooks ----------------

func water_target() -> float:
	if in_stage():
		var winding := st == "nv_w" and String(stage_move.get("id", "")) == "kik_n_whirl"
		return nvv("water_h") if whirl_t > 0.0 or winding else 0.0
	if phase >= 3:
		return 0.0
	return super()

func _move(dt: float) -> void:
	if in_stage() and _drowning():
		position.y = ground()
		return
	if st in ["hang", "climb", "strand_w", "drop_w"] and phase >= 3:
		position += vel * dt
		return
	if st in ["under", "surface_w", "dive"]:
		position.x = rip_x if st != "dive" else position.x
		position.y = ground()
		return
	super(dt)

func hurt_rect() -> Rect2:
	if in_stage() and _drowning():
		return Rect2(-100000.0, -100000.0, 1.0, 1.0)
	if st in ["under", "surface_w", "dive"] and phase == 2:
		return Rect2(-100000.0, -100000.0, 1.0, 1.0)
	if phase >= 3 and st in ["hang", "climb", "strand_w", "drop_w"]:
		return Rect2(position.x - w / 2.0, position.y, w, h)
	return super()

func contact_damage() -> float:
	if in_stage() and _drowning():
		return 0.0
	if touch_off(st):
		return 0.0
	return super()

## States in which touching Кикимора costs nothing: she is under the water or on
## the ceiling, sinking (dive: a fade with no wind-up), or lying open to be hit
## (open, down). Balance pass 7: dive and down killed the honest bot unwarned.
const TOUCH_OFF: Array[String] = ["under", "surface_w", "hang", "climb", "strand_w", "drop_w", "dive", "open", "down"]

## True when a body touch in state `state` deals no damage (TOUCH_OFF).
static func touch_off(state: String) -> bool:
	return state in TOUCH_OFF

func _enter_rage() -> void:
	super()
	rotation = 0.0
	modulate.a = 1.0
	if phase == 2:
		surfacings = 0
	elif phase >= 3:
		hazards.clear()
		drop_t = stat("p3_drop_every")

func _dead_tick(dt: float) -> void:
	rotation = 0.0
	modulate.a = 1.0
	position.y = move_toward(position.y, ground(), Tune.f("max_fall") * dt)
	super(dt)

# ---------------- the cycle ----------------

func think(dt: float, hp_pos: Vector2) -> void:
	if navi_think(dt, hp_pos):
		return
	# NG+ moves (artifacts-and-secrets §3.7) run on the base cycle in every phase
	if st.begins_with("ng_"):
		super(dt, hp_pos)
		return
	if phase == 2 and st != "roar" and not st.begins_with("summon"):
		_think_under(dt, hp_pos)
		return
	if phase >= 3 and st != "roar" and not st.begins_with("summon"):
		_think_kudel(dt, hp_pos)
		return
	super(dt, hp_pos)

func _think_under(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	line_t -= dt
	drain_t -= dt
	match st:
		"dive":
			vel.x = 0.0
			modulate.a = clampf(t / maxf(stat("p2_dive_t"), 0.01), 0.0, 1.0)
			if t <= 0.0:
				st = "under"
				t = stat("p2_hunt_time") / fast()
				rip_x = position.x
		"under":
			modulate.a = 0.0
			rip_x = ripple_step(rip_x, hp_pos.x, stat("p2_hunt_speed") * fast(), dt)
			if room_w > 0.0:
				rip_x = clampf(rip_x, 60.0, room_w - 60.0)
			if t <= 0.0 or absf(rip_x - hp_pos.x) < 8.0:
				attack_log.append("grab")
				st = "surface_w"
				t = windup(stat("p2_mark_t"), fast(), stat("min_windup"))
		"surface_w":
			# the drawn sheet shows only her head top and eye above the bog:
			# that is the grab warning, so it shows in full (code look: faint)
			modulate.a = 1.0 if art_skin else 0.15
			if t <= 0.0:
				st = "surface"
				t = stat("p2_surface_t")
				modulate.a = 1.0
				position.x = rip_x
				if grab_hits(rip_x, hp_pos, ground(), stat("p2_grab_r") + Player.W / 2.0, stat("p2_reach")) and _hero_open():
					hurt_hero(stat("dmg") * stat("p2_grab_dmg_mult"), Hit.Kind.STRIKE)
				if world:
					world.add_shake(stat("p2_burst_shake"))
				surfacings += 1
				if surfacings % int(stat("p2_wave_every")) == 0:
					for d: int in [-1, 1]:
						hazards.append({ "kind": "wave", "x": position.x + d * w * 0.5, "dir": d, "t": stat("wave_life"), "hit": false })
		"surface":
			modulate.a = 1.0
			if t <= 0.0:
				st = "open"
				t = stat("p2_open_t")
		"open":
			vel.x = 0.0
			face = int(signf(hp_pos.x - position.x)) if hp_pos.x != position.x else face
			if t <= 0.0:
				if not summon_queue.is_empty():
					st = "summon_w"
					t = windup(stat("summon_wind"), fast(), stat("min_windup"))
				elif ng_pick(hp_pos):
					pass
				elif surfacings % 2 == 1:
					attack_log.append("throw")
					_throw(hp_pos)
					st = "dive"
					t = stat("p2_dive_t") + 0.4
				else:
					st = "dive"
					t = stat("p2_dive_t")
		_:
			st = "dive"
			t = stat("p2_dive_t")
	_tick_water(dt)
	_tick_hazards(dt, hp_pos)

func _think_kudel(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	line_t -= dt
	var top := ground() - stat("p3_hang_h")
	match st:
		"climb":
			rotation = PI
			vel = Vector2(0.0, -stat("p3_climb_speed"))
			if position.y <= top:
				position.y = top
				vel = Vector2.ZERO
				st = "hang"
				t = stat("p3_strand_every") * 0.5
		"hang":
			rotation = PI
			vel = Vector2(signf(hp_pos.x - position.x) * stat("p3_crawl_speed") if absf(hp_pos.x - position.x) > 40.0 else 0.0, 0.0)
			drop_t -= dt
			if drop_t <= 0.0:
				attack_log.append("drop")
				st = "drop_w"
				t = windup(stat("p3_drop_warn"), fast(), stat("min_windup"))
			elif t <= 0.0:
				attack_log.append("strands")
				st = "strand_w"
				t = 0.3
				var xs := strand_xs(hp_pos.x, int(stat("p3_strand_n")), stat("p3_strand_gap"), room_w, 60.0)
				for x in xs:
					hazards.append({ "kind": "strand", "x": x, "t": 0.0, "warn": windup(stat("p3_strand_warn"), fast(), stat("min_windup")), "hit": false })
		"strand_w":
			vel = Vector2.ZERO
			if t <= 0.0:
				st = "hang"
				t = stat("p3_strand_every") / fast()
		"drop_w":
			vel = Vector2.ZERO
			if t <= 0.0:
				st = "drop"
				rotation = 0.0
				position.y += h
				vel = Vector2.ZERO
		"drop":
			rotation = 0.0
			if on_ground():
				if absf(hp_pos.x - position.x) < stat("p3_drop_r") + Player.W / 2.0 and hp_pos.y > ground() - h and _hero_open():
					hurt_hero(stat("dmg") * stat("p3_drop_dmg_mult"), Hit.Kind.STRIKE)
				if world:
					world.add_shake(stat("p3_drop_shake"))
				st = "down"
				t = stat("p3_open_t")
		"down":
			rotation = 0.0
			vel = Vector2.ZERO
			if t <= 0.0:
				drop_t = stat("p3_drop_every")
				if not summon_queue.is_empty():
					st = "summon_w"
					t = windup(stat("summon_wind"), fast(), stat("min_windup"))
				else:
					st = "climb"
					position.y -= h
		_:
			st = "climb"
			position.y -= h
	_tick_water(dt)
	_tick_kudel_hazards(dt, hp_pos)

func _rest(extra: float) -> void:
	super(extra)
	if in_stage():
		return
	if phase == 2:
		st = "dive"
		t = stat("p2_dive_t")
	elif phase >= 3:
		if st != "climb" and rotation == 0.0:
			position.y -= h
		st = "climb"

func _tick_kudel_hazards(dt: float, hp_pos: Vector2) -> void:
	var g := ground()
	for hz: Dictionary in hazards:
		if hz.kind != "strand":
			continue
		var was := float(hz.t)
		hz.t = float(hz.t) + dt
		var warn := float(hz.warn)
		if was < warn + stat("p3_cut_t") and float(hz.t) >= warn + stat("p3_cut_t"):
			fx_burst("spindle", Vector2(float(hz.x), g - 20.0), "hit", BossFx.MID, 90.0)
		# the cut runs down the strand in p3_cut_t s: it hits where it is now
		if not hz.hit and hz.t > warn and hz.t < warn + stat("p3_cut_t") \
				and absf(hp_pos.x - float(hz.x)) < stat("p3_strand_w") / 2.0 + Player.W / 2.0 and _hero_open():
			var k := (float(hz.t) - warn) / stat("p3_cut_t")
			var cy := lerpf(position.y + h, g, k)
			if hp_pos.y > cy - 40.0 and hp_pos.y - Player.H < cy + 40.0:
				hz.hit = true
				hurt_hero(stat("dmg") * stat("p3_strand_dmg_mult"), Hit.Kind.PROJECTILE)
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool:
		return hz.kind != "strand" or float(hz.t) < float(hz.warn) + stat("p3_cut_t") + 0.15))
	_tick_hazards(dt, hp_pos)

## What the fight shows now (boss check screenshots).
func check_moment() -> String:
	if in_stage():
		return stage_moment()
	if phase == 2:
		if st == "surface_w":
			return "warn"
		if st == "under":
			return "attack"
		if st == "open":
			return "open"
	if phase >= 3:
		if st == "down":
			return "open"
		if st == "drop_w":
			return "warn"
		if hazards.any(func(hz: Dictionary) -> bool: return hz.kind == "strand" and float(hz.t) > float(hz.warn)):
			return "attack"
	if st.ends_with("_w") and t < 0.3:
		return "warn"
	return ""

# ---------------- drawing ----------------

func _draw_fx() -> void:
	super()
	var g := ground()
	var eye := Color(String(stats.get("eye", "#c8f07a")))
	# phase 2: the ripple and the green ring of the burst
	if st in ["under", "surface_w"]:
		var wy := g - water
		if not BossFx.draw(_fx, fx_id(), "ripple", BossFx.frame_loop(BossFx.row(fx_id(), "ripple"), "", anim, 6.0),
				Vector2(rip_x, wy), 70.0, 0.0, false, BossFx.MID):
			for i in 3:
				var k := fmod(anim * 1.5 + i / 3.0, 1.0)
				_fx.draw_set_transform(Vector2(rip_x, wy), 0.0, Vector2(1.0, 0.3))
				PaintFx.arc(_fx, Vector2.ZERO, 20.0 + 50.0 * k, 0.0, TAU, 24, Color(0.75, 1.0, 0.6, 0.8 * (1.0 - k)), 4.0)
				_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		PaintFx.circle(_fx, Vector2(rip_x + 8.0, wy - 6.0), 6.0, eye)
		if st == "surface_w":
			var th := threat_col(t)
			var r := stat("p2_grab_r")
			var kk := 1.0 - clampf(t / maxf(stat("p2_mark_t"), 0.01), 0.0, 1.0)
			_fx.draw_set_transform(Vector2(rip_x, wy), 0.0, Vector2(1.0, 0.3))
			PaintFx.circle(_fx, Vector2.ZERO, r * (0.4 + 0.6 * kk), Color(th, zone_fill(kk)))
			PaintFx.arc(_fx, Vector2.ZERO, r, 0.0, TAU, 32, th, 10.0)
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			PaintFx.rect(_fx, Rect2(rip_x - r, g - stat("p2_reach"), r * 2.0, stat("p2_reach") - water), Color(th, 0.12))
	# phase 3: her threads to the vault, the strands and the drop shadow
	if phase >= 3 and not dead and st in ["hang", "climb", "strand_w", "drop_w"]:
		var vt := position.y - 400.0
		for i in 3:
			PaintFx.line(_fx, Vector2(position.x - 20.0 + i * 20.0, vt), Vector2(position.x - 10.0 + i * 10.0, position.y + 10.0), Color(0.85, 0.95, 0.8, 0.7), 2.0)
	for hz: Dictionary in hazards:
		if hz.kind != "strand":
			continue
		var x := float(hz.x)
		var warn := float(hz.warn)
		var top := position.y + h * 0.8
		if float(hz.t) < warn:
			var th2 := threat_col(warn - float(hz.t))
			var k2 := float(hz.t) / warn
			PaintFx.line(_fx, Vector2(position.x, top), Vector2(x, g), Color(th2, 0.35 + 0.5 * k2), 2.0 + 3.0 * k2)
			PaintFx.circle(_fx, Vector2(x, g - 4.0), 8.0 + 8.0 * k2, Color(th2, 0.7))
		else:
			var k3 := clampf((float(hz.t) - warn) / stat("p3_cut_t"), 0.0, 1.0)
			var cy := lerpf(top, g, k3)
			var cx := lerpf(position.x, x, k3)
			PaintFx.line(_fx, Vector2(position.x, top), Vector2(x, g), Color(0.9, 1.0, 0.8, 0.9), 3.0)
			# the spindle slides down the thread (the painted one when there is art)
			var dir := Vector2(x, g) - Vector2(position.x, top)
			if not BossFx.draw_shot(_fx, fx_id(), "spindle", BossFx.frame_loop(BossFx.row(fx_id(), "spindle"), "fly", anim),
					Vector2(cx, cy), 64.0, dir.angle(), false, BossFx.MID, dir.normalized() * 600.0, BossFx.shot_hue(fx_id(), "spindle"), anim):
				PaintFx.circle(_fx, Vector2(cx, cy), 16.0, Color(0.8, 1.0, 0.5, 0.9))
				PaintFx.circle(_fx, Vector2(cx, cy), 8.0, Color.WHITE)
	if st == "drop_w":
		var th3 := threat_col(t)
		var kk2 := 1.0 - clampf(t / maxf(stat("p3_drop_warn"), 0.01), 0.0, 1.0)
		_fx.draw_set_transform(Vector2(position.x, g - 4.0), 0.0, Vector2(1.0, 0.25))
		PaintFx.circle(_fx, Vector2.ZERO, stat("p3_drop_r") * (0.5 + 0.5 * kk2), Color(th3, zone_fill(kk2)))
		PaintFx.arc(_fx, Vector2.ZERO, stat("p3_drop_r"), 0.0, TAU, 28, th3, 12.0)
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if st in ["open", "down"]:
		var pk := 0.6 + 0.4 * sin(anim * 8.0)
		PaintFx.arc(_fx, center(), w * 0.9, 0.0, TAU, 32, Color(1.0, 0.95, 0.5, 0.5 * pk), 4.0)

# ---------------- Навья стадия «Омутница» ----------------

func navi_plugged() -> bool:
	return true

## True while she is under the water for Утянуть (unhittable, no touch).
func _drowning() -> bool:
	return st == "nv_w" and String(stage_move.get("id", "")) == "kik_n_drown"

func _on_stage_enter(_k: int) -> void:
	rotation = 0.0
	modulate.a = 1.0
	position.y = ground()
	whirl_t = 0.0
	nv_n = 0

func _stage_begin(id: String, hp_pos: Vector2) -> void:
	if id == "kik_n_drown":
		rip_x = hp_pos.x
		t = maxf(t, nvv("lock") + stat("min_windup"))

func _stage_windup(dt: float, hp_pos: Vector2) -> void:
	match String(stage_move.get("id", "")):
		"kik_n_whirl":
			# the sign: the water rises over the spiral during the wind-up
			water = move_toward(water, nvv("water_h"), nvv("water_h") / maxf(nvv("wind"), 0.1) * dt)
		"kik_n_drown":
			modulate.a = 0.15
			if t > maxf(nvv("lock"), stat("min_windup")):
				rip_x = ripple_step(rip_x, hp_pos.x, stat("p2_hunt_speed") * fast(), dt)
				if room_w > 0.0:
					rip_x = clampf(rip_x, 60.0, room_w - 60.0)

func _stage_fire(id: String, hp_pos: Vector2) -> void:
	match id:
		"kik_n_whirl":
			whirl_t = nvv("time")
			nv_n = int(nvv("volleys"))
			st = "nv_whirl"
			t = nvv("volley_gap") * 0.5
		"kik_n_reeds":
			var edge := stat("pend_edge")
			var half := nvv("safe_w") / 2.0 + nvv("w") / 2.0
			var meet := hp_pos.x
			if room_w > 0.0:
				meet = clampf(meet, edge + half, room_w - edge - half)
			var n := int(nvv("n_side"))
			for side: int in [-1, 1]:
				for i in n:
					var x := meet + side * (half + nvv("gap") * i)
					if room_w > 0.0 and (x < edge or x > room_w - edge):
						continue
					hazards.append({ "kind": "pend", "x": x, "t": -nvv("step_t") * (n - 1 - i), "hit": false,
						"warn": maxf(nvv("warn"), stat("min_windup")), "act": nvv("act"), "w": nvv("w"), "dmgk": nvv("dmg") })
			st = "nv_reeds"
			t = nvv("step_t") * (n - 1) + nvv("warn") + nvv("act")
		"kik_n_drown":
			modulate.a = 1.0
			position.x = rip_x
			var g := ground()
			if absf(hp_pos.x - rip_x) < nvv("burst_w") / 2.0 + Player.W / 2.0 and hp_pos.y > g - nvv("burst_h") and _hero_open():
				hurt_hero(nv_dmg("dmg"), Hit.Kind.STRIKE)
			if world:
				world.add_shake(stat("p2_burst_shake"))
			st = "nv_stuck"
			t = nvv("stuck")
		_:
			_rest(0.0)

func _stage_tick(dt: float, hp_pos: Vector2) -> void:
	vel.x = 0.0
	match st:
		"nv_whirl":
			whirl_t -= dt
			_whirl_pull(dt)
			if t <= 0.0:
				if nv_n > 0:
					nv_n -= 1
					var keep: Variant = stats.get("throw_n")
					stats["throw_n"] = [int(nvv("volley_n"))]
					var before := hazards.size()
					_throw(hp_pos)
					stats["throw_n"] = keep
					for i in range(before, hazards.size()):
						hazards[i]["dmgk"] = nvv("dmg_clod")
					t = nvv("volley_gap")
				elif whirl_t <= 0.0:
					whirl_t = 0.0
					_rest(0.0)
				else:
					t = 0.1
		"nv_reeds", "nv_stuck":
			if t <= 0.0:
				_rest(0.0)
		_:
			_rest(0.0)

## Омут: the hero in the water is pulled toward her at `pull` px/s.
func _whirl_pull(dt: float) -> void:
	var p := hero()
	if p == null or p.dead or water <= 1.0 or p.position.y < ground() - water:
		return
	var d := position.x - p.position.x
	if absf(d) > w * 0.5:
		p.position.x += signf(d) * minf(nvv("pull") * dt, absf(d))

func _draw_stage_fx(c: CanvasItem) -> void:
	var g := ground()
	var glow: Color = stage_look.get("glow", Color.WHITE)
	var id := String(stage_move.get("id", ""))
	# Омут: a green spiral turning on the water at her feet
	if (st == "nv_w" and id == "kik_n_whirl") or st == "nv_whirl":
		var wy := g - water
		var th := threat_col(t) if st == "nv_w" else Color(0.55, 1.0, 0.6)
		c.draw_set_transform(Vector2(position.x, wy), 0.0, Vector2(1.0, 0.3))
		var pts := PackedVector2Array()
		for i in 60:
			var a := i * 0.32 + anim * 4.0
			pts.append(Vector2(cos(a), sin(a)) * (12.0 + i * 4.2))
		PaintFx.polyline(c, pts, Color(0.02, 0.04, 0.03, 0.85), 10.0)
		PaintFx.polyline(c, pts, th, 5.0)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Частокол: kudel threads glow at both edges in the wind-up
	if st == "nv_w" and id == "kik_n_reeds":
		var th2 := threat_col(t)
		var edge := stat("pend_edge")
		var rx := room_w if room_w > 0.0 else position.x + 900.0
		for x: float in [edge + 10.0, rx - edge - 10.0]:
			for j in 3:
				var ox := (j - 1) * 14.0 + sin(anim * 5.0 + j) * 4.0
				PaintFx.line(c, Vector2(x + ox, stat("pend_top")), Vector2(x + ox, g), Color(0.02, 0.02, 0.02, 0.8), 6.0)
				PaintFx.line(c, Vector2(x + ox, stat("pend_top")), Vector2(x + ox, g), th2, 3.0)
	# Утянуть: the ripple hunting the hero, white once it locks, the burst column
	if st == "nv_w" and id == "kik_n_drown":
		var locked := t <= maxf(nvv("lock"), stat("min_windup"))
		var th3 := threat_col(t) if locked else Color(glow, 0.9)
		for i in 3:
			var k := fmod(anim * 1.5 + i / 3.0, 1.0)
			c.draw_set_transform(Vector2(rip_x, g - 4.0), 0.0, Vector2(1.0, 0.3))
			PaintFx.arc(c, Vector2.ZERO, 20.0 + 50.0 * k, 0.0, TAU, 24, Color(th3, 0.85 * (1.0 - k)), 5.0)
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if locked:
			var bw := nvv("burst_w")
			var r := Rect2(rip_x - bw / 2.0, g - nvv("burst_h"), bw, nvv("burst_h"))
			PaintFx.rect(c, r, Color(th3, 0.3))
			PaintFx.rect(c, r, Color(0.02, 0.02, 0.02, 0.9), false, 7.0)
			PaintFx.rect(c, r, th3, false, 4.0)
	if st == "nv_stuck":
		var pk := 0.6 + 0.4 * sin(anim * 8.0)
		PaintFx.arc(c, center(), w * 0.9, 0.0, TAU, 32, Color(1.0, 0.95, 0.5, 0.6 * pk), 5.0)
