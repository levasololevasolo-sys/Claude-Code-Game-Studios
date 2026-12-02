## Лихо Одноглазое, boss of Тёмный бор (GDD enemies-and-elites §3.8, §3.10;
## story-bible §2.2; lines living-world §4.2). Same cycle, phases, summons and
## death as LairBoss (Кикимора), its own attacks, every one with a glowing
## wind-up of at least min_windup s:
## - leap: crouches, leaps onto the hero's spot, two glowing ground waves on landing;
## - gaze: the one eye opens wide, a thin aim line, then a beam that turns after
##   the hero at gaze_turn rad/s (phase 2 faster and longer);
## - lunge: the ram at 560 px/s;
## - woe («лихо» = bad luck): eye sigils on the floor at the hero and at random
##   gaps around him (3, phase 2: 5); after woe_warn a dead branch falls on each.
## Deviation (approved in the task brief): §3.10's ring of 10 notes is replaced by
## gaze and woe, weights in bosses.json "likho". Phase 2 mechanic «Лихо уходит в
## Навь» (was «гаснет свет»; the darkness was removed 2026-11-30): every
## dark_every s the eye blinks for dark_blink s, then for dark_time s the
## amulet's ward shrinks to light_min (Ward reads light_cap()) and Лихо is a
## ghost outside it: faded, hurt × nav_light dark_mult, not caught by a parry,
## until the hero closes in or a Flare reveals it. The wind-ups and the hazards
## stay readable. All numbers: bosses.json "likho".
## Навья стадия «Лихо Навье» (виток 3+, design/gdd/navi-turns.md §3.6): the eye
## comes back in the Навь tint; Затмение (Лихо goes into the Навь, two leaps, each
## onto a sigil shown first), Два взгляда (two beams from eyes at both arena
## edges turn after the hero), Лихолетье (7 eye sigils strike in two waves).
## Numbers: navi.json boss_stages.likho.
class_name LikhoBoss
extends LairBoss

## Gaze beam angle (rad, world space) and seconds until it may hit again.
var gaze_ang: float = 0.0
var gaze_cd: float = 0.0
## Навь cycle: "" (off), "blink" (eye blinks, telegraph), "dark" (veiled). Timer of
## the current step and seconds until the next blink.
var dark_state: String = ""
var dark_left: float = 0.0
var dark_t: float = 0.0
## Leap target x and airborne time.
var leap_x: float = 0.0
## Phase 3 «Слепое Лихо» (boss-fights.md §3.2): the eye is out, it hunts by
## sound. `ring` = the hero's noise heard so far (0..), decays when he is
## quiet; at p3_hear it charges at `noise_x`, the last place a noise came from.
var blind: bool = false
var ring: float = 0.0
var noise_x: float = 0.0
## Sound rings to draw: {p, t}.
var sound_rings: Array[Dictionary] = []
var _hooked: bool = false
## Length of the current veil, s (0 = the bosses.json dark_time).
var dark_total: float = 0.0
## Лихо Навье: beam angles of the two edge eyes (Два взгляда).
var twin_ang: Array[float] = [0.0, 0.0]

# ---------------- pure helpers (unit-tested) ----------------

## Angle `from` turned toward `to` by at most `step` rad (shortest way).
static func turn_toward(from: float, to: float, step: float) -> float:
	var d := wrapf(to - from, -PI, PI)
	return from + clampf(d, -step, step)

## Distance from point p to the ray from o at angle a (length len); INF behind o.
static func ray_dist(o: Vector2, a: float, length: float, p: Vector2) -> float:
	var dir := Vector2.from_angle(a)
	var s := (p - o).dot(dir)
	if s < 0.0 or s > length:
		return INF
	return absf((p - o).cross(dir))

## Woe zone xs around the hero: the first on him, the rest at ±gap·i (side by rng),
## kept inside [edge, room_w − edge] when room_w > 0.
static func woe_xs(rng: RandomNumberGenerator, hx: float, n: int, gap: float, room_w: float, edge: float) -> Array[float]:
	var out: Array[float] = [hx]
	for i in range(1, n):
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var x := hx + side * gap * ceilf(i / 2.0) * (1.0 if i % 2 == 1 else -1.0)
		if room_w > 0.0 and (x < edge or x > room_w - edge):
			x = hx - (x - hx)
		out.append(x if room_w <= 0.0 else clampf(x, edge, room_w - edge))
	return out

# ---------------- Enemy hooks ----------------

## Noise of one hero action (boss-fights.md §4): a jump, a swing, a landing,
## a dash are loud, a roll is quiet. Pure.
static func noise_of(action: String, tbl: Dictionary) -> float:
	return float((tbl.get("noise", {}) as Dictionary).get(action, 0.0))

## Phase 3 hears the hero: each action adds its noise, at his feet.
func on_hero_acted(action: StringName, _power: float) -> void:
	if not blind or dead:
		return
	var n := noise_of(String(action), stats)
	if n <= 0.0:
		return
	hear(n, hero_pos())

func hear(n: float, at: Vector2) -> void:
	ring += n
	noise_x = at.x
	sound_rings.append({ "p": at - Vector2(0, Player.H * 0.5), "t": 0.0, "n": n })

func _behave(dt: float) -> void:
	if not _hooked:
		_hooked = true
		Events.hero_acted.connect(on_hero_acted)
	if intro_hold(dt):
		return
	think(dt, hero_pos())
	_redraw_fx()

func _dead_tick(dt: float) -> void:
	dark_state = ""
	# Killed mid-leap: the body falls to the floor instead of hanging in the air.
	position.y = move_toward(position.y, ground(), Tune.f("max_fall") * dt)
	super(dt)

## The leap and the lunge hit harder on touch.
func contact_damage() -> float:
	return stat("dmg") * (stat("lunge_contact_mult") if st == "lunge" or st == "leap" or st == "charge" or st == "nv_leap" else stat("contact_mult"))

## Cap of the amulet's ward right now (0 = none): light_min while veiled,
## eased over dark_fade at both ends.
func light_cap() -> float:
	if dead or dark_state != "dark":
		return 0.0
	var total := dark_total if dark_total > 0.0 else stat("dark_time")
	var k := clampf(minf(total - dark_left, dark_left) / maxf(stat("dark_fade"), 0.01), 0.0, 1.0)
	return lerpf(2000.0, AmuletRules.light_min(Tune.data), k)

## Per-phase value of a [p1, p2] stat.
func per_phase(key: String) -> float:
	var v: Variant = stats.get(key, 0.0)
	if v is Array:
		var a := v as Array
		return float(a[mini(phase, a.size()) - 1])
	return float(v)

## Eye position in world space.
## Phase 3 «Слепое Лихо»: the eye is bound, no rage glow over the rag.
func _rage_eyes_shown() -> bool:
	return not blind

## The painted eye of the sprite (gaze_eye_x/_y of bosses.json, measured on
## the painted body in the visual audit 2026-12-02: the beam and the phase-3
## blindfold start from the eye, not from the shoulder).
func eye_pos() -> Vector2:
	var vs := maxf(vis_scale, 1.0)
	return position + Vector2(face * w * vs * stat("gaze_eye_x"), -h * vs * stat("gaze_eye_y"))

func _enter_rage() -> void:
	super()
	dark_t = stat("dark_first")
	if phase >= 3:
		blind = true
		dark_state = ""
		hazards.clear()
		ring = 0.0

# ---------------- behaviour ----------------

## One tick of the state machine, the Навь cycle and the hazards.
func think(dt: float, hp_pos: Vector2) -> void:
	if navi_think(dt, hp_pos):
		return
	if blind and st != "roar" and not st.begins_with("summon"):
		_think_blind(dt, hp_pos)
		return
	t -= dt
	line_t -= dt
	gaze_cd -= dt
	var dx := hp_pos.x - position.x
	var hc := hp_pos - Vector2(0, Player.H / 2.0)
	if st != "lunge" and st != "leap" and st != "gaze":
		face = int(signf(dx)) if dx != 0.0 else face
	var mw := stat("min_windup")
	match st:
		"idle":
			vel.x = face * stat("walk_speed") if absf(dx) > stat("walk_keep") else 0.0
			if t <= 0.0:
				vel.x = 0.0
				if not summon_queue.is_empty():
					st = "summon_w"
					t = windup(stat("summon_wind"), fast(), mw)
				elif ng_pick(hp_pos):
					pass
				else:
					var names: Array = stats.get("attacks", [])
					var rows: Array = stats.get("weights", [])
					var a := String(names[roll_attack(rows[mini(phase, rows.size()) - 1])])
					attack_log.append(a)
					st = a + "_w"
					t = windup(stat(a + "_wind"), fast(), mw)
					if a == "gaze":
						gaze_ang = (hc - eye_pos()).angle()
		"leap_w":
			vel.x = 0.0
			if t <= 0.0:
				st = "leap"
				leap_x = hp_pos.x if room_w <= 0.0 else clampf(hp_pos.x, w, room_w - w)
				var air := 2.0 * stat("leap_up") / maxf(Tune.f("gravity"), 1.0)
				vel.y = -stat("leap_up")
				vel.x = (leap_x - position.x) / air
				t = air
		"leap":
			# Lands on the floor after leap_land s of air; t < -leap_land is the
			# safety net (a test drives think() without moving it).
			if (on_ground() and vel.y >= 0.0 and t < 2.0 * stat("leap_up") / maxf(Tune.f("gravity"), 1.0) - stat("leap_land")) or t < -stat("leap_land"):
				vel = Vector2.ZERO
				for d: int in [-1, 1]:
					hazards.append({ "kind": "wave", "x": position.x + d * w * 0.5, "dir": d, "t": stat("wave_life"), "hit": false, "v": per_phase("wave_speed") })
				fx_burst("land_crack", Vector2(position.x, ground() + 14.0), "", BossFx.FOOT, w * 2.6, false, 10.0)
				if world:
					world.add_shake(stat("leap_shake"))
				_rest(0.0)
		"gaze_w":
			vel.x = 0.0
			gaze_ang = (hc - eye_pos()).angle()
			if t <= 0.0:
				st = "gaze"
				t = ngv("time", 1.8) if ng_gaze else per_phase("gaze_time")
		"gaze":
			vel.x = 0.0
			var turn := ngv("turn", 1.1) if ng_gaze else per_phase("gaze_turn")
			gaze_ang = turn_toward(gaze_ang, (hc - eye_pos()).angle(), turn * dt)
			face = 1 if cos(gaze_ang) >= 0.0 else -1
			var glen := ngv("len", 1500.0) if ng_gaze else stat("gaze_len")
			var gw := ngv("w", 34.0) if ng_gaze else stat("gaze_w")
			if gaze_cd <= 0.0 and ray_dist(eye_pos(), gaze_ang, glen, hc) < gw / 2.0 + Player.W / 2.0 and _hero_open():
				gaze_cd = ngv("hit_cd", 0.5) if ng_gaze else stat("gaze_hit_cd")
				hurt_hero(stat("dmg") * (ngv("dmg", 0.55) if ng_gaze else stat("gaze_dmg_mult")), Hit.Kind.PROJECTILE)
			if t <= 0.0:
				ng_gaze = false
				_rest(stat("gaze_rest_add"))
		"lunge_w":
			vel.x = 0.0
			if t <= 0.0:
				st = "lunge"
				t = stat("lunge_time")
				ldir = face
		"lunge":
			vel.x = ldir * stat("lunge_speed")
			var wall := room_w > 0.0 and ((ldir < 0 and position.x < stat("lunge_wall")) or (ldir > 0 and position.x > room_w - stat("lunge_wall")))
			if t <= 0.0 or wall:
				vel.x = 0.0
				if world:
					world.add_shake(stat("lunge_shake"))
				_rest(0.0)
		"woe_w":
			vel.x = 0.0
			if t <= 0.0:
				for x in woe_xs(rng, hp_pos.x, int(per_phase("woe_n")), stat("woe_gap"), room_w, stat("woe_edge")):
					hazards.append({ "kind": "woe", "x": x, "t": 0.0, "hit": false })
				_rest(stat("woe_rest_add"))
		"summon_w":
			vel.x = 0.0
			if t <= 0.0:
				_summon(summon_queue.pop_front())
				_rest(0.0)
		"roar":
			vel.x = 0.0
			if t <= 0.0:
				_rest(0.0)
	if st.begins_with("ng_"):
		_ng_tick(dt, hp_pos)
	_tick_dark(dt)
	_tick_hazards(dt, hp_pos)

# ---------------- NG+ moves (artifacts-and-secrets §3.7) ----------------

## The NG+ gaze (Взгляд из темноты) uses boss_ng.json numbers.
var ng_gaze: bool = false
var _leap_k: float = 1.0
var _land_hit: bool = false

func _start_leap(hp_pos: Vector2, up_k: float) -> void:
	leap_x = hp_pos.x if room_w <= 0.0 else clampf(hp_pos.x, w, room_w - w)
	_leap_k = up_k
	var up := stat("leap_up") * up_k
	var air := 2.0 * up / maxf(Tune.f("gravity"), 1.0)
	vel.y = -up
	vel.x = (leap_x - position.x) / air
	t = air
	st = "ng_leap"

func _ng_fire(id: String, hp_pos: Vector2) -> void:
	match id:
		"likho_double_leap":
			ng_n = 2
			_start_leap(hp_pos, 1.0)
		"likho_blind_gaze":
			dark_state = "dark"
			dark_left = ngv("dark", 3.0)
			ng_gaze = true
			st = "gaze_w"
			t = ngv("pre", 0.3)
		"likho_woe_cage":
			var sw := ngv("w", 110.0)
			for d: int in [-1, 1]:
				var x := hp_pos.x + d * ngv("side_dx", 230.0)
				if room_w > 0.0:
					x = clampf(x, stat("woe_edge"), room_w - stat("woe_edge"))
				hazards.append({ "kind": "woe", "x": x, "t": 0.0, "hit": false, "warn": ngv("warn", 1.0), "act": ngv("act", 0.45), "w": sw, "dmgk": ngv("dmg", 1.0) })
			hazards.append({ "kind": "woe", "x": hp_pos.x, "t": -(ngv("warn", 1.0) + ngv("mid_delay", 0.5)), "hit": false,
				"warn": ngv("mid_warn", 0.6), "act": ngv("act", 0.45), "w": sw, "dmgk": ngv("dmg", 1.0) })
			_rest(stat("woe_rest_add"))
		_:
			_rest(0.0)

func _ng_tick(dt: float, hp_pos: Vector2) -> void:
	match st:
		"ng_w":
			vel.x = 0.0
			if t <= 0.0:
				_ng_fire(String(ng_row.get("id", "")), hp_pos)
		"ng_leap":
			var air := 2.0 * stat("leap_up") * _leap_k / maxf(Tune.f("gravity"), 1.0)
			if (on_ground() and vel.y >= 0.0 and t < air - stat("leap_land")) or t < -stat("leap_land"):
				vel = Vector2.ZERO
				var second := ng_n <= 1
				var v := per_phase("wave_speed") + (ngv("wave_add", 80.0) if second else 0.0)
				for d: int in [-1, 1]:
					hazards.append({ "kind": "wave", "x": position.x + d * w * 0.5, "dir": d, "t": stat("wave_life"), "hit": false, "v": v, "dmgk": ngv("dmg_wave", 0.7) })
				if absf(hp_pos.x - position.x) < w * 0.7 and _hero_open():
					hurt_hero(stat("dmg") * ngv("dmg_land", 1.3), Hit.Kind.STRIKE)
				if world:
					world.add_shake(stat("leap_shake"))
				ng_n -= 1
				if ng_n > 0:
					st = "ng_gap"
					t = ngv("gap", 0.35)
				else:
					_rest(0.0)
		"ng_gap":
			vel.x = 0.0
			if t <= 0.0:
				_start_leap(hp_pos, ngv("up_k", 0.8))

## Phase 2 «Лихо уходит в Навь»: off -> blink (telegraph) -> dark (veiled) -> off, every dark_every s.
func _tick_dark(dt: float) -> void:
	if (phase < 2 and dark_state != "dark") or dead or blind:
		dark_state = ""
		return
	match dark_state:
		"":
			dark_t -= dt
			if dark_t <= 0.0:
				dark_state = "blink"
				dark_left = stat("dark_blink")
		"blink":
			dark_left -= dt
			if dark_left <= 0.0:
				dark_state = "dark"
				dark_left = stat("dark_time")
		"dark":
			dark_left -= dt
			if dark_left <= 0.0:
				dark_state = ""
				dark_t = maxf(stat("dark_every") - stat("dark_time") - stat("dark_blink"), 0.0)

func _tick_hazards(dt: float, hp_pos: Vector2) -> void:
	var ground := ground()
	var dmg := stat("dmg")
	for hz: Dictionary in hazards:
		match String(hz.kind):
			"wave":
				hz.t -= dt
				hz.x = float(hz.x) + int(hz.dir) * float(hz.v) * dt
				if room_w > 0.0 and (hz.x < 0.0 or hz.x > room_w):
					hz.t = 0.0
				if not hz.hit and absf(hp_pos.x - float(hz.x)) < stat("wave_w") \
						and hp_pos.y > ground - stat("wave_h") and _hero_open():
					hz.hit = true
					hurt_hero(dmg * float(hz.get("dmgk", stat("wave_dmg_mult"))), Hit.Kind.PROJECTILE)
			"woe":
				hz.t += dt
				var warn := float(hz.get("warn", stat("woe_warn")))
				if not hz.hit and hz.t > warn and hz.t < warn + float(hz.get("act", stat("woe_act"))) \
						and absf(hp_pos.x - float(hz.x)) < float(hz.get("w", stat("woe_w"))) / 2.0 + Player.W / 2.0 and _hero_open():
					hz.hit = true
					hurt_hero(dmg * float(hz.get("dmgk", stat("woe_dmg_mult"))), Hit.Kind.PROJECTILE)
				if absf(hz.t - warn) < dt and world:
					world.add_shake(5.0)
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool:
		if hz.kind == "woe":
			return float(hz.t) < float(hz.get("warn", stat("woe_warn"))) + float(hz.get("act", stat("woe_act"))) + 0.25
		return float(hz.t) > 0.0))

# ---------------- phase 3: blind, hunting by sound ----------------

func _think_blind(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	line_t -= dt
	ring = maxf(ring - stat("p3_ring_decay") * dt, 0.0)
	var p := hero()
	# running is noisy too (its own steady noise), standing still is silent
	if p and not p.dead and absf(p.velocity.x) > stat("p3_quiet_speed") and p.dash_t <= 0.0:
		ring += stat("p3_noise_run") * dt
		noise_x = hp_pos.x
		if int(anim * 3.0) != int((anim - dt) * 3.0):
			sound_rings.append({ "p": hp_pos - Vector2(0, 6), "t": 0.0, "n": 0.4 })
	for r in sound_rings:
		r.t = float(r.t) + dt
	sound_rings.assign(sound_rings.filter(func(r: Dictionary) -> bool: return float(r.t) < 0.9))
	match st:
		"idle", "listen", "gaze", "gaze_w", "leap", "leap_w", "lunge_w", "woe_w":
			st = "listen" if st != "idle" or ring > 0.0 else st
			# sniffs about slowly, toward the last noise
			var to := noise_x - position.x
			vel.x = signf(to) * stat("p3_sniff_speed") if absf(to) > 60.0 else 0.0
			if vel.x != 0.0:
				face = int(signf(vel.x))
			if ring >= stat("p3_hear"):
				attack_log.append("charge")
				st = "charge_w"
				t = windup(stat("p3_charge_wind"), fast(), stat("min_windup"))
				face = int(signf(noise_x - position.x)) if noise_x != position.x else face
				leap_x = noise_x
				vel.x = 0.0
			elif t <= 0.0:
				# blind flailing around itself now and then
				attack_log.append("flail")
				for x in [position.x - stat("p3_flail_dx"), position.x + stat("p3_flail_dx")]:
					hazards.append({ "kind": "woe", "x": x, "t": 0.0, "hit": false, "warn": stat("p3_flail_warn") })
				t = stat("p3_flail_every")
		"charge_w":
			vel.x = 0.0
			if t <= 0.0:
				st = "charge"
				t = stat("p3_charge_time")
				ldir = face
		"charge":
			vel.x = ldir * stat("p3_charge_speed")
			var wall := room_w > 0.0 and ((ldir < 0 and position.x < stat("lunge_wall")) or (ldir > 0 and position.x > room_w - stat("lunge_wall")))
			var past := (ldir > 0 and position.x >= leap_x + stat("p3_overrun")) or (ldir < 0 and position.x <= leap_x - stat("p3_overrun"))
			if wall:
				# crashes into the wall: stunned, open to blows
				vel.x = 0.0
				ring = 0.0
				if world:
					world.add_shake(stat("lunge_shake") * 1.5)
				st = "stun"
				t = stat("p3_stun")
				attack_log.append("stun")
			elif past or t <= 0.0:
				vel.x = 0.0
				ring = 0.0
				# smashes the spot it heard: two ground waves
				for d: int in [-1, 1]:
					hazards.append({ "kind": "wave", "x": position.x + d * w * 0.5, "dir": d, "t": stat("wave_life"), "hit": false, "v": per_phase("wave_speed") })
				if world:
					world.add_shake(stat("leap_shake"))
				st = "smash"
				t = stat("p3_smash_rest")
		"smash", "stun":
			vel.x = 0.0
			if t <= 0.0:
				st = "listen"
				t = stat("p3_flail_every")
		_:
			st = "listen"
	_tick_hazards(dt, hp_pos)

## Blows on the stunned blind Лихо hit harder (p3_stun_mult).
func hurt(hit: Hit) -> float:
	if blind and st == "stun":
		hit.dmg *= stat("p3_stun_mult")
	var d := super(hit)
	if blind and d > 0.0 and st != "stun":
		hear(stat("p3_noise_hit_taken"), hero_pos())
	return d

## The charge rams on touch.
func passive_touch() -> bool:
	return st != "charge" and super()

## What the fight shows now (boss check screenshots).
func check_moment() -> String:
	if in_stage():
		return stage_moment()
	if blind:
		if st == "stun":
			return "open"
		if st == "charge_w":
			return "warn"
		if st == "charge":
			return "attack"
		return "listen" if not sound_rings.is_empty() else ""
	if dark_state == "dark":
		return "dark"
	if st.ends_with("_w") and t < 0.3:
		return "warn"
	return ""

# ---------------- light and drawing ----------------

func _draw() -> void:
	if _skin_draw():
		return
	if dead:
		var k := clampf(_linger / maxf(stat("death_linger"), 0.01), 0.0, 1.0)
		draw_set_transform(Vector2(0, h * 0.5 * k), 0.0, Vector2(face, 1.0 - 0.5 * k))
	else:
		_draw_windup_glow()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(face, 1))
	var wind := is_winding()
	var crouch := 30.0 if st == "leap_w" else 0.0
	var lean := 22.0 if st == "lunge" else (6.0 + sin(anim * 1.2) * 4.0)
	var c := Color.WHITE if flash > 0.0 else Color(String(stats.color))
	var bark := Color(String(stats.bark))
	# a tall thin hunched shape: narrow trunk-body, a big round head with one eye
	var top := -h + crouch
	var body := PackedVector2Array([Vector2(-w * 0.3, 0), Vector2(-w * 0.34, top * 0.5), Vector2(-w * 0.2 + lean * 0.5, top * 0.78),
		Vector2(-w * 0.42 + lean, top * 0.92), Vector2(-w * 0.2 + lean, top), Vector2(w * 0.3 + lean, top), Vector2(w * 0.46 + lean, top * 0.9),
		Vector2(w * 0.24 + lean * 0.5, top * 0.74), Vector2(w * 0.3, top * 0.45), Vector2(w * 0.26, 0)])
	PaintFx.colored_polygon(self, body, c)
	for i in 4:
		var bx := -w * 0.2 + i * w * 0.13
		PaintFx.line(self, Vector2(bx, -8), Vector2(bx + lean * 0.4, top * 0.7), Color(bark, 0.7), 2.0)
	# long branch arms: raised in wind-ups, forward in the lunge
	for side: int in [-1, 1]:
		var sh := Vector2(side * w * 0.3 + lean * 0.6, top * 0.72)
		var hand: Vector2
		if wind:
			hand = sh + Vector2(side * 70.0, -120.0)
		elif st == "lunge":
			hand = sh + Vector2(w * 1.1, 20.0 + side * 20.0)
		else:
			hand = sh + Vector2(side * 40.0, h * 0.55 + sin(anim * 1.5 + side) * 8.0)
		var mid := (sh + hand) / 2.0 + Vector2(side * 18.0, 0)
		PaintFx.polyline(self, PackedVector2Array([sh, mid, hand]), bark, 7.0)
		for f in 3:
			PaintFx.line(self, hand, hand + Vector2(side * (10.0 + f * 4.0), -14.0 + f * 12.0), bark, 3.0)
	PaintFx.polyline(self, body + PackedVector2Array([body[0]]), Color(bark, 0.9), 2.0)
	_draw_windup_outline(body)
	# the one eye
	var ec := Color(String(stats.rage_eye)) if phase >= 2 else Color(String(stats.eye))
	var e := Vector2(w * 0.12 + lean * 0.8, -h * 0.8 + crouch)
	var open := 1.0
	if asleep:
		open = 0.1
	elif dark_state == "blink":
		open = 0.15 if fmod(dark_left, 0.25) < 0.12 else 1.0
	elif st == "gaze" or st == "gaze_w":
		open = 1.35
	if not dead:
		var r := 16.0 * open
		PaintFx.circle(self, e, 30.0 * maxf(open, 0.4), Color(ec, 0.22))
		draw_set_transform(Vector2.ZERO if not dead else Vector2(0, h * 0.5), 0.0, Vector2(face, 1))
		PaintFx.colored_polygon(self, _ellipse(e, 20.0, maxf(r, 2.0)), Color("#f3e6c8"))
		PaintFx.circle(self, e + Vector2(4.0, 0), maxf(r * 0.55, 1.5), ec)
		PaintFx.circle(self, e + Vector2(5.0, 0), maxf(r * 0.2, 1.0), Color.BLACK)
		PaintFx.polyline(self, _ellipse(e, 22.0, maxf(r, 2.0) + 2.0), Color(String(stats.lid)), 3.0)
	eye_pts.assign([Vector2(e.x * face, e.y)])
	eye_size = 16.0
	_draw_overlay()

static func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 21:
		var a := TAU * i / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

func _draw_fx() -> void:
	if _band != null:
		_band.queue_redraw()
	if blind:
		_draw_blind_fx()
	var ground := ground()
	var eye := Color(String(stats.rage_eye)) if phase >= 2 else Color(String(stats.eye))
	if st == "gaze_w" or st == "gaze":
		var o := eye_pos()
		var dir := Vector2.from_angle(gaze_ang)
		var len := stat("gaze_len")
		if dir.y > 0.001:
			len = minf(len, (ground - o.y) / dir.y)
		var end := o + dir * len
		if st == "gaze_w":
			var k := 1.0 - clampf(t / maxf(stat("gaze_wind"), 0.01), 0.0, 1.0)
			PaintFx.dashed_line(_fx, o, end, Color(eye, 0.35 + 0.5 * k), 2.0, 14.0)
		elif not _draw_gaze_art(o, end, dir):
			PaintFx.line(_fx, o, end, Color(eye, 0.25), stat("gaze_w") * 1.8)
			PaintFx.line(_fx, o, end, Color(eye, 0.85), stat("gaze_w") * 0.7)
			PaintFx.line(_fx, o, end, Color("#fff0d0"), 4.0)
	for hz: Dictionary in hazards:
		match String(hz.kind):
			"wave":
				var wx := float(hz.x)
				var wh := stat("wave_h")
				var d := int(hz.dir)
				var sr := BossFx.row(fx_id(), "shock_wave")
				if not sr.is_empty():
					var sf := BossFx.frame_loop(sr, "loop", anim, 12.0)
					if float(hz.t) < 0.3:
						sf = BossFx.frame_k(sr, "out", 1.0 - float(hz.t) / 0.3)
					BossFx.draw(_fx, fx_id(), "shock_wave", sf, Vector2(wx, ground + 8.0), wh * 2.6, 0.0, d < 0)
					continue
				PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(wx - stat("wave_w") * d, ground), Vector2(wx, ground - wh),
					Vector2(wx + stat("wave_w") * 0.6 * d, ground)]), Color("#5a4a3a"))
				PaintFx.polyline(_fx, PackedVector2Array([Vector2(wx - stat("wave_w") * d, ground), Vector2(wx, ground - wh),
					Vector2(wx + stat("wave_w") * 0.6 * d, ground)]), Color(eye, 0.9), 3.0)
			"woe":
				var px := float(hz.x)
				var hw := float(hz.get("w", stat("woe_w"))) / 2.0
				var warn := float(hz.get("warn", stat("woe_warn")))
				var tt := float(hz.t)
				if tt < 0.0:
					continue
				var wr := BossFx.row(fx_id(), "woe")
				var act := float(hz.get("act", stat("woe_act")))
				# the painted cloud: gathers over the warning, strikes in the blow
				var wf := BossFx.frame_k(wr, "in", tt / warn) if tt < warn else \
					BossFx.span(wr, "loop").x + clampi(int((tt - warn) / maxf(act, 0.01) * 7.0), 0, 6)
				var painted := BossFx.draw(_fx, fx_id(), "woe", wf, Vector2(px, ground + 6.0), maxf(hw * 2.0, 90.0) * 1.9)
				if tt < warn:
					var k := tt / warn
					PaintFx.rect(_fx, Rect2(px - hw, ground - 8.0, hw * 2.0, 8.0), Color(eye, 0.2 + 0.4 * k))
					PaintFx.colored_polygon(_fx, _ellipse(Vector2(px, ground - 14.0), 22.0 + 10.0 * k, 9.0 + 4.0 * k), Color(eye, 0.35 + 0.5 * k))
					PaintFx.circle(_fx, Vector2(px, ground - 14.0), 5.0 + 3.0 * k, Color(0.05, 0.03, 0.02, 0.9))
					PaintFx.line(_fx, Vector2(px, stat("woe_top")), Vector2(px, ground - 30.0), Color(eye, 0.1 + 0.25 * k), 2.0)
				elif not painted:
					var k2 := clampf((tt - warn) / float(hz.get("act", stat("woe_act"))), 0.0, 1.0)
					var by := lerpf(stat("woe_top"), ground - 26.0, minf(k2 * 2.0, 1.0))
					var bark := Color(String(stats.bark))
					PaintFx.line(_fx, Vector2(px - hw, by - 10.0), Vector2(px + hw, by + 6.0), bark, 12.0)
					PaintFx.line(_fx, Vector2(px - hw * 0.3, by - 6.0), Vector2(px - hw * 0.6, by - 30.0), bark, 5.0)
					PaintFx.line(_fx, Vector2(px + hw * 0.4, by + 2.0), Vector2(px + hw * 0.7, by - 22.0), bark, 5.0)

## The painted gaze: one beam frame stretched from the eye to where it ends,
## the flash where it strikes. False when there is no art.
func _draw_gaze_art(o: Vector2, end: Vector2, dir: Vector2) -> bool:
	var br := BossFx.row(fx_id(), "gaze_beam")
	var tex := BossFx.texture(br)
	if tex == null:
		return false
	var cell: Array = br.get("cell", [1, 1])
	var cw := float(cell[0])
	var ch := float(cell[1])
	var len := o.distance_to(end)
	var hgt := stat("gaze_w") * 2.2
	var f := BossFx.frame_loop(br, "loop", anim, 12.0)
	_fx.draw_set_transform(o, dir.angle(), Vector2(len / cw, hgt / ch))
	_fx.draw_texture_rect_region(tex, Rect2(0.0, -ch * 0.5, cw, ch), Rect2(cw * f, 0.0, cw, ch))
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	BossFx.draw(_fx, fx_id(), "gaze_hit", 2 + posmod(int(anim * 12.0), 3), end + Vector2(0, 10), 110.0, 0.0, dir.x < 0.0)
	return true

## Phase 3 marks: the bandage over the eye, the hero's sound rings, the «звон»
## meter over the head, and the charge's line on the floor.
## The painted blindfold of phase 3 (tools: PC art, visual audit 2026-12-02).
const BLINDFOLD_TEX: String = "res://assets/art/fx/bosses/likho/blindfold.png"
var _blindfold: Texture2D

var _band: Node2D

## The canvas of the blindfold: over the enemy rim (Ward.Z + 2), whose
## emissive copy of the painted eye would otherwise shine through the rag.
func _band_canvas() -> Node2D:
	if _band == null:
		_band = Node2D.new()
		_band.name = "Blindfold"
		_band.top_level = true
		_band.z_as_relative = false
		_band.z_index = Ward.Z + 3
		_band.draw.connect(_draw_band)
		add_child(_band)
	return _band

func _draw_band() -> void:
	if not blind or dead or not ResourceLoader.exists(BLINDFOLD_TEX):
		return
	if _blindfold == null:
		_blindfold = load(BLINDFOLD_TEX) as Texture2D
	var e := eye_pos()
	var bw := 160.0
	var bh := bw * float(_blindfold.get_height()) / float(_blindfold.get_width()) * 1.25
	_band.draw_set_transform(e + Vector2(-4.0 * face, -2.0), atan2(30.0, 92.0) * face, Vector2(face, 1.0))
	_band.draw_texture_rect(_blindfold, Rect2(-bw * 0.5, -bh * 0.5, bw, bh), false)
	_band.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_blind_fx() -> void:
	var g := ground()
	for r in sound_rings:
		var k := float(r.t) / 0.9
		var rad := 20.0 + 90.0 * k * (0.6 + float(r.n))
		PaintFx.arc(_fx, r.p, rad, 0.0, TAU, 32, Color(1.0, 0.95, 0.75, 0.8 * (1.0 - k)), 4.0)
	if dead:
		return
	var e := eye_pos()
	var bc := Color("#d8cfc0")
	if ResourceLoader.exists(BLINDFOLD_TEX):
		# Visual audit 2026-12-02: the painted rag over the eye (it was a
		# vector bar with a red dot), on its own canvas over the rim pass,
		# whose emissive eye would shine through it.
		_band_canvas().queue_redraw()
	else:
		PaintFx.line(_fx, e + Vector2(-46, -20), e + Vector2(46, 18), Color(0.03, 0.02, 0.03), 26.0)
		PaintFx.line(_fx, e + Vector2(-46, -20), e + Vector2(46, 18), bc, 18.0)
		PaintFx.circle(_fx, e + Vector2(4, 2), 9.0, Color("#8a1c1c"))
	var top := position + Vector2(-60, -h * maxf(vis_scale, 1.0) - 30.0)
	var k2 := clampf(ring / maxf(stat("p3_hear"), 0.01), 0.0, 1.0)
	PaintFx.rect(_fx, Rect2(top, Vector2(120, 10)), Color(0, 0, 0, 0.7))
	PaintFx.rect(_fx, Rect2(top, Vector2(120 * k2, 10)), Color(1.0, 0.85, 0.4).lerp(Color(1.0, 0.25, 0.15), k2))
	PaintFx.rect(_fx, Rect2(top, Vector2(120, 10)), Color(0.03, 0.02, 0.03), false, 2.0)
	if st == "charge_w":
		var th := threat_col(t)
		var x0 := position.x
		var x1 := leap_x + face * stat("p3_overrun")
		PaintFx.rect(_fx, Rect2(minf(x0, x1), g - 90.0, absf(x1 - x0), 90.0), Color(th, 0.22))
		PaintFx.rect(_fx, Rect2(minf(x0, x1), g - 90.0, absf(x1 - x0), 90.0), th, false, 4.0)
	if st == "stun":
		for i in 3:
			var a := anim * 4.0 + i * TAU / 3.0
			PaintFx.circle(_fx, position + Vector2(cos(a) * 34.0, -h - 10.0 + sin(a) * 8.0), 7.0, Color(1.0, 0.95, 0.5))

# ---------------- Навья стадия «Лихо Навье» ----------------

func navi_plugged() -> bool:
	return true

func _on_stage_enter(_k: int) -> void:
	blind = false
	ring = 0.0
	sound_rings.clear()
	dark_state = ""
	dark_total = 0.0
	ng_gaze = false

func _stage_face_locked() -> bool:
	return st == "nv_leap"

## World position of edge eye `i` (0 = left view edge, 1 = right) of Два взгляда.
func twin_eye(i: int) -> Vector2:
	var v := view_rect()
	var e := stat("woe_edge")
	return Vector2(v.position.x + e if i == 0 else v.end.x - e, ground() - h * stat("gaze_eye_y"))

## Лихолетье sigil xs: n at `spacing` round the hero, shifted to fit the room. Pure.
static func woe_rain_xs(hx: float, n: int, spacing: float, room_w: float, edge: float) -> Array[float]:
	var span := spacing * (n - 1)
	var x0 := hx - span / 2.0
	if room_w > 0.0:
		x0 = clampf(x0, edge, maxf(edge, room_w - edge - span))
	var out: Array[float] = []
	for i in n:
		out.append(x0 + spacing * i)
	return out

func _stage_begin(id: String, hp_pos: Vector2) -> void:
	if id == "likho_n_twin_gaze":
		var hc := hp_pos - Vector2(0, Player.H / 2.0)
		for i in 2:
			twin_ang[i] = (hc - twin_eye(i)).angle()

func _stage_windup(_dt: float, hp_pos: Vector2) -> void:
	if String(stage_move.get("id", "")) == "likho_n_twin_gaze":
		_stage_begin("likho_n_twin_gaze", hp_pos)

func _sigil(hp_pos: Vector2) -> void:
	leap_x = hp_pos.x if room_w <= 0.0 else clampf(hp_pos.x, w, room_w - w)
	st = "nv_sig"
	t = maxf(nvv("warn"), stat("min_windup"))

func _stage_fire(id: String, hp_pos: Vector2) -> void:
	match id:
		"likho_n_eclipse":
			dark_state = "dark"
			dark_left = nvv("dark")
			dark_total = nvv("dark")
			ng_n = int(nvv("leaps"))
			_sigil(hp_pos)
		"likho_n_twin_gaze":
			st = "nv_gaze"
			t = nvv("time")
			gaze_cd = 0.0
		"likho_n_woe_rain":
			var xs := woe_rain_xs(hp_pos.x, int(nvv("n")), nvv("spacing"), room_w, stat("woe_edge"))
			var warn := maxf(nvv("warn"), stat("min_windup"))
			for i in xs.size():
				var second := i % 2 == 1
				hazards.append({ "kind": "woe", "x": xs[i], "t": -(nvv("act") + nvv("wave_gap")) if second else 0.0, "hit": false,
					"warn": warn, "act": nvv("act"), "w": nvv("w"), "dmgk": nvv("dmg") })
			st = "nv_woe"
			t = warn + nvv("act") * 2.0 + nvv("wave_gap") + warn
		_:
			_rest(0.0)

func _stage_tick(dt: float, hp_pos: Vector2) -> void:
	var hc := hp_pos - Vector2(0, Player.H / 2.0)
	match st:
		"nv_sig":
			vel.x = 0.0
			if t <= 0.0:
				var up := stat("leap_up")
				var air := 2.0 * up / maxf(Tune.f("gravity"), 1.0)
				vel.y = -up
				vel.x = (leap_x - position.x) / air
				face = int(signf(vel.x)) if vel.x != 0.0 else face
				st = "nv_leap"
				t = air
		"nv_leap":
			var air2 := 2.0 * stat("leap_up") / maxf(Tune.f("gravity"), 1.0)
			if (on_ground() and vel.y >= 0.0 and t < air2 - stat("leap_land")) or t < -stat("leap_land"):
				vel = Vector2.ZERO
				for d: int in [-1, 1]:
					hazards.append({ "kind": "wave", "x": position.x + d * w * 0.5, "dir": d, "t": stat("wave_life"), "hit": false,
						"v": per_phase("wave_speed"), "dmgk": nvv("dmg_wave") })
				if absf(hp_pos.x - position.x) < w * 0.7 and hp_pos.y > ground() - h and _hero_open():
					hurt_hero(nv_dmg("dmg_land"), Hit.Kind.STRIKE)
				if world:
					world.add_shake(stat("leap_shake"))
				ng_n -= 1
				if ng_n > 0:
					st = "nv_gap"
					t = nvv("gap")
				else:
					_rest(0.0)
		"nv_gap":
			vel.x = 0.0
			if t <= 0.0:
				_sigil(hp_pos)
		"nv_gaze":
			vel.x = 0.0
			gaze_cd -= dt
			for i in 2:
				twin_ang[i] = turn_toward(twin_ang[i], (hc - twin_eye(i)).angle(), nvv("turn") * dt)
				if gaze_cd <= 0.0 and ray_dist(twin_eye(i), twin_ang[i], nvv("len"), hc) < nvv("w") / 2.0 + Player.W / 2.0 and _hero_open():
					gaze_cd = nvv("hit_cd")
					hurt_hero(nv_dmg("dmg"), Hit.Kind.PROJECTILE)
			if t <= 0.0:
				_rest(stat("gaze_rest_add"))
		"nv_woe":
			vel.x = 0.0
			if t <= 0.0:
				_rest(0.0)
		_:
			_rest(0.0)

## The stage's veil runs out on its own; then LikhoBoss hazards.
func _stage_hazards(dt: float, hp_pos: Vector2) -> void:
	if dark_state == "dark":
		dark_left -= dt
		if dark_left <= 0.0:
			dark_state = ""
			dark_total = 0.0
	_tick_hazards(dt, hp_pos)

func _draw_stage_fx(c: CanvasItem) -> void:
	var g := ground()
	var glow: Color = stage_look.get("glow", Color.WHITE)
	var id := String(stage_move.get("id", ""))
	# the two Навьи eyes at the arena edges (Два взгляда)
	var twin := st == "nv_gaze" or (st == "nv_w" and id == "likho_n_twin_gaze")
	if twin and not dead:
		for i in 2:
			var o := twin_eye(i)
			var dir := Vector2.from_angle(twin_ang[i])
			var length := nvv("len")
			if dir.y > 0.001:
				length = minf(length, (g - o.y) / dir.y)
			var end := o + dir * length
			if st == "nv_w":
				var th := threat_col(t)
				PaintFx.line(c, o, end, Color(0.02, 0.01, 0.03, 0.6), 6.0)
				PaintFx.dashed_line(c, o, end, th, 3.0, 14.0)
			else:
				PaintFx.line(c, o, end, Color(glow, 0.3), nvv("w") * 1.8)
				PaintFx.line(c, o, end, Color(glow, 0.9), nvv("w") * 0.7)
				PaintFx.line(c, o, end, Color("#fff4ff"), 4.0)
			PaintFx.colored_polygon(c, _ellipse(o, 30.0, 18.0), Color(0.02, 0.01, 0.03))
			PaintFx.colored_polygon(c, _ellipse(o, 25.0, 14.0), Color("#f3e6c8"))
			PaintFx.circle(c, o + dir * 6.0, 9.0, glow)
			PaintFx.circle(c, o + dir * 7.0, 4.0, Color.BLACK)
	# Затмение: the closed eye in the wind-up, the landing sigil
	if st == "nv_w" and id == "likho_n_eclipse":
		var e := eye_pos()
		PaintFx.line(c, e + Vector2(-24, 0), e + Vector2(24, 0), Color(0.02, 0.01, 0.03), 9.0)
		PaintFx.line(c, e + Vector2(-22, 0), e + Vector2(22, 0), threat_col(t), 4.0)
	if st == "nv_sig" or st == "nv_leap":
		var k := 1.0 - clampf(t / maxf(nvv("warn"), 0.01), 0.0, 1.0) if st == "nv_sig" else 1.0
		var th2 := threat_col(t) if st == "nv_sig" else Color(1.0, 0.97, 0.92)
		var r := w * 0.7
		c.draw_set_transform(Vector2(leap_x, g - 4.0), 0.0, Vector2(1.0, 0.3))
		PaintFx.circle(c, Vector2.ZERO, r * (0.5 + 0.5 * k), Color(th2, zone_fill(k)))
		PaintFx.arc(c, Vector2.ZERO, r, 0.0, TAU, 32, Color(0.02, 0.01, 0.03, 0.9), 16.0)
		PaintFx.arc(c, Vector2.ZERO, r, 0.0, TAU, 32, th2, 10.0)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		PaintFx.colored_polygon(c, _ellipse(Vector2(leap_x, g - 16.0), 20.0, 9.0), Color(glow, 0.9))
		PaintFx.circle(c, Vector2(leap_x, g - 16.0), 5.0, Color.BLACK)
