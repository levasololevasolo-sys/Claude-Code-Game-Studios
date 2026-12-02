## Морена, boss of Царство Морены (GDD enemies-and-elites §3.8, §3.11;
## story-bible §2.3: she knows Ждан's name; lines living-world §4.3). Same cycle,
## phases, summons and death as LairBoss; she floats hover_h above the floor
## (§3.8 table: «лет.» = да). Her own attacks, each with a wind-up >= min_windup:
## - breath: she inhales (a dashed frost cone shows), then breathes a freezing
##   cone breath_len long for breath_time s (phase 2 longer); an ice pillar
##   between her and the hero blocks it;
## - spears: icicles drop from the ceiling at the hero and ±280 (phase 2 also
##   ±560); a shadow on the floor darkens for spear_warn s first. A spear that
##   lands leaves an ice pillar with pillar_chance (up to pillar_max, they stand
##   until the end of the fight);
## - scythe: she glides in with the sickle raised (the arc shows), then sweeps a
##   half-circle of radius scythe_r in front of her;
## - dive (§3.11): rises to the ceiling, a shadow tracks the hero then locks,
##   she dives and is stuck for dive_stuck s (phase 2 shorter). Diving into a
##   pillar breaks it: stuck dive_stuck_pillar s and she takes ×dive_pillar_mult;
## - mirror (phase 2 only): an ice double forms on the hero's far side and sweeps
##   after mirror_wind s, then she breathes at once (squeezes the hero between).
## Deviation (approved in the task brief): §3.11's bubble fan and floor tentacles
## are replaced by breath and spears; pillars come from spears instead of bubbles.
## Навья стадия «Зимняя Морена» (виток 7+, design/gdd/navi-turns.md §3.6): see
## the stage section at the end. All numbers: bosses.json "morena" and
## navi.json boss_stages.morena.
class_name MorenaBoss
extends LairBoss

## Standing ice pillars, x in world space.
var pillars: Array[float] = []
## Breath hit cooldown; dive target x; damage taken multiplier while stuck.
var breath_cd: float = 0.0
## Breath cone angle: aimed at the hero during the wind-up, locked in the breath.
var breath_ang: float = 0.0
var dive_x: float = 0.0
var stuck_k: float = 1.0
## Every time a dive broke a pillar (log and the boss check).
var pillar_breaks: int = 0

# ---------------- pure helpers (unit-tested) ----------------

## True when p is inside the cone from o along angle `ang` (rad), `length`
## long, half-angle `half` rad.
static func in_cone(o: Vector2, ang: float, length: float, half: float, p: Vector2) -> bool:
	var d := p - o
	if d.length() > length:
		return false
	return absf(wrapf(d.angle() - ang, -PI, PI)) <= half

## True when a pillar stands strictly between xs a and b (blocks the breath).
static func pillar_between(xs: Array[float], a: float, b: float) -> bool:
	for x in xs:
		if x > minf(a, b) and x < maxf(a, b):
			return true
	return false

## Index of the pillar within r of x, or -1.
static func pillar_near(xs: Array[float], x: float, r: float) -> int:
	for i in xs.size():
		if absf(xs[i] - x) <= r:
			return i
	return -1

## Spear xs: hx + each offset, those outside [edge, room_w − edge] dropped.
static func spear_xs(hx: float, offsets: Array, room_w: float, edge: float) -> Array[float]:
	var out: Array[float] = []
	for o: Variant in offsets:
		var x := hx + float(o)
		if room_w <= 0.0 or (x >= edge and x <= room_w - edge):
			out.append(x)
	return out

# ---------------- Enemy hooks ----------------

func _load_stats() -> void:
	super()
	flies = true
	var pa := String(stats.get("pillar_art", ""))
	_pillar_tex = load(pa) as Texture2D if pa != "" and ResourceLoader.exists(pa) else null  # not in _draw
	var bs := String(stats.get("p3_brazier_sheet", ""))
	_braz = BossSheets.open(bs) if bs != "" else null
	if _braz and not _braz.has("brazier", "lit"):
		_braz = null

## Painted pillar (bosses.json pillar_art), null = the drawn ice shape.
var _pillar_tex: Texture2D
## Drawn phase 3 brazier (bosses.json p3_brazier_sheet), null = the drawn shape.
var _braz: BossSheets

func _behave(dt: float) -> void:
	if intro_hold(dt):
		return
	think(dt, hero_pos())
	_redraw_fx()

func _dead_tick(dt: float) -> void:
	pillars.clear()
	nv_hz.clear()
	nv_pillars.clear()
	position.y = move_toward(position.y, ground() - Tune.f("flyer_floor"), Tune.f("max_fall") * dt)
	super(dt)

## Stuck after a dive into a pillar: she takes ×dive_pillar_mult.
func hurt(hit: Hit) -> float:
	if (st == "stuck" or st == "nv_stuck") and stuck_k > 1.0:
		hit.dmg *= stuck_k
	return super(hit)

func contact_damage() -> float:
	if st in ["stuck", "nv_stuck", "nv_dive", "nv_glide"]:
		return 0.0
	return stat("dmg") * (stat("lunge_contact_mult") if st == "dive" else stat("contact_mult"))

## Per-phase value of a [p1, p2] stat.
func per_phase(key: String) -> float:
	var v: Variant = stats.get(key, 0.0)
	if v is Array:
		var a := v as Array
		return float(a[mini(phase, a.size()) - 1])
	return float(v)

## Mouth (breath origin) in world space.
func mouth() -> Vector2:
	return position + Vector2(face * w * 0.2, -h * stat("breath_mouth_y"))

## Height of the floor she floats over, y.
func hover_y() -> float:
	return ground() - stat("hover_h") + sin(anim * 1.4) * stat("hover_bob")

# ---------------- behaviour ----------------

## One tick of the state machine and the hazards (tests drive it directly).
func think(dt: float, hp_pos: Vector2) -> void:
	if navi_think(dt, hp_pos):
		return
	t -= dt
	line_t -= dt
	breath_cd -= dt
	var ground := ground()
	var dx := hp_pos.x - position.x
	var hc := hp_pos - Vector2(0, Player.H / 2.0)
	if st == "idle" or st.ends_with("_w") and st != "dive_w":
		face = int(signf(dx)) if dx != 0.0 else face
	var mw := stat("min_windup")
	var rise := stat("rise_speed") * dt
	match st:
		"idle":
			vel.x = face * stat("walk_speed") if absf(dx) > stat("walk_keep") else 0.0
			position.y = move_toward(position.y, hover_y(), rise)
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
					if a == "dive":
						dive_x = hp_pos.x
					elif a == "mirror":
						var side := 1.0 if dx >= 0.0 else -1.0
						var mx := hp_pos.x + side * stat("mirror_dx")
						if room_w > 0.0:
							mx = clampf(mx, stat("spear_edge"), room_w - stat("spear_edge"))
						hazards.append({ "kind": "clone", "x": mx, "y": hover_y(), "t": 0.0, "hit": false, "warn": t })
		"breath_w":
			vel.x = 0.0
			breath_ang = (hc - mouth()).angle()
			if t <= 0.0:
				st = "breath"
				t = per_phase("breath_time")
		"breath":
			vel.x = 0.0
			var blen := stat("breath_len")
			var bhalf := stat("breath_half")
			if ng_bliz:
				var k := 1.0 - clampf(t / maxf(ngv("sweep_t", 1.6), 0.01), 0.0, 1.0)
				breath_ang = lerp_angle(bliz_a0, bliz_a1, k)
				blen = ngv("len", 520.0)
				bhalf = ngv("half", 0.34)
			if breath_cd <= 0.0 and in_cone(mouth(), breath_ang, blen, bhalf, hc) \
					and not pillar_between(pillars, mouth().x, hp_pos.x) and _hero_open():
				breath_cd = ngv("hit_cd", 0.45) if ng_bliz else stat("breath_hit_cd")
				hurt_hero(stat("dmg") * (ngv("dmg_breath", 0.5) if ng_bliz else stat("breath_dmg_mult")), Hit.Kind.PROJECTILE)
			if t <= 0.0:
				if ng_bliz:
					ng_bliz = false
					dive_x = hp_pos.x if room_w <= 0.0 else clampf(hp_pos.x, w, room_w - w)
					st = "dive"
					t = stat("dive_time")
					face = 1 if dive_x >= position.x else -1
				else:
					_rest(stat("breath_rest_add"))
		"spears_w":
			vel.x = 0.0
			if t <= 0.0:
				var rows: Array = stats.get("spear_offsets", [[0]])
				for x in spear_xs(hp_pos.x, rows[mini(phase, rows.size()) - 1], room_w, stat("spear_edge")):
					hazards.append({ "kind": "spear", "x": x, "t": 0.0, "hit": false, "done": false })
				_rest(stat("spears_rest_add"))
		"scythe_w":
			var goal := hp_pos.x - face * stat("scythe_reach")
			var glide := ngv("glide", 520.0) if ng_twin else stat("scythe_glide")
			vel.x = clampf((goal - position.x) / maxf(t, 0.05), -glide, glide)
			position.y = move_toward(position.y, hover_y(), rise)
			if t <= 0.0:
				vel.x = 0.0
				st = "scythe"
				t = stat("scythe_time")
				var sr := ngv("r", 250.0) if ng_twin else stat("scythe_r")
				if _sweep_hits(position + Vector2(0, -h * 0.5), face, sr, hc) and _hero_open():
					hurt_hero(stat("dmg") * (ngv("dmg", 1.1) if ng_twin else stat("scythe_dmg_mult")), Hit.Kind.STRIKE)
				ng_twin = false
		"scythe":
			vel.x = 0.0
			if t <= 0.0:
				_rest(0.0)
		"dive_w":
			vel.x = 0.0
			position.y = move_toward(position.y, stat("dive_top"), rise * 1.5)
			# The shadow tracks the hero, then locks for the last dive_lock of the wind-up.
			if t > windup(stat("dive_wind"), fast(), mw) * (1.0 - stat("dive_lock")):
				dive_x = hp_pos.x if room_w <= 0.0 else clampf(hp_pos.x, w, room_w - w)
			if t <= 0.0:
				st = "dive"
				t = stat("dive_time")
				face = 1 if dive_x >= position.x else -1
		"dive":
			var target := Vector2(dive_x, ground)
			var to := target - position
			var step := stat("dive_speed") * dt
			vel = Vector2.ZERO
			if to.length() <= step or t <= 0.0:
				position = target
				_land()
			else:
				position += to.normalized() * step
		"stuck":
			vel.x = 0.0
			if t <= 0.0:
				stuck_k = 1.0
				_rest(0.0)
		"summon_w":
			vel.x = 0.0
			if t <= 0.0:
				_summon(summon_queue.pop_front())
				_rest(0.0)
		"mirror_w":
			vel.x = 0.0
			if t <= 0.0:
				# Right after the double sweeps she breathes: no rest between.
				st = "breath_w"
				t = windup(stat("breath_wind"), fast(), mw)
		"roar":
			vel.x = 0.0
			if t <= 0.0:
				_rest(0.0)
	if st.begins_with("ng_"):
		_ng_tick(dt, hp_pos)
	_phase_mech(dt, hp_pos)
	_tick_hazards(dt, hp_pos)

# ---------------- phase mechanics (boss-fights.md §3.3) ----------------

## Phase 2 «Зеркала»: ice doubles {x, alive, respawn, flash} beside her. They
## copy her breath (each breathes its own cone); the real one has a shadow and
## breath steam. A hero swing next to a double shatters it (it grows back).
## Every p2_swap_every s she trades places with a double (a burst of frost).
var decoys: Array[Dictionary] = []
var swap_t: float = 0.0
## Phase 3 «Стужа»: braziers {x, lit, hits}, the hero's cold 0..1, the wind
## direction (-1/1) and its timer, the douse timer and target.
var braziers: Array[Dictionary] = []
var cold: float = 0.0
var wind_dir: int = 1
var wind_t: float = 0.0
var douse_t: float = 0.0
var douse_i: int = -1
var _acted_hooked: bool = false

## Hook for the phase mechanics of the boss (Кощей overrides it).
func _phase_mech(dt: float, hp_pos: Vector2) -> void:
	if not _acted_hooked:
		_acted_hooked = true
		Events.hero_acted.connect(_on_hero_acted)
	if phase == 2:
		_tick_decoys(dt, hp_pos)
	elif phase >= 3:
		_tick_frost(dt, hp_pos)

func _on_hero_acted(action: StringName, _power: float) -> void:
	if dead or action != &"swing":
		return
	var hp := hero_pos()
	if phase == 2:
		for d in decoys:
			if bool(d.alive) and absf(hp.x - float(d.x)) < stat("p2_decoy_hit_r") and absf(hp.y - hover_y()) < 260.0:
				d.alive = false
				d.respawn = stat("p2_decoy_respawn")
				d.flash = 0.4
				if world:
					world.add_shake(5.0)
	elif phase >= 3:
		for b in braziers:
			if not bool(b.lit) and absf(hp.x - float(b.x)) < stat("p3_brazier_hit_r"):
				b.hits = int(b.hits) + 1
				if int(b.hits) >= int(stat("p3_relight_hits")):
					b.lit = true
					b.hits = 0

## Decoy xs beside her: ±p2_decoy_dx, kept in the room. Pure.
static func decoy_xs(x: float, dx: float, room_w: float, edge: float) -> Array[float]:
	var out: Array[float] = []
	for s: float in [-1.0, 1.0]:
		var v := x + s * dx
		if room_w > 0.0 and (v < edge or v > room_w - edge):
			v = x - s * dx * 2.0
		out.append(clampf(v, edge, room_w - edge) if room_w > 0.0 else v)
	return out

func _tick_decoys(dt: float, hp_pos: Vector2) -> void:
	if decoys.is_empty():
		for x in decoy_xs(position.x, stat("p2_decoy_dx"), room_w, stat("spear_edge")):
			decoys.append({ "x": x, "alive": true, "respawn": 0.0, "flash": 0.6 })
		swap_t = stat("p2_swap_every")
	var xs := decoy_xs(position.x, stat("p2_decoy_dx"), room_w, stat("spear_edge"))
	for i in decoys.size():
		var d := decoys[i]
		d.flash = maxf(float(d.flash) - dt, 0.0)
		d.x = move_toward(float(d.x), xs[i], 260.0 * dt)
		if not bool(d.alive):
			d.respawn = float(d.respawn) - dt
			if float(d.respawn) <= 0.0:
				d.alive = true
				d.flash = 0.6
	# their breath copies hers
	if st == "breath":
		var hc := hp_pos - Vector2(0, Player.H / 2.0)
		for d in decoys:
			if not bool(d.alive):
				continue
			var m := Vector2(float(d.x), position.y) + Vector2(face * w * 0.2, -h * stat("breath_mouth_y"))
			var ang := (hc - m).angle() if t > per_phase("breath_time") - 0.05 else float(d.get("ang", (hc - m).angle()))
			d.ang = ang
			if breath_cd <= 0.0 and in_cone(m, ang, stat("breath_len"), stat("breath_half"), hc) and _hero_open():
				breath_cd = stat("breath_hit_cd")
				hurt_hero(stat("dmg") * stat("breath_dmg_mult"), Hit.Kind.PROJECTILE)
	swap_t -= dt
	if swap_t <= 0.0 and st == "idle":
		swap_t = stat("p2_swap_every")
		var alive := decoys.filter(func(d: Dictionary) -> bool: return bool(d.alive))
		if not alive.is_empty():
			var d: Dictionary = alive[rng.randi() % alive.size()]
			var old := position.x
			position.x = float(d.x)
			d.x = old
			d.flash = 0.5
			flash = 0.2
			attack_log.append("swap")

## Brazier xs from the row (fractions of the room). Pure.
static func brazier_xs(fracs: Array, room_w: float) -> Array[float]:
	var out: Array[float] = []
	for f: Variant in fracs:
		out.append(float(f) * (room_w if room_w > 0.0 else 2200.0))
	return out

## Cold after dt: up away from a lit brazier, down near one. Pure.
static func cold_step(c: float, warm: bool, rate: float, warm_rate: float, dt: float) -> float:
	return clampf(c + (-warm_rate if warm else rate) * dt, 0.0, 1.0)

func _tick_frost(dt: float, hp_pos: Vector2) -> void:
	if braziers.is_empty():
		decoys.clear()
		for x in brazier_xs(stats.get("p3_braziers", [0.2, 0.5, 0.8]), room_w):
			braziers.append({ "x": x, "lit": true, "hits": 0 })
		wind_t = stat("p3_wind_flip")
		douse_t = stat("p3_douse_first")
	var p := hero()
	# the wind pushes him toward one edge
	wind_t -= dt
	if wind_t <= 0.0:
		wind_t = stat("p3_wind_flip")
		wind_dir = -wind_dir
	if p and not p.dead:
		p.position.x += wind_dir * stat("p3_wind") * dt
		if room_w > 0.0:
			p.position.x = clampf(p.position.x, Player.W, room_w - Player.W)
	# cold
	var warm := braziers.any(func(b: Dictionary) -> bool: return bool(b.lit) and absf(hp_pos.x - float(b.x)) < stat("p3_brazier_r"))
	cold = cold_step(cold, warm, stat("p3_cold_rate"), stat("p3_warm_rate"), dt)
	if cold >= 1.0 and p and not p.dead:
		cold = stat("p3_cold_reset")
		var keep := p.velocity
		hurt_hero(stat("dmg") * stat("p3_freeze_dmg_mult"), Hit.Kind.TICK)
		p.velocity = keep
		say(String((stats.get("lines", {}) as Dictionary).get("freeze", "")), 1.2)
	# she douses the lit brazier nearest the hero
	if douse_i >= 0:
		douse_t -= dt
		if douse_t <= 0.0:
			braziers[douse_i].lit = false
			braziers[douse_i].hits = 0
			douse_i = -1
			douse_t = stat("p3_douse_every")
	else:
		douse_t -= dt
		if douse_t <= 0.0:
			var best := -1
			for i in braziers.size():
				if bool(braziers[i].lit) and (best < 0 or absf(float(braziers[i].x) - hp_pos.x) < absf(float(braziers[best].x) - hp_pos.x)):
					best = i
			if best >= 0:
				douse_i = best
				douse_t = windup(stat("p3_douse_warn"), fast(), stat("min_windup"))
				attack_log.append("douse")
			else:
				douse_t = stat("p3_douse_every")

## What the fight shows now (boss check screenshots).
func check_moment() -> String:
	if in_stage():
		return stage_moment()
	if phase >= 3 and douse_i >= 0:
		return "warn"
	if phase >= 3 and braziers.any(func(b: Dictionary) -> bool: return not bool(b.lit)):
		return "doused"
	if phase >= 3 and cold > 0.6:
		return "cold"
	if st == "stuck":
		return "open"
	if phase == 2 and st == "breath":
		return "attack"
	if st.ends_with("_w") and t < 0.3:
		return "warn"
	return ""

## Draws the current frame of the drawn skin at `at` (world) tinted `mod`.
func _draw_skin_copy(cv: CanvasItem, at: Vector2, mod: Color) -> bool:
	for c in get_children():
		if c is DrawnEnemyVisual:
			var spr: Sprite2D = (c as DrawnEnemyVisual)._sprite
			if spr == null or spr.texture == null:
				return false
			var tex := spr.texture
			var fw := tex.get_width() / maxi(spr.hframes, 1)
			var fh := tex.get_height() / maxi(spr.vframes, 1)
			var fx := spr.frame % maxi(spr.hframes, 1)
			var fy := spr.frame / maxi(spr.hframes, 1)
			var xf := Transform2D(0.0, at) * (c as Node2D).transform * spr.transform
			cv.draw_set_transform_matrix(xf)
			cv.draw_texture_rect_region(tex, Rect2(spr.offset, Vector2(fw, fh)), Rect2(fx * fw, fy * fh, fw, fh), mod)
			cv.draw_set_transform_matrix(Transform2D.IDENTITY)
			return true
	return false

func _draw_phase_fx() -> void:
	var g := ground()
	if phase == 2 and not dead:
		# her shadow (only the real one has it)
		_fx.draw_set_transform(Vector2(position.x, g - 2.0), 0.0, Vector2(1.0, 0.22))
		PaintFx.circle(_fx, Vector2.ZERO, w * 0.7, Color(0, 0, 0, 0.55))
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for d in decoys:
			var at := Vector2(float(d.x), position.y)
			if bool(d.alive):
				var mod := Color(0.7, 0.9, 1.0, 0.85)
				if not _draw_skin_copy(_fx, at, mod):
					_draw_figure(_fx, Color(0.75, 0.9, 1.0, 0.8), 0.8, st, anim, phase, at)
				if st == "breath":
					var m := at + Vector2(face * w * 0.2, -h * stat("breath_mouth_y"))
					var ang := float(d.get("ang", 0.0))
					var len := stat("breath_len")
					var half := stat("breath_half")
					PaintFx.colored_polygon(_fx, PackedVector2Array([m, m + Vector2.from_angle(ang - half) * len, m + Vector2.from_angle(ang + half) * len]), Color(0.8, 0.95, 1.0, 0.35))
			if float(d.flash) > 0.0:
				var k := float(d.flash) / 0.6
				for i in 8:
					var a := TAU * i / 8.0
					PaintFx.line(_fx, at + Vector2(0, -h * 0.5), at + Vector2(0, -h * 0.5) + Vector2.from_angle(a) * (40.0 + 80.0 * (1.0 - k)), Color(0.85, 0.95, 1.0, k), 4.0)
	if phase >= 3:
		var v := get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect() if is_inside_tree() and get_viewport() else Rect2(0, g - 640.0, 1280, 720)
		# blowing snow, toward the wind
		for i in 40:
			var sx := fposmod(i * 97.0 + anim * 520.0 * wind_dir, v.size.x) + v.position.x
			var sy := v.position.y + fposmod(i * 53.0 + anim * 60.0, v.size.y)
			PaintFx.line(_fx, Vector2(sx, sy), Vector2(sx - wind_dir * 26.0, sy - 3.0), Color(1, 1, 1, 0.55), 2.0)
		for i in braziers.size():
			var b := braziers[i]
			var bx := float(b.x)
			var rim := stat("p3_brazier_rim") if _braz else 50.0
			if _braz:
				if bool(b.lit):
					# each brazier flickers out of step with the others
					_braz.draw(_fx, "brazier", "lit", anim + i * 0.37, Vector2(bx, g), 1)
				else:
					_braz.draw_lower(_fx, "brazier", "lit", 0, Vector2(bx, g), rim, Color(0.72, 0.8, 0.95))
			else:
				PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(bx - 26, g - 50), Vector2(bx + 26, g - 50), Vector2(bx + 14, g), Vector2(bx - 14, g)]), Color("#3a3036"))
				PaintFx.polyline(_fx, PackedVector2Array([Vector2(bx - 26, g - 50), Vector2(bx + 26, g - 50), Vector2(bx + 14, g), Vector2(bx - 14, g), Vector2(bx - 26, g - 50)]), Color(0.02, 0.02, 0.04), 4.0)
				if bool(b.lit):
					for f in 3:
						var fh := 40.0 + 14.0 * sin(anim * 11.0 + f * 2.0)
						PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(bx - 18 + f * 12, g - 50), Vector2(bx - 12 + f * 12, g - 50 - fh), Vector2(bx - 6 + f * 12, g - 50)]), Color(1.0, 0.6 + f * 0.12, 0.15, 0.9))
			if bool(b.lit):
				PaintFx.arc(_fx, Vector2(bx, g - rim * 0.6), stat("p3_brazier_r"), PI, TAU, 32, Color(1.0, 0.7, 0.3, 0.35), 3.0)
			else:
				if _braz:
					_draw_ice_cap(bx, g - rim)
				else:
					PaintFx.rect(_fx, Rect2(bx - 22, g - 56, 44, 8), Color(0.85, 0.95, 1.0))
				var need := int(stat("p3_relight_hits")) - int(b.hits)
				_fx.draw_string(UiFont.get_font(), Vector2(bx - 30, g - rim - 20), Loc.t("удар ×%d") % need, HORIZONTAL_ALIGNMENT_CENTER, 60, UiFont.px(14), Color(1.0, 0.85, 0.5))
			if i == douse_i:
				var th := threat_col(douse_t)
				PaintFx.dashed_line(_fx, mouth(), Vector2(bx, g - rim), th, 4.0, 12.0)
				PaintFx.arc(_fx, Vector2(bx, g - rim + 10.0), 34.0, 0.0, TAU, 24, th, 4.0)
		# the hero's cold meter
		var p := hero()
		if p and not p.dead and not in_stage():
			var at2 := p.position + Vector2(-30, -Player.H - 26.0)
			PaintFx.rect(_fx, Rect2(at2, Vector2(60, 7)), Color(0, 0, 0, 0.7))
			PaintFx.rect(_fx, Rect2(at2, Vector2(60 * cold, 7)), Color(0.6, 0.85, 1.0).lerp(Color.WHITE, cold))
			PaintFx.rect(_fx, Rect2(at2, Vector2(60, 7)), Color(0.02, 0.02, 0.04), false, 2.0)

## Ice over a doused brazier's bowl (rim line at `rim_y`): a lumpy dome with
## icicles hanging over the lip, pale ice with the ink outline, like the snow on
## the drawn rim. Points from ice_cap_points().
func _draw_ice_cap(bx: float, rim_y: float) -> void:
	var pts := ice_cap_points(bx, rim_y)
	PaintFx.colored_polygon(_fx, pts, Color(0.84, 0.93, 1.0))
	var ring := pts.duplicate()
	ring.append(pts[0])
	PaintFx.polyline(_fx, ring, Color(0.055, 0.04, 0.03), 2.5)
	# a glint along the dome
	PaintFx.line(_fx, Vector2(bx - 12, rim_y - 5), Vector2(bx - 3, rim_y - 7), Color(1, 1, 1, 0.9), 2.0)

## Outline of the ice cap, clockwise from its left end. Pure (deterministic):
## a dome 28 px wide each side and up to 9 px high with three lumps, the lip
## along the rim with four icicles of 5-9 px.
static func ice_cap_points(bx: float, rim_y: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var hw := 28.0
	for i in 9:
		var t := float(i) / 8.0
		var x := -hw + t * hw * 2.0
		var lump := 1.0 + 0.18 * sin(t * PI * 3.0)
		pts.append(Vector2(bx + x, rim_y - sin(t * PI) * 9.0 * lump))
	# the lip back right to left with icicles
	var drips := [[18.0, 7.0], [7.0, 5.0], [-6.0, 9.0], [-17.0, 6.0]]
	pts.append(Vector2(bx + hw - 1.0, rim_y + 3.0))
	for d: Array in drips:
		var dx := float(d[0])
		pts.append(Vector2(bx + dx + 3.0, rim_y + 3.0))
		pts.append(Vector2(bx + dx, rim_y + 3.0 + float(d[1])))
		pts.append(Vector2(bx + dx - 3.0, rim_y + 3.0))
	pts.append(Vector2(bx - hw + 1.0, rim_y + 3.0))
	return pts

# ---------------- NG+ moves (artifacts-and-secrets §3.7) ----------------

var ng_twin: bool = false
var ng_bliz: bool = false
var bliz_a0: float = 0.0
var bliz_a1: float = 0.0

func _ng_begin(id: String, _hp_pos: Vector2) -> void:
	if id == "morena_blizzard":
		position.y = maxf(position.y - ngv("rise", 300.0), stat("dive_top"))

func _ng_fire(id: String, hp_pos: Vector2) -> void:
	match id:
		"morena_ice_path":
			var n := int(ngv("n", 8))
			var dir := 1.0 if hp_pos.x >= position.x else -1.0
			for i in n:
				var x := position.x + dir * ngv("gap", 120.0) * (i + 1)
				if room_w > 0.0 and (x < stat("spear_edge") or x > room_w - stat("spear_edge")):
					continue
				hazards.append({ "kind": "spear", "x": x, "t": -ngv("step_t", 0.12) * i, "hit": false, "done": false,
					"warn": ngv("warn", 0.6), "act": ngv("act", 0.3), "w": ngv("w", 60.0), "dmgk": ngv("dmg", 0.9), "pillar_ok": i == n - 1 })
			_rest(stat("spears_rest_add"))
		"morena_twin_scythe":
			var side := 1.0 if position.x < hp_pos.x else -1.0
			var cx := hp_pos.x + side * ngv("dx", 230.0)
			if room_w > 0.0:
				cx = clampf(cx, stat("spear_edge"), room_w - stat("spear_edge"))
			var glide_t := clampf(absf(hp_pos.x - position.x) / maxf(ngv("glide", 520.0), 1.0), 0.3, 1.0)
			hazards.append({ "kind": "clone", "x": cx, "y": hover_y(), "t": 0.0, "hit": false, "warn": glide_t,
				"r": ngv("clone_r", 200.0), "dmgk": ngv("dmg_clone", 0.9) })
			ng_twin = true
			face = int(signf(hp_pos.x - position.x)) if hp_pos.x != position.x else face
			st = "scythe_w"
			t = glide_t
		"morena_blizzard":
			ng_bliz = true
			var m := mouth()
			var g := ground()
			var lx := 40.0
			var rx := room_w - 40.0 if room_w > 0.0 else m.x + 900.0
			var from_left := hp_pos.x > m.x
			bliz_a0 = (Vector2(lx if from_left else rx, g) - m).angle()
			bliz_a1 = (Vector2(rx if from_left else lx, g) - m).angle()
			breath_ang = bliz_a0
			st = "breath"
			t = ngv("sweep_t", 1.6)
		_:
			_rest(0.0)

## The painted effect for a shared move role (breath, spear, arc, land, clone,
## pillar): Морена's names; Кощей overrides with his own (KoscheiBoss).
func fxn(role: String) -> String:
	return String({ "breath": "breath", "spear": "spear", "arc": "scythe_arc", "land": "snow_burst",
		"clone": "ice_clone", "pillar": "ice_pillar" }.get(role, ""))

func _land() -> void:
	var i := pillar_near(pillars, position.x, stat("pillar_hit_r"))
	st = "stuck"
	fx_burst(fxn("land"), Vector2(position.x, ground() + 8.0), "", BossFx.FOOT, 150.0)
	if i >= 0:
		fx_burst(fxn("pillar"), Vector2(pillars[i], ground() + 6.0), "out", BossFx.FOOT, stat("pillar_h") * 1.1)
		pillars.remove_at(i)
		pillar_breaks += 1
		t = stat("dive_stuck_pillar")
		stuck_k = stat("dive_pillar_mult")
		if world:
			world.add_shake(stat("dive_pillar_shake"))
	else:
		t = per_phase("dive_stuck")
		stuck_k = 1.0
		if world:
			world.add_shake(stat("dive_shake"))

## Half-circle sweep in front: within r of c and not more than scythe_back behind.
func _sweep_hits(c: Vector2, dir: int, r: float, p: Vector2) -> bool:
	return c.distance_to(p) <= r and (p.x - c.x) * dir >= -stat("scythe_back")

func _tick_hazards(dt: float, hp_pos: Vector2) -> void:
	var hc := hp_pos - Vector2(0, Player.H / 2.0)
	var dmg := stat("dmg")
	var warn := stat("spear_warn")
	for hz: Dictionary in hazards:
		hz.t = float(hz.t) + dt
		match String(hz.kind):
			"spear":
				var sw := float(hz.get("warn", warn))
				if not hz.hit and hz.t > sw and hz.t < sw + float(hz.get("act", stat("spear_act"))) \
						and absf(hp_pos.x - float(hz.x)) < float(hz.get("w", stat("spear_w"))) / 2.0 + Player.W / 2.0 and _hero_open():
					hz.hit = true
					hurt_hero(dmg * float(hz.get("dmgk", stat("spear_dmg_mult"))), Hit.Kind.PROJECTILE)
				if not hz.done and hz.t >= sw:
					hz.done = true
					if world:
						world.add_shake(4.0)
					if bool(hz.get("pillar_ok", true)) and pillars.size() < int(stat("pillar_max")) and pillar_near(pillars, float(hz.x), stat("pillar_w")) < 0 \
							and rng.randf() < stat("pillar_chance"):
						pillars.append(float(hz.x))
			"clone":
				if not hz.hit and hz.t >= float(hz.warn):
					hz.hit = true
					fx_burst(fxn("clone"), Vector2(float(hz.x), float(hz.y) + 6.0), "", BossFx.FOOT, h * 1.05, hp_pos.x < float(hz.x), 10.0)
					var c := Vector2(float(hz.x), float(hz.y) - h * 0.5)
					var dir := 1 if hp_pos.x >= float(hz.x) else -1
					if _sweep_hits(c, dir, float(hz.get("r", stat("scythe_r") * stat("mirror_r_k"))), hc) and _hero_open():
						hurt_hero(dmg * float(hz.get("dmgk", stat("mirror_dmg_mult"))), Hit.Kind.STRIKE)
	var spear_end := warn + stat("spear_act") + 0.25
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool:
		if hz.kind == "spear":
			return float(hz.t) < float(hz.get("warn", warn)) + float(hz.get("act", stat("spear_act"))) + 0.25
		return float(hz.t) < float(hz.get("warn", 0.0)) + stat("mirror_act")))

# ---------------- light and drawing ----------------

func _draw() -> void:
	if _skin_draw():
		return
	if dead:
		var k := clampf(_linger / maxf(stat("death_linger"), 0.01), 0.0, 1.0)
		draw_set_transform(Vector2(0, h * 0.6 * k), 0.0, Vector2(face, 1.0 - 0.6 * k))
	else:
		_draw_windup_glow()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(face, 1))
	var c := Color.WHITE if flash > 0.0 else Color(String(stats.color))
	var a := 1.0 - (clampf(_linger / maxf(stat("death_linger"), 0.01), 0.0, 1.0) if dead else 0.0)
	_draw_figure(self, c, a, st, anim, phase)
	_draw_windup_outline(_robe())
	eye_pts.assign([Vector2(-6.0 * face, -h * 0.86), Vector2(6.0 * face, -h * 0.86)])
	eye_size = 3.5
	_draw_overlay()

func _robe() -> PackedVector2Array:
	return PackedVector2Array([Vector2(-w * 0.55, 0), Vector2(-w * 0.28, -h * 0.7), Vector2(-w * 0.18, -h * 0.8),
		Vector2(w * 0.18, -h * 0.8), Vector2(w * 0.28, -h * 0.7), Vector2(w * 0.55, 0), Vector2(w * 0.2, -h * 0.06), Vector2(0, 0), Vector2(-w * 0.2, -h * 0.06)])

## Her figure on canvas `cv` (herself, or the fx layer for the ice double):
## symmetric robe, pale face, icicle crown, the sickle.
func _draw_figure(cv: CanvasItem, c: Color, alpha: float, state: String, tm: float, ph: int, at: Vector2 = Vector2.ZERO) -> void:
	var robe := _robe()
	for i in robe.size():
		robe[i] += at
	PaintFx.colored_polygon(cv, robe, Color(c, alpha))
	PaintFx.polyline(cv, robe + PackedVector2Array([robe[0]]), Color(Color(String(stats.robe_edge)), 0.9 * alpha), 2.0)
	# frost hem trailing under her: she floats
	for i in 5:
		var hx := -w * 0.4 + i * w * 0.2
		PaintFx.line(cv, at + Vector2(hx, 0), at + Vector2(hx + sin(tm * 2.0 + i) * 6.0, 18.0 + (i % 2) * 10.0), Color(Color(String(stats.crown)), 0.4 * alpha), 3.0)
	var head := at + Vector2(0, -h * 0.86)
	PaintFx.circle(cv, head, 15.0, Color(Color(String(stats.face)), alpha))
	# icicle crown, symmetric
	var crown := Color(String(stats.crown))
	for i in 7:
		var cx := -18.0 + i * 6.0
		var tall := 14.0 + (12.0 if i == 3 else (6.0 if i == 2 or i == 4 else 0.0))
		PaintFx.colored_polygon(cv, PackedVector2Array([head + Vector2(cx - 3.0, -10.0), head + Vector2(cx, -10.0 - tall), head + Vector2(cx + 3.0, -10.0)]), Color(crown, alpha))
	var eye := Color(String(stats.rage_eye)) if ph >= 2 else Color(String(stats.eye))
	if not dead:
		PaintFx.circle(cv, head + Vector2(-6, 0), 3.5, Color(eye, alpha))
		PaintFx.circle(cv, head + Vector2(6, 0), 3.5, Color(eye, alpha))
	if state == "breath_w" or state == "breath":
		PaintFx.circle(cv, head + Vector2(w * 0.2, 8.0), 5.0, Color(crown, 0.8 * alpha))
	# the sickle: raised in the wind-ups, swung low in the sweep
	var sh := at + Vector2(w * 0.22, -h * 0.62)
	var hand: Vector2
	if state == "scythe_w" or state == "spears_w" or state == "dive_w" or state == "mirror_w":
		hand = sh + Vector2(24.0, -90.0)
	elif state == "scythe":
		hand = sh + Vector2(110.0, 50.0)
	else:
		hand = sh + Vector2(30.0, 60.0 + sin(tm * 1.4) * 6.0)
	PaintFx.line(cv, sh, hand, Color(c.lightened(0.25), alpha), 6.0)
	var blade := Color(String(stats.sickle))
	PaintFx.arc(cv, hand + Vector2(18.0, 0), 22.0, PI * 0.9, PI * 2.1, 14, Color(blade, alpha), 5.0)

## Hazards, pillars, cones and shadows, world space, above the room.
func _draw_fx() -> void:
	_draw_phase_fx()
	var ground := ground()
	var ice := Color(String(stats.crown))
	# fix-plan P1-2 (2): one threat colour from the settings, never the biome's
	var threat := GameSettings.threat()
	for x in pillars:
		var pw := stat("pillar_w") / 2.0
		var ph := stat("pillar_h")
		if _pillar_tex:
			var tw := _pillar_tex.get_width() * ph / _pillar_tex.get_height()
			_fx.draw_texture_rect(_pillar_tex, Rect2(x - tw * 0.5, ground - ph + 4.0, tw, ph), false)
			continue
		var poly := PackedVector2Array([Vector2(x - pw, ground), Vector2(x - pw * 0.8, ground - ph * 0.8), Vector2(x - pw * 0.2, ground - ph),
			Vector2(x + pw * 0.5, ground - ph * 0.85), Vector2(x + pw, ground)])
		PaintFx.colored_polygon(_fx, poly, Color(Color("#5f86b0"), 0.92))
		PaintFx.polyline(_fx, poly + PackedVector2Array([poly[0]]), Color("#e8f6ff"), 2.0)
		PaintFx.line(_fx, Vector2(x - pw * 0.3, ground - 10.0), Vector2(x - pw * 0.1, ground - ph * 0.9), Color(1, 1, 1, 0.6), 3.0)
	if not dead and (st == "breath_w" or st == "breath"):
		var o := mouth()
		var len := stat("breath_len")
		var half := stat("breath_half")
		var pts := PackedVector2Array([o])
		for i in 9:
			var ang := breath_ang - half + 2.0 * half * i / 8.0
			pts.append(o + Vector2.from_angle(ang) * len)
		if st == "breath_w":
			var k := 1.0 - clampf(t / maxf(stat("breath_wind"), 0.01), 0.0, 1.0)
			var th := LairBoss.threat_col(t)
			PaintFx.colored_polygon(_fx, pts, Color(th, LairBoss.zone_fill(k)))
			PaintFx.polyline(_fx, pts + PackedVector2Array([o]), Color(0.03, 0.0, 0.0, 0.9), 7.0)
			PaintFx.polyline(_fx, pts + PackedVector2Array([o]), th, 4.0)
		elif _draw_breath_art(o, len, half):
			pass
		else:
			PaintFx.colored_polygon(_fx, pts, Color(Color("#e8f6ff"), 0.55))
			for i in 7:
				var dir2 := Vector2.from_angle(breath_ang - half + 2.0 * half * fmod(anim * 3.0 + i * 0.37, 1.0))
				var r0 := fmod(anim * 900.0 + i * 140.0, len)
				PaintFx.line(_fx, o + dir2 * r0, o + dir2 * minf(r0 + 60.0, len), ice, 3.0)
			PaintFx.polyline(_fx, pts + PackedVector2Array([o]), Color(ice, 0.9), 2.0)
	if not dead and (st == "dive_w" or st == "dive"):
		var k2 := 1.0 if st == "dive" else 1.0 - clampf(t / maxf(stat("dive_wind"), 0.01), 0.0, 1.0)
		PaintFx.colored_polygon(_fx, Room._oval(Vector2(dive_x, ground - 2.0), 40.0 + 30.0 * k2, 9.0), Color(threat, LairBoss.zone_fill(k2)))
		PaintFx.arc(_fx, Vector2(dive_x, ground - 2.0), 46.0 + 30.0 * k2, PI, TAU, 16, Color(0.03, 0.0, 0.0, 0.9), 7.0)
		PaintFx.arc(_fx, Vector2(dive_x, ground - 2.0), 46.0 + 30.0 * k2, PI, TAU, 16, LairBoss.threat_col(t if st == "dive_w" else 0.0), 4.0)
	if not dead and (st == "scythe_w" or st == "scythe"):
		var cc := position + Vector2(0, -h * 0.5)
		var r := stat("scythe_r")
		var a0 := -PI / 2.0 if face > 0 else PI / 2.0
		if st == "scythe_w":
			PaintFx.arc(_fx, cc, r, a0, a0 + PI * face, 24, Color(0.03, 0.0, 0.0, 0.9), 7.0)
			PaintFx.arc(_fx, cc, r, a0, a0 + PI * face, 24, LairBoss.threat_col(t), 4.0)
		else:
			var ar := BossFx.row(fx_id(), fxn("arc"))
			var ak := 1.0 - clampf(t / maxf(stat("scythe_time"), 0.01), 0.0, 1.0)
			if not BossFx.draw(_fx, fx_id(), fxn("arc"), BossFx.frame_k(ar, "", ak), cc + Vector2(face * r * 0.25, 0.0),
					r * 1.7, 0.0, face < 0, BossFx.MID):
				PaintFx.arc(_fx, cc, r, a0, a0 + PI * face, 24, Color("#f3f8ff"), 14.0)
				PaintFx.arc(_fx, cc, r - 10.0, a0, a0 + PI * face, 24, Color(ice, 0.8), 6.0)
	var warn := stat("spear_warn")
	for hz: Dictionary in hazards:
		var hx := float(hz.x)
		match String(hz.kind):
			"spear":
				var tt := float(hz.t)
				var top := stat("spear_top")
				var sw := float(hz.get("w", stat("spear_w"))) / 2.0
				warn = float(hz.get("warn", stat("spear_warn")))
				if tt < 0.0:
					continue
				if tt < warn:
					var k3 := tt / warn
					PaintFx.colored_polygon(_fx, Room._oval(Vector2(hx, ground - 2.0), sw * (0.5 + 0.6 * k3), 7.0), Color(LairBoss.threat_col(warn - tt), LairBoss.zone_fill(k3) + 0.3))
					PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(hx - 10.0, top), Vector2(hx, top + 46.0), Vector2(hx + 10.0, top)]), Color(ice, 0.5 + 0.5 * k3))
					PaintFx.line(_fx, Vector2(hx, top + 50.0), Vector2(hx, ground), Color(threat, 0.3 + 0.4 * k3), 3.0)
				else:
					var k4 := clampf((tt - warn) / float(hz.get("act", stat("spear_act"))), 0.0, 1.0)
					var tip := lerpf(top + 46.0, ground, minf(k4 * 2.5, 1.0))
					if _draw_spear_art(hx, tip, k4, ground):
						continue
					PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(hx - sw * 0.4, tip - 90.0), Vector2(hx, tip), Vector2(hx + sw * 0.4, tip - 90.0)]), Color("#e8f6ff"))
					PaintFx.polyline(_fx, PackedVector2Array([Vector2(hx - sw * 0.4, tip - 90.0), Vector2(hx, tip), Vector2(hx + sw * 0.4, tip - 90.0)]), ice, 2.0)
			"clone":
				var k5 := clampf(float(hz.t) / maxf(float(hz.warn), 0.01), 0.0, 1.0)
				var skin := get_node_or_null("ArtSkin") as DrawnEnemyVisual
				if skin == null or not skin.draw_frame(_fx, "scythe" if hz.hit else "scythe_w", 1.0 if hz.hit else k5,
						Vector2(hx, float(hz.y)), -face, Color(0.62, 0.77, 0.91, 0.25 + 0.45 * k5)):
					_fx.draw_set_transform(Vector2(hx, float(hz.y)), 0.0, Vector2(-face, 1))
					_draw_figure(_fx, Color("#9fc4e8"), 0.25 + 0.45 * k5, "scythe" if hz.hit else "scythe_w", anim, phase)
					_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var cc2 := Vector2(hx, float(hz.y) - h * 0.5)
				var r2 := stat("scythe_r") * stat("mirror_r_k")
				if not hz.hit:
					PaintFx.circle(_fx, cc2, r2, Color(threat, LairBoss.zone_fill(k5) * 0.5))
					PaintFx.arc(_fx, cc2, r2, 0.0, TAU, 32, Color(0.03, 0.0, 0.0, 0.9), 7.0)
				PaintFx.arc(_fx, cc2, r2, 0.0, TAU, 32, LairBoss.threat_col(float(hz.warn) - float(hz.t)) if not hz.hit else Color("#f3f8ff"), 4.0 if not hz.hit else 12.0)

## The painted breath stretched along the cone from the mouth (its strip runs
## from the cell's left edge to the right). False when there is no art.
func _draw_breath_art(o: Vector2, len: float, half: float) -> bool:
	var br := BossFx.row(fx_id(), fxn("breath"))
	if br.is_empty():
		return false
	var cell: Array = br.get("cell", [1, 1])
	var dv := Vector2.from_angle(breath_ang)
	# as tall as the cone is wide at its end, but no wider than its length
	var hgt := minf(2.0 * len * tan(half) * 1.1, len * float(cell[1]) / float(cell[0]))
	var f := BossFx.frame_loop(br, "loop", anim, 10.0)
	return BossFx.draw(_fx, fx_id(), fxn("breath"), f, o, hgt, BossFx.rot_for(dv), BossFx.flip_for(dv), Vector2(0.0, 0.5))

## The painted spear: Морена's icicle falls from the ceiling (its tip at `tip`)
## and bursts on the floor; Кощей's bone spear rises out of the floor over the
## whole blow (k 0..1). False when there is no art.
func _draw_spear_art(x: float, tip: float, k: float, ground_y: float) -> bool:
	var n := fxn("spear")
	var r := BossFx.row(fx_id(), n)
	if r.is_empty():
		return false
	if BossFx.span(r, "fall").y > 0 and BossFx.span(r, "fall") != BossFx.span(r, ""):
		if k < 0.4:
			return BossFx.draw_shot(_fx, fx_id(), n, BossFx.frame_k(r, "fall", k / 0.4), Vector2(x, tip + 10.0), 190.0, 0.0, false,
				BossFx.FOOT, Vector2(0.0, 1200.0), BossFx.shot_hue(fx_id(), n), anim)
		return BossFx.draw(_fx, fx_id(), n, BossFx.frame_k(r, "hit", (k - 0.4) / 0.6), Vector2(x, ground_y + 8.0), 190.0)
	var fr := BossFx.frame_k(r, "", k)
	return BossFx.draw(_fx, fx_id(), n, fr, Vector2(x, ground_y + 8.0), 200.0)

# ---------------- Навья стадия «Зимняя Морена» (navi-turns.md §3.6) ----------------
# - Ледяной лес: six spear shadows around the hero (he stands between two);
#   every spear leaves an ice pillar for pillar_time s, then she inhales (a
#   dashed cone tracks him, breath_delay s) and breathes: a pillar between
#   them blocks it.
# - Три отражения: two ice doubles form on both sides of the hero and sweep low
#   along the floor one after the other (jump each), then she rises, a shadow
#   tracks him and locks (roll off it), she dives and is stuck, open.
# - Обруч стужи: the scythe ring glows and the lane she will glide shows; she
#   glides low through the hero (jump), an ice path of spikes rises behind
#   her (stand in the gaps between them); twice, turning back.
# Кощей (KoscheiBoss) plays his stages on the same parts (doubles, breath, bones).

## Stage hazards: {kind: nv_clone | nv_ice | nv_bone, x, t, warn, hit, ...}.
## Own list: _tick_hazards keeps only spears and clones.
var nv_hz: Array[Dictionary] = []
## Timed pillars of Ледяной лес {x, t: s left}; their xs stand in `pillars`.
var nv_pillars: Array[Dictionary] = []
## The spear xs of the running Ледяной лес (pillars rise there).
var nv_xs: Array[float] = []
## Steps left of the move (glides, teleports, dashes), its goal / start x, the
## direction, the one-hit flag of a body blow and the path spikes laid so far.
var nv_n: int = 0
var nv_x: float = 0.0
var nv_from: float = 0.0
var nv_dir: int = 1
var nv_hit: bool = false
var nv_laid: int = 0
## What follows the doubles: "dive" (Три отражения) or "breath" (Кощей).
var nv_then: String = ""
## The breath of the stage: s it lasts and its damage key in the move row.
var nv_breath_t: float = 0.0
var nv_breath_key: String = "dmg_breath"

## Spear xs of Ледяной лес: n spears `spacing` apart centred on the hero, so he
## stands in the middle gap; those outside [edge, room_w − edge] dropped. Pure.
static func forest_xs(hx: float, n: int, spacing: float, room_w: float, edge: float) -> Array[float]:
	var offs: Array = []
	for i in n:
		offs.append((float(i) - float(n - 1) / 2.0) * spacing)
	return spear_xs(hx, offs, room_w, edge)

## True when a low sweep centred at x (r each side, bh high) catches feet at hp:
## inside the reach and lower than bh above the floor (a jump clears it). Pure.
static func low_sweep_hits(x: float, r: float, bh: float, ground_y: float, hp: Vector2) -> bool:
	return absf(hp.x - x) <= r and hp.y > ground_y - bh

## True when a body / spike `half_w` wide at x and `band` high hits feet at hp. Pure.
static func band_hits(x: float, half_w: float, band: float, ground_y: float, hp: Vector2) -> bool:
	return absf(hp.x - x) < half_w + Player.W / 2.0 and hp.y > ground_y - band

## Goal of a glide from px through the hero at hx: `over` px past him, kept in
## [edge, room_w − edge]. Pure.
static func glide_goal(px: float, hx: float, over: float, room_w: float, edge: float) -> float:
	var d := 1.0 if hx >= px else -1.0
	var g := hx + d * over
	return clampf(g, edge, room_w - edge) if room_w > 0.0 else g

## Path spikes due after gliding `dist` px: one every `gap`, at most n. Pure.
static func path_count(dist: float, gap: float, n: int) -> int:
	return mini(int(absf(dist) / maxf(gap, 1.0)), n)

## How far the breath from o along `ang` goes before the nearest pillar ahead
## (its x) stops it; `len` when none is ahead. Pure.
static func breath_reach(o: Vector2, ang: float, xs: Array[float], len: float) -> float:
	var dx := cos(ang)
	var best := len
	for x in xs:
		if absf(dx) > 0.05 and signf(x - o.x) == signf(dx):
			best = minf(best, absf(x - o.x) / absf(dx))
	return best

func navi_plugged() -> bool:
	return true

func _on_stage_enter(_k: int) -> void:
	decoys.clear()
	braziers.clear()
	cold = 0.0
	douse_i = -1
	nv_hz.clear()
	nv_xs.clear()
	stuck_k = 1.0
	ng_twin = false
	ng_bliz = false

## An ice double at x that sweeps low at `warn` s (Три отражения, Морена в нём).
func _nv_clone(x: float, warn: float, dmgk: float) -> void:
	if room_w > 0.0:
		x = clampf(x, stat("spear_edge"), room_w - stat("spear_edge"))
	nv_hz.append({ "kind": "nv_clone", "x": x, "y": hover_y(), "t": 0.0, "warn": warn, "hit": false, "dmgk": dmgk,
		"r": nvv("sweep_r", 260.0), "bh": nvv("sweep_h", 100.0), "act": nvv("mirror_act", 0.25) })

## Starts the inhale (a dashed cone tracks the hero for `wind` s) of a breath
## lasting `time` s with damage key `key`.
func _nv_inhale(key: String, wind: float, time: float) -> void:
	nv_breath_key = key
	nv_breath_t = time
	st = "nv_inhale"
	t = nv_wind(wind)

func _nv_glide(hp_pos: Vector2) -> void:
	nv_from = position.x
	nv_x = glide_goal(position.x, hp_pos.x, nvv("r", 250.0), room_w, stat("spear_edge") + w * 0.5)
	nv_dir = 1 if nv_x >= position.x else -1
	face = nv_dir
	nv_hit = false
	nv_laid = 0
	st = "nv_glide"
	t = absf(nv_x - position.x) / maxf(nvv("glide", 560.0), 1.0) + 0.5

func _stage_begin(id: String, hp_pos: Vector2) -> void:
	nv_then = ""
	match id:
		"morena_n_triple_mirror":
			nv_then = String(stage_move.get("then", "dive"))
			var gap := nv_wind(nvv("mirror_wind", 0.8))
			# the far double first (he turns away from her), then the near one
			var near := -1.0 if position.x < hp_pos.x else 1.0
			var sides: Array[float] = [-near, near]
			for i in clampi(int(nvv("mirrors", 2)), 1, 2):
				_nv_clone(hp_pos.x + sides[i] * nvv("mirror_dx", 200.0), t + gap * i, nvv("dmg_clone", 1.0))

func _stage_windup(_dt: float, hp_pos: Vector2) -> void:
	breath_ang = ((hp_pos - Vector2(0, Player.H / 2.0)) - mouth()).angle()

func _stage_fire(id: String, hp_pos: Vector2) -> void:
	match id:
		"morena_n_ice_forest":
			var warn := maxf(nvv("spear_warn", stat("spear_warn")), stat("min_windup"))
			nv_xs = forest_xs(hp_pos.x, int(nvv("spears", 6)), nvv("spacing", 200.0), room_w, stat("spear_edge"))
			for x in nv_xs:
				hazards.append({ "kind": "spear", "x": x, "t": 0.0, "hit": false, "done": false, "warn": warn,
					"act": stat("spear_act"), "w": nvv("spear_w", stat("spear_w")), "dmgk": nvv("dmg_spear", 0.9), "pillar_ok": false })
			st = "nv_forest"
			t = warn
		"morena_n_triple_mirror":
			st = "nv_mirror"
			t = 0.0
		"morena_n_frost_ring":
			nv_n = int(nvv("glides", 2))
			_nv_glide(hp_pos)
		_:
			_rest(0.0)

func _stage_tick(dt: float, hp_pos: Vector2) -> void:
	var g := ground()
	var hc := hp_pos - Vector2(0, Player.H / 2.0)
	var rise := stat("rise_speed") * dt
	vel.x = 0.0
	match st:
		"nv_forest":
			if t <= 0.0:
				# every spear leaves a pillar for pillar_time s
				for x in nv_xs:
					if pillar_near(pillars, x, stat("pillar_w")) < 0 and rng.randf() < nvv("pillar_chance", 1.0):
						pillars.append(x)
						nv_pillars.append({ "x": x, "t": nvv("pillar_time", 6.0) })
				_nv_inhale("dmg_breath", nvv("breath_delay", 1.0), nvv("breath_time", 1.6))
		"nv_inhale":
			breath_ang = (hc - mouth()).angle()
			if t <= 0.0:
				st = "nv_breath"
				t = nv_breath_t
				breath_cd = 0.0
		"nv_breath":
			if breath_cd <= 0.0 and in_cone(mouth(), breath_ang, nvv("breath_len", stat("breath_len")), stat("breath_half"), hc) \
					and not pillar_between(pillars, mouth().x, hp_pos.x) and _hero_open():
				breath_cd = stat("breath_hit_cd")
				hurt_hero(nv_dmg(nv_breath_key), Hit.Kind.PROJECTILE)
			if t <= 0.0:
				_rest(stat("breath_rest_add"))
		"nv_mirror":
			if not nv_hz.any(func(hz: Dictionary) -> bool: return hz.kind == "nv_clone"):
				match nv_then:
					"breath":
						_nv_inhale("dmg_breath", stat("breath_wind"), nvv("breath_time", per_phase("breath_time")))
					"dive":
						st = "nv_rise"
						t = nv_wind(nvv("rise", stat("dive_wind")))
						nv_x = clampf(hp_pos.x, w, room_w - w) if room_w > 0.0 else hp_pos.x
					_:
						_rest(0.0)
		"nv_rise":
			position.y = move_toward(position.y, stat("dive_top"), rise * 1.5)
			# the shadow tracks the hero, then locks for the last dive_lock of the rise
			if t > nv_wind(nvv("rise", stat("dive_wind"))) * (1.0 - nvv("dive_lock", 0.6)):
				nv_x = clampf(hp_pos.x, w, room_w - w) if room_w > 0.0 else hp_pos.x
			if t <= 0.0:
				st = "nv_dive"
				t = stat("dive_time")
				face = 1 if nv_x >= position.x else -1
		"nv_dive":
			var target := Vector2(nv_x, g)
			var to := target - position
			var step := stat("dive_speed") * dt
			vel = Vector2.ZERO
			if to.length() <= step or t <= 0.0:
				position = target
				if absf(hp_pos.x - nv_x) < nvv("dive_r", 110.0) + Player.W / 2.0 and hp_pos.y > g - h * 0.7 and _hero_open():
					hurt_hero(nv_dmg("dmg_dive"), Hit.Kind.STRIKE)
				_land()
				st = "nv_stuck"
				if stuck_k <= 1.0:
					t = nvv("stuck", t)
			else:
				position += to.normalized() * step
		"nv_stuck":
			if t <= 0.0:
				stuck_k = 1.0
				_rest(0.0)
		"nv_glide":
			position.y = move_toward(position.y, g - nvv("lift", 18.0), rise * 2.0)
			position.x = move_toward(position.x, nv_x, nvv("glide", 560.0) * dt)
			if not nv_hit and band_hits(position.x, w * 0.5, nvv("band", 110.0), g, hp_pos) and _hero_open():
				nv_hit = true
				hurt_hero(nv_dmg("dmg"), Hit.Kind.STRIKE)
			# the ice path draws behind her as she goes
			var due := path_count(position.x - nv_from, nvv("path_gap", 120.0), int(nvv("path_n", 8)))
			while nv_laid < due:
				nv_laid += 1
				var px := nv_from + nv_dir * nvv("path_gap", 120.0) * nv_laid
				nv_hz.append({ "kind": "nv_ice", "x": px, "t": 0.0, "warn": maxf(nvv("path_warn", 0.6), stat("min_windup")),
					"act": nvv("path_act", 0.4), "w": nvv("path_w", 50.0), "bh": nvv("path_h", 60.0), "hit": false, "dmgk": nvv("dmg_path", 0.9) })
			if absf(position.x - nv_x) < 1.0 or t <= 0.0:
				nv_n -= 1
				if nv_n > 0:
					st = "nv_glide_w"
					t = nv_wind(nvv("glide_gap", 1.2))
				else:
					_rest(0.0)
		"nv_glide_w":
			position.y = move_toward(position.y, hover_y(), rise)
			if t <= 0.0:
				_nv_glide(hp_pos)
		_:
			_rest(0.0)

func _stage_hazards(dt: float, hp_pos: Vector2) -> void:
	# her own hazards (spears); no bog water in her stages
	_tick_hazards(dt, hp_pos)
	var g := ground()
	if st in ["idle", "roar", "nv_w", "nv_inhale", "nv_breath", "nv_mirror"]:
		position.y = move_toward(position.y, hover_y(), stat("rise_speed") * dt)
	breath_cd -= dt
	# timed pillars of Ледяной лес melt
	for pl in nv_pillars:
		pl.t = float(pl.t) - dt
		if float(pl.t) <= 0.0:
			var i := pillars.find(float(pl.x))
			if i >= 0:
				pillars.remove_at(i)
	nv_pillars.assign(nv_pillars.filter(func(pl: Dictionary) -> bool: return float(pl.t) > 0.0))
	var hc := hp_pos - Vector2(0, Player.H * 0.5)
	for hz in nv_hz:
		hz.t = float(hz.t) + dt
		match String(hz.kind):
			"nv_clone":
				if not bool(hz.hit) and float(hz.t) >= float(hz.warn):
					hz.hit = true
					if low_sweep_hits(float(hz.x), float(hz.r), float(hz.bh), g, hp_pos) and _hero_open():
						hurt_hero(stat("dmg") * float(hz.dmgk), Hit.Kind.STRIKE)
			"nv_ice":
				if not bool(hz.hit) and float(hz.t) > float(hz.warn) and float(hz.t) < float(hz.warn) + float(hz.act) \
						and band_hits(float(hz.x), float(hz.w) / 2.0, float(hz.bh), g, hp_pos) and _hero_open():
					hz.hit = true
					hurt_hero(stat("dmg") * float(hz.dmgk), Hit.Kind.PROJECTILE)
			"nv_bone":
				if float(hz.t) > float(hz.warn):
					hz.x = float(hz.x) + int(hz.dir) * float(hz.speed) * dt
					if not bool(hz.hit) and absf(float(hz.x) - hc.x) < 26.0 and absf(float(hz.y) - hc.y) < Player.H * 0.5 + 8.0 and _hero_open():
						hz.hit = true
						hurt_hero(stat("dmg") * float(hz.dmgk), Hit.Kind.PROJECTILE)
	var rw := room_w if room_w > 0.0 else 100000.0
	nv_hz.assign(nv_hz.filter(func(hz: Dictionary) -> bool:
		if hz.kind == "nv_bone":
			return float(hz.x) > -60.0 and float(hz.x) < rw + 60.0 and float(hz.t) < 6.0
		return float(hz.t) < float(hz.warn) + float(hz.get("act", 0.25)) + 0.2))

func _stage_face_locked() -> bool:
	return st in ["nv_glide", "nv_dive", "nv_dash", "nv_dash_w"]

## Draws the stage's telegraphs and hazards on the aura layer (world space).
func _draw_stage_fx(c: CanvasItem) -> void:
	var g := ground()
	var ice := Color(String(stats.get("crown", "#8fd3f5")))
	var glow: Color = stage_look.get("glow", Color.WHITE)
	var ink := Color(0.03, 0.0, 0.0, 0.9)
	var id := String(stage_move.get("id", ""))
	if dead:
		return
	# Ледяной лес wind-up: six icicles gather at the ceiling over the hero
	if st == "nv_w" and id == "morena_n_ice_forest":
		var hx := hero_pos().x
		var th := threat_col(t)
		for x in forest_xs(hx, int(nvv("spears", 6)), nvv("spacing", 200.0), room_w, stat("spear_edge")):
			var top := stat("spear_top")
			PaintFx.colored_polygon(c, PackedVector2Array([Vector2(x - 12.0, top), Vector2(x, top + 52.0), Vector2(x + 12.0, top)]), Color(th, 0.85))
	# the inhale (dashed cone, it tracks him) and the breath (filled cone)
	if st == "nv_inhale" or st == "nv_breath" or (st == "nv_w" and id == "kos_n2_morena"):
		var o := mouth()
		var len := nvv("breath_len", stat("breath_len"))
		var half := stat("breath_half")
		if st == "nv_breath":
			# a pillar in the way stops the frost: the cone ends at it
			len = minf(len, breath_reach(o, breath_ang, pillars, len))
		var pts := PackedVector2Array([o])
		for i in 9:
			pts.append(o + Vector2.from_angle(breath_ang - half + 2.0 * half * i / 8.0) * len)
		pts.append(o)
		if st == "nv_breath":
			PaintFx.colored_polygon(c, pts, Color(Color("#e8f6ff"), 0.5))
			for i in 7:
				var d2 := Vector2.from_angle(breath_ang - half + 2.0 * half * fmod(anim * 3.0 + i * 0.37, 1.0))
				var r0 := fmod(anim * 900.0 + i * 140.0, len)
				PaintFx.line(c, o + d2 * r0, o + d2 * minf(r0 + 60.0, len), ice, 3.0)
			PaintFx.polyline(c, pts, Color(ice, 0.9), 2.0)
		else:
			var th2 := threat_col(t)
			for i in pts.size() - 1:
				PaintFx.dashed_line(c, pts[i], pts[i + 1], ink, 8.0, 16.0)
				PaintFx.dashed_line(c, pts[i], pts[i + 1], th2, 4.0, 16.0)
	# pillars of Ледяной лес: a thaw ring on each shows how long it stands
	for pl in nv_pillars:
		var k := clampf(float(pl.t) / maxf(nvv("pillar_time", 6.0), 0.1), 0.0, 1.0)
		var top2 := Vector2(float(pl.x), g - stat("pillar_h") - 18.0)
		PaintFx.arc(c, top2, 14.0, -PI * 0.5, -PI * 0.5 + TAU * k, 20, Color(glow, 0.9), 4.0)
	# ice doubles: her figure in ice and the low band each will sweep
	for hz in nv_hz:
		var x := float(hz.x)
		match String(hz.kind):
			"nv_clone":
				var k5 := clampf(float(hz.t) / maxf(float(hz.warn), 0.01), 0.0, 1.0)
				var skin := get_node_or_null("ArtSkin") as DrawnEnemyVisual
				var at := Vector2(x, float(hz.y))
				var fdir := 1 if hero_pos().x >= x else -1
				if skin == null or not skin.draw_frame(c, "scythe" if hz.hit else "scythe_w", 1.0 if hz.hit else k5, at, fdir, Color(0.62, 0.77, 0.91, 0.3 + 0.45 * k5)):
					c.draw_set_transform(at, 0.0, Vector2(fdir, 1))
					_draw_figure(c, Color("#9fc4e8"), 0.3 + 0.45 * k5, "scythe" if hz.hit else "scythe_w", anim, phase)
					c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var band := Rect2(x - float(hz.r), g - float(hz.bh), float(hz.r) * 2.0, float(hz.bh))
				if not bool(hz.hit):
					var th3 := threat_col(float(hz.warn) - float(hz.t))
					PaintFx.rect(c, band, Color(th3, zone_fill(k5) * 0.8))
					PaintFx.rect(c, band, ink, false, 7.0)
					PaintFx.rect(c, band, th3, false, 4.0)
				else:
					PaintFx.rect(c, band, Color(Color("#f3f8ff"), 0.55))
					PaintFx.line(c, Vector2(band.position.x, g - float(hz.bh) * 0.5), Vector2(band.end.x, g - float(hz.bh) * 0.5), Color.WHITE, 10.0)
			"nv_ice":
				var tt := float(hz.t)
				var warn := float(hz.warn)
				var hw := float(hz.w) / 2.0
				if tt < warn:
					var k6 := tt / warn
					var th4 := threat_col(warn - tt)
					PaintFx.colored_polygon(c, Room._oval(Vector2(x, g - 2.0), hw * (0.6 + 0.6 * k6), 7.0), Color(th4, zone_fill(k6) + 0.3))
					PaintFx.line(c, Vector2(x - hw, g - 3.0), Vector2(x + hw, g - 3.0), th4, 4.0)
				else:
					var up := clampf((tt - warn) / 0.08, 0.0, 1.0) * float(hz.bh)
					var sp := PackedVector2Array([Vector2(x - hw, g), Vector2(x - hw * 0.3, g - up * 0.7), Vector2(x, g - up), Vector2(x + hw * 0.35, g - up * 0.6), Vector2(x + hw, g)])
					PaintFx.colored_polygon(c, sp, Color("#e8f6ff"))
					sp.append(sp[0])
					PaintFx.polyline(c, sp, Color(0.05, 0.1, 0.2), 3.0)
			"nv_bone":
				var at2 := Vector2(x, float(hz.y))
				var bone := Color("#e8dcc0")
				if float(hz.t) < float(hz.warn):
					var th5 := threat_col(float(hz.warn) - float(hz.t))
					PaintFx.dashed_line(c, at2, at2 + Vector2(int(hz.dir) * 260.0, 0), th5, 4.0, 14.0)
					PaintFx.circle(c, at2, 12.0, th5)
				elif float(hz.t) >= 0.0:
					var tip := at2 + Vector2(int(hz.dir) * 40.0, 0)
					var tail := at2 - Vector2(int(hz.dir) * 40.0, 0)
					PaintFx.line(c, tail, tip, ink, 12.0)
					PaintFx.line(c, tail, tip, bone, 7.0)
					PaintFx.colored_polygon(c, PackedVector2Array([tip + Vector2(int(hz.dir) * 16.0, 0), tip + Vector2(0, -9), tip + Vector2(0, 9)]), bone)
	# the dive shadow: tracks him, then locks (threat colour)
	if st == "nv_rise" or st == "nv_dive":
		var rr := nvv("dive_r", 110.0)
		var k7 := 1.0 if st == "nv_dive" else 1.0 - clampf(t / maxf(nv_wind(nvv("rise", stat("dive_wind"))), 0.01), 0.0, 1.0)
		var th6 := threat_col(t if st == "nv_rise" else 0.0)
		PaintFx.colored_polygon(c, Room._oval(Vector2(nv_x, g - 2.0), rr * (0.5 + 0.5 * k7), 12.0), Color(th6, zone_fill(k7)))
		PaintFx.arc(c, Vector2(nv_x, g - 2.0), rr, PI, TAU, 20, ink, 7.0)
		PaintFx.arc(c, Vector2(nv_x, g - 2.0), rr, PI, TAU, 20, th6, 4.0)
	# Обруч стужи: the scythe ring glows and the lane of the next glide shows
	if (st == "nv_w" and id == "morena_n_frost_ring") or st == "nv_glide_w":
		var th7 := threat_col(t)
		var cc := position + Vector2(0, -h * 0.5)
		PaintFx.arc(c, cc, nvv("r", 250.0) * 0.6, 0.0, TAU, 40, ink, 9.0)
		PaintFx.arc(c, cc, nvv("r", 250.0) * 0.6, anim * 3.0, anim * 3.0 + TAU * 0.8, 40, th7, 5.0)
		var goal := glide_goal(position.x, hero_pos().x, nvv("r", 250.0), room_w, stat("spear_edge") + w * 0.5)
		var lane := Rect2(minf(position.x, goal), g - nvv("band", 110.0), absf(goal - position.x), nvv("band", 110.0))
		PaintFx.rect(c, lane, Color(th7, 0.16))
		PaintFx.rect(c, lane, th7, false, 3.0)
	if st == "nv_glide":
		for i in 6:
			var sx := position.x - nv_dir * (30.0 + i * 34.0)
			PaintFx.line(c, Vector2(sx, g - 30.0 - i * 10.0), Vector2(sx - nv_dir * 50.0, g - 30.0 - i * 10.0), Color(ice, 0.7 - i * 0.1), 4.0)
	if st == "nv_stuck" or st == "nv_spent" or st == "nv_stagger":
		var pk := 0.6 + 0.4 * sin(anim * 8.0)
		PaintFx.arc(c, center(), w * 0.9, 0.0, TAU, 32, Color(1.0, 0.95, 0.5, 0.6 * pk), 5.0)
