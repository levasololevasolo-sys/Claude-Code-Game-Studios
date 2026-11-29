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
	if phase >= 3:
		return 0.0
	return super()

func _move(dt: float) -> void:
	if st in ["hang", "climb", "strand_w", "drop_w"] and phase >= 3:
		position += vel * dt
		return
	if st in ["under", "surface_w", "dive"]:
		position.x = rip_x if st != "dive" else position.x
		position.y = ground()
		return
	super(dt)

func hurt_rect() -> Rect2:
	if st in ["under", "surface_w", "dive"] and phase == 2:
		return Rect2(-100000.0, -100000.0, 1.0, 1.0)
	if phase >= 3 and st in ["hang", "climb", "strand_w", "drop_w"]:
		return Rect2(position.x - w / 2.0, position.y, w, h)
	return super()

func contact_damage() -> float:
	if st in ["under", "surface_w", "hang", "climb", "strand_w", "drop_w"]:
		return 0.0
	return super()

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
			modulate.a = 0.15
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
		hz.t = float(hz.t) + dt
		var warn := float(hz.warn)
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

func light_spots() -> Array[Vector4]:
	var out := super()
	var g := ground()
	if st in ["under", "surface_w"]:
		out.append(Vector4(rip_x, g - water, 90.0, 0.9))
	for hz: Dictionary in hazards:
		if hz.kind == "strand":
			out.append(Vector4(float(hz.x), (position.y + g) * 0.5, 70.0, 0.6))
	if phase >= 3 and st in ["hang", "strand_w", "drop_w"]:
		out.append(Vector4(position.x, position.y + h * 0.5, 120.0, 0.6))
	return out

func _draw_fx() -> void:
	super()
	var g := ground()
	var eye := Color(String(stats.get("eye", "#c8f07a")))
	# phase 2: the ripple and the green ring of the burst
	if st in ["under", "surface_w"]:
		var wy := g - water
		for i in 3:
			var k := fmod(anim * 1.5 + i / 3.0, 1.0)
			_fx.draw_set_transform(Vector2(rip_x, wy), 0.0, Vector2(1.0, 0.3))
			_fx.draw_arc(Vector2.ZERO, 20.0 + 50.0 * k, 0.0, TAU, 24, Color(0.75, 1.0, 0.6, 0.8 * (1.0 - k)), 4.0)
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_fx.draw_circle(Vector2(rip_x + 8.0, wy - 6.0), 6.0, eye)
		if st == "surface_w":
			var th := threat_col(t)
			var r := stat("p2_grab_r")
			var kk := 1.0 - clampf(t / maxf(stat("p2_mark_t"), 0.01), 0.0, 1.0)
			_fx.draw_set_transform(Vector2(rip_x, wy), 0.0, Vector2(1.0, 0.3))
			_fx.draw_circle(Vector2.ZERO, r * (0.4 + 0.6 * kk), Color(th, zone_fill(kk)))
			_fx.draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, th, 10.0)
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_fx.draw_rect(Rect2(rip_x - r, g - stat("p2_reach"), r * 2.0, stat("p2_reach") - water), Color(th, 0.12))
	# phase 3: her threads to the vault, the strands and the drop shadow
	if phase >= 3 and not dead and st in ["hang", "climb", "strand_w", "drop_w"]:
		var vt := position.y - 400.0
		for i in 3:
			_fx.draw_line(Vector2(position.x - 20.0 + i * 20.0, vt), Vector2(position.x - 10.0 + i * 10.0, position.y + 10.0), Color(0.85, 0.95, 0.8, 0.7), 2.0)
	for hz: Dictionary in hazards:
		if hz.kind != "strand":
			continue
		var x := float(hz.x)
		var warn := float(hz.warn)
		var top := position.y + h * 0.8
		if float(hz.t) < warn:
			var th2 := threat_col(warn - float(hz.t))
			var k2 := float(hz.t) / warn
			_fx.draw_line(Vector2(position.x, top), Vector2(x, g), Color(th2, 0.35 + 0.5 * k2), 2.0 + 3.0 * k2)
			_fx.draw_circle(Vector2(x, g - 4.0), 8.0 + 8.0 * k2, Color(th2, 0.7))
		else:
			var k3 := clampf((float(hz.t) - warn) / stat("p3_cut_t"), 0.0, 1.0)
			var cy := lerpf(top, g, k3)
			var cx := lerpf(position.x, x, k3)
			_fx.draw_line(Vector2(position.x, top), Vector2(x, g), Color(0.9, 1.0, 0.8, 0.9), 3.0)
			_fx.draw_circle(Vector2(cx, cy), 16.0, Color(0.8, 1.0, 0.5, 0.9))
			_fx.draw_circle(Vector2(cx, cy), 8.0, Color.WHITE)
	if st == "drop_w":
		var th3 := threat_col(t)
		var kk2 := 1.0 - clampf(t / maxf(stat("p3_drop_warn"), 0.01), 0.0, 1.0)
		_fx.draw_set_transform(Vector2(position.x, g - 4.0), 0.0, Vector2(1.0, 0.25))
		_fx.draw_circle(Vector2.ZERO, stat("p3_drop_r") * (0.5 + 0.5 * kk2), Color(th3, zone_fill(kk2)))
		_fx.draw_arc(Vector2.ZERO, stat("p3_drop_r"), 0.0, TAU, 28, th3, 12.0)
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if st in ["open", "down"]:
		var pk := 0.6 + 0.4 * sin(anim * 8.0)
		_fx.draw_arc(center(), w * 0.9, 0.0, TAU, 32, Color(1.0, 0.95, 0.5, 0.5 * pk), 4.0)
