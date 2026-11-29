## Кощей Бессмертный, boss of tier 5 (design/gdd/boss-fights.md §3.5). He
## keeps Морена's sorcerer moves (breath, bone spears, scythe, dive) and adds
## his own phase mechanics instead of her mirrors and frost:
## - phase 1 «Чародей»: bone teleport. Bones glow on the floor behind the hero
##   for p1_tele_warn s, then he falls apart and gathers there;
## - phase 2 «Бессмертный»: hits do nothing until his death is found. A chest
##   hangs on the oak: p2_chest_hits swings open it, a hare runs from the hero,
##   a swing at the hare lets out a duck that flies in dips, a swing at the duck
##   drops the egg, a swing at the egg gives the needle: for p2_mortal_t s he
##   takes ×p2_mortal_mult. Then the chain starts over;
## - phase 3 «Игла»: bone walls crawl in from the edges to a gap of
##   p3_wall_min, hold, and draw back; bone spears fly out of the walls low
##   over the floor (jump), and he dashes through the arena along the floor
##   after a stripe telegraph, then stands spent (an opening).
## All numbers: bosses.json "koschei" (its base is "morena").
class_name KoscheiBoss
extends MorenaBoss

const ART_ROOT: String = "res://assets/art/sprites/bosses_giant/koschei/"
## Quest chain order of phase 2.
const CHAIN: Array[String] = ["chest", "hare", "duck", "egg", "needle"]

## Phase 1 teleport: cooldown, warn time left (>0 while the bones glow), target x.
var tele_cd: float = 0.0
var tele_t: float = 0.0
var tele_x: float = 0.0
## Phase 2 quest item {stage, x, y, vx, vy, hits, flash}; mortal time left.
var quest: Dictionary = {}
var mortal_t: float = 0.0
## The needle came out of the egg in this fight (redesign Н-1: the run's
## needle, RunState.needle, set by RunDirector when he falls).
var needle_broken: bool = false
var quest_wait: float = 0.0
var oak_x: float = 0.0
## Phase 3: wall inner edges, wall state (close, hold, open, rest) and timer,
## flying bones {x, y, dir, t, warn, hit}, the dash cooldown, its row y and goal.
var wall_l: float = 0.0
var wall_r: float = 0.0
var wall_st: String = ""
var wall_t: float = 0.0
var bones: Array[Dictionary] = []
var bone_cd: float = 0.0
var dash_cd: float = 0.0
var dash_to: float = 0.0
var wall_hit_cd: float = 0.0
var _sheets: BossSheets

# ---------------- pure helpers (tests) ----------------

## Next stage of the quest chain after `stage` ("" after the needle). Pure.
static func next_stage(stage: String) -> String:
	var i := CHAIN.find(stage)
	return CHAIN[i + 1] if i >= 0 and i + 1 < CHAIN.size() else ""

## Damage Кощей takes in phase `ph`: 0 while immortal in phase 2, ×mult while
## the needle is broken, as is otherwise. Pure.
static func koschei_dmg(dmg: float, ph: int, mortal: bool, mult: float) -> float:
	if ph != 2:
		return dmg
	return dmg * mult if mortal else 0.0

## Inner wall edges after dt: closing moves both by speed·dt until the gap is
## `gap_min`; opening moves them back to 0 / room_w. Returns Vector2(l, r). Pure.
static func wall_step(l: float, r: float, closing: bool, speed: float, gap_min: float, room_w: float, dt: float) -> Vector2:
	if closing:
		var half := maxf((r - l - gap_min) * 0.5, 0.0)
		var d := minf(speed * dt, half)
		return Vector2(l + d, r - d)
	return Vector2(maxf(l - speed * dt, 0.0), minf(r + speed * dt, room_w))

## The hare runs away from the hero at x `hx`, turning at the room edges. Pure.
static func hare_dir(x: float, hx: float, room_w: float, edge: float) -> int:
	var d := 1 if x >= hx else -1
	if room_w > 0.0 and ((d > 0 and x > room_w - edge) or (d < 0 and x < edge)):
		d = -d
	return d

# ---------------- hooks ----------------

func hurt(hit: Hit) -> float:
	if phase == 2 and not dead and not gate_off:
		hit.dmg = koschei_dmg(hit.dmg, phase, mortal_t > 0.0, stat("p2_mortal_mult"))
		if hit.dmg <= 0.0:
			flash = 0.06
			say(String((stats.get("lines", {}) as Dictionary).get("immortal", "")), 1.0)
			return 0.0
	return super(hit)

func think(dt: float, hp_pos: Vector2) -> void:
	if phase >= 3 and wall_st != "":
		dash_cd -= dt
	elif phase == 1:
		tele_cd -= dt
	if not dead and phase >= 3 and st == "idle" and t <= dt and dash_cd <= 0.0 and summon_queue.is_empty() and wall_st != "":
		_start_dash(hp_pos)
	elif not dead and phase == 1 and st == "idle" and tele_cd <= 0.0 and tele_t <= 0.0:
		_start_tele(hp_pos)
	super(dt, hp_pos)

func _start_tele(hp_pos: Vector2) -> void:
	tele_cd = stat("p1_tele_every")
	tele_t = windup(stat("p1_tele_warn"), fast(), stat("min_windup"))
	var side := -1.0 if hp_pos.x >= position.x else 1.0
	tele_x = hp_pos.x - side * stat("p1_tele_dx")
	if room_w > 0.0:
		tele_x = clampf(tele_x, stat("spear_edge"), room_w - stat("spear_edge"))
	attack_log.append("teleport")

func _start_dash(hp_pos: Vector2) -> void:
	dash_cd = stat("p3_dash_every")
	st = "dash_w"
	t = windup(stat("p3_dash_warn"), fast(), stat("min_windup"))
	var lo := wall_l + w if wall_st != "" else w
	var hi := (wall_r - w) if wall_st != "" else (room_w - w if room_w > 0.0 else position.x + 900.0)
	# start on the side away from the hero, run through him to the far wall
	var left := hp_pos.x > (lo + hi) * 0.5
	position.x = lo if not left else hi
	dash_to = hi if not left else lo
	face = 1 if dash_to > position.x else -1
	flash = 0.15
	attack_log.append("dash")

func _phase_mech(dt: float, hp_pos: Vector2) -> void:
	if not _acted_hooked:
		_acted_hooked = true
		Events.hero_acted.connect(_on_hero_acted)
	wall_hit_cd -= dt
	if tele_t > 0.0:
		tele_t -= dt
		if tele_t <= 0.0:
			position.x = tele_x
			flash = 0.2
			face = 1 if hp_pos.x >= position.x else -1
			if world:
				world.add_shake(4.0)
	if phase == 2:
		_tick_quest(dt, hp_pos)
	elif phase >= 3:
		quest.clear()
		mortal_t = 0.0
		_tick_walls(dt, hp_pos)
		_tick_dash(dt, hp_pos)

func _on_hero_acted(action: StringName, _power: float) -> void:
	if dead or action != &"swing" or phase != 2 or quest.is_empty():
		return
	var hp := hero_pos()
	var q := quest
	if absf(hp.x - float(q.x)) > stat("p2_hit_r") or absf((hp.y - Player.H * 0.5) - float(q.y)) > stat("p2_hit_ry"):
		return
	q.flash = 0.25
	if world:
		world.add_shake(4.0)
	match String(q.stage):
		"chest":
			q.hits = int(q.hits) + 1
			if int(q.hits) >= int(stat("p2_chest_hits")):
				_quest_to("hare")
		"hare", "duck", "egg":
			_quest_to(next_stage(String(q.stage)))

func _quest_to(stage: String) -> void:
	quest.stage = stage
	quest.hits = 0
	quest.flash = 0.4
	attack_log.append(stage)
	var ls: Dictionary = stats.get("lines", {})
	if stage == "hare":
		quest.y = ground() - 20.0
	elif stage == "duck":
		quest.vx = float(face)
	elif stage == "egg":
		quest.vy = 0.0
	elif stage == "needle":
		needle_broken = true
		mortal_t = stat("p2_mortal_t")
		quest_wait = mortal_t + stat("p2_reset_t")
		say(String(ls.get("needle", "")), 1.6)
		if world:
			world.request_hitstop(0.12)
			world.add_flash(0.3)

func _tick_quest(dt: float, hp_pos: Vector2) -> void:
	var g := ground()
	mortal_t = maxf(mortal_t - dt, 0.0)
	if quest.is_empty():
		var cx := float(stats.get("p2_chest_x", 0.8)) * (room_w if room_w > 0.0 else 2200.0)
		if hp_pos.x > cx - 200.0 and hp_pos.x < cx + 200.0 and room_w > 0.0:
			cx = room_w - cx
		oak_x = cx
		quest = { "stage": "chest", "x": cx, "y": g - stat("p2_chest_y"), "vx": 0.0, "vy": 0.0, "hits": 0, "flash": 0.6 }
		say(String((stats.get("lines", {}) as Dictionary).get("chest", "")), 1.6)
	var q := quest
	q.flash = maxf(float(q.flash) - dt, 0.0)
	match String(q.stage):
		"hare":
			var d := hare_dir(float(q.x), hp_pos.x, room_w, stat("spear_edge"))
			var near := absf(float(q.x) - hp_pos.x) < stat("p2_hare_flee")
			q.x = float(q.x) + d * stat("p2_hare_speed") * (1.0 if near else 0.35) * dt
			q.y = g - 20.0 - absf(sin(anim * 9.0)) * 26.0
			q.vx = float(d)
		"duck":
			var dir := float(q.vx)
			q.x = float(q.x) + dir * stat("p2_duck_speed") * dt
			if room_w > 0.0 and (float(q.x) < stat("spear_edge") or float(q.x) > room_w - stat("spear_edge")):
				q.vx = -dir
				q.x = clampf(float(q.x), stat("spear_edge"), room_w - stat("spear_edge"))
			# flies in dips: low enough to be struck at the bottom of each
			var k := 0.5 + 0.5 * cos(anim * TAU / maxf(stat("p2_duck_period"), 0.1))
			q.y = g - stat("p2_duck_low") - k * (stat("p2_duck_high") - stat("p2_duck_low"))
		"egg":
			q.vy = float(q.vy) + Tune.f("gravity") * dt
			q.y = minf(float(q.y) + float(q.vy) * dt, g - 14.0)
		"needle":
			q.y = g - 30.0
			quest_wait -= dt
			if quest_wait <= 0.0:
				quest.clear()

func _tick_walls(dt: float, hp_pos: Vector2) -> void:
	var rw := room_w if room_w > 0.0 else 1800.0
	if wall_st == "":
		wall_st = "rest"
		wall_t = stat("p3_wall_first")
		wall_l = 0.0
		wall_r = rw
		bone_cd = stat("p3_bone_every")
		dash_cd = stat("p3_dash_first")
		say(String((stats.get("lines", {}) as Dictionary).get("walls", "")), 1.6)
	wall_t -= dt
	match wall_st:
		"rest":
			if wall_t <= 0.0:
				wall_st = "close"
				attack_log.append("walls")
		"close":
			var e := wall_step(wall_l, wall_r, true, stat("p3_wall_speed"), stat("p3_wall_min"), rw, dt)
			wall_l = e.x
			wall_r = e.y
			if wall_r - wall_l <= stat("p3_wall_min") + 1.0:
				wall_st = "hold"
				wall_t = stat("p3_wall_hold")
		"hold":
			if wall_t <= 0.0:
				wall_st = "open"
		"open":
			var e2 := wall_step(wall_l, wall_r, false, stat("p3_wall_speed") * 1.5, 0.0, rw, dt)
			wall_l = e2.x
			wall_r = e2.y
			if wall_l <= 0.0 and wall_r >= rw:
				wall_st = "rest"
				wall_t = stat("p3_wall_rest")
	# the walls push and bite
	var p := hero()
	if p and not p.dead:
		var lo := wall_l + Player.W
		var hi := wall_r - Player.W
		if p.position.x < lo or p.position.x > hi:
			p.position.x = clampf(p.position.x, lo, hi)
			if wall_hit_cd <= 0.0 and wall_l > 4.0 and _hero_open():
				wall_hit_cd = stat("p3_wall_hit_cd")
				hurt_hero(stat("dmg") * stat("p3_wall_dmg_mult"), Hit.Kind.STRIKE)
	if st != "dash" and st != "dash_w":
		position.x = clampf(position.x, wall_l + w * 0.6, wall_r - w * 0.6)
	# bones fly out of the walls, low over the floor
	bone_cd -= dt
	if bone_cd <= 0.0 and wall_st != "rest":
		bone_cd = stat("p3_bone_every")
		var side := 1 if hp_pos.x > (wall_l + wall_r) * 0.5 else -1
		var hy := ground() - stat("p3_bone_y")
		bones.append({ "x": wall_r if side > 0 else wall_l, "y": hy, "dir": -side, "t": 0.0,
			"warn": windup(stat("p3_bone_warn"), fast(), stat("min_windup")), "hit": false })
		attack_log.append("bones")
	var hc := hp_pos - Vector2(0, Player.H * 0.5)
	for b in bones:
		b.t = float(b.t) + dt
		if float(b.t) > float(b.warn):
			b.x = float(b.x) + int(b.dir) * stat("p3_bone_speed") * dt
			if not bool(b.hit) and absf(float(b.x) - hc.x) < 26.0 and absf(float(b.y) - hc.y) < Player.H * 0.5 + 8.0 and _hero_open():
				b.hit = true
				hurt_hero(stat("dmg") * stat("p3_bone_dmg_mult"), Hit.Kind.PROJECTILE)
	bones.assign(bones.filter(func(b: Dictionary) -> bool:
		return float(b.x) > wall_l - 40.0 and float(b.x) < wall_r + 40.0 and float(b.t) < 8.0))

func _tick_dash(dt: float, hp_pos: Vector2) -> void:
	var g := ground()
	match st:
		"dash_w":
			vel = Vector2.ZERO
			position.y = move_toward(position.y, g - stat("p3_dash_lift"), stat("rise_speed") * dt * 2.0)
			if t <= 0.0:
				st = "dash"
				t = absf(dash_to - position.x) / maxf(stat("p3_dash_speed"), 1.0) + 0.2
		"dash":
			var step := stat("p3_dash_speed") * dt
			position.y = g - stat("p3_dash_lift")
			position.x = move_toward(position.x, dash_to, step)
			vel = Vector2.ZERO
			var hc := hp_pos - Vector2(0, Player.H * 0.5)
			if absf(hc.x - position.x) < w * 0.5 + Player.W * 0.5 and hp_pos.y > g - stat("p3_dash_band") and _hero_open():
				hurt_hero(stat("dmg") * stat("p3_dash_dmg_mult"), Hit.Kind.STRIKE)
			if absf(position.x - dash_to) < 1.0 or t <= 0.0:
				st = "stuck"
				stuck_k = 1.0
				t = stat("p3_dash_rest")
				if world:
					world.add_shake(8.0)

## Dead: the walls and bones go, and a dash that ended at the edge does not
## leave him kneeling over the finisher's cache (the hero must reach both).
func _dead_tick(dt: float) -> void:
	bones.clear()
	wall_l = 0.0
	wall_r = room_w
	tele_t = 0.0
	if room_w > 0.0:
		position.x = move_toward(position.x, clampf(position.x, room_w * 0.35, room_w * 0.7), 1600.0 * dt)
	super(dt)

func contact_damage() -> float:
	if st == "dash" or st == "dash_w":
		return 0.0
	return super()

## Where the check driver should walk: the quest item in phase 2.
func goal_rect() -> Rect2:
	if phase == 2 and mortal_t <= 0.0 and not quest.is_empty() and String(quest.stage) != "needle":
		return Rect2(float(quest.x) - 30.0, float(quest.y) - 30.0, 60.0, 60.0)
	return hurt_rect()

func check_moment() -> String:
	if tele_t > 0.0 and tele_t < 0.4:
		return "warn"
	if phase == 2:
		if mortal_t > 0.0:
			return "open"
		if not quest.is_empty() and String(quest.stage) != "chest":
			return String(quest.stage)
	if phase >= 3:
		if st == "dash_w" and t < 0.35:
			return "warn"
		if st == "dash":
			return "attack"
		if wall_st == "hold":
			return "walls"
		if st == "stuck":
			return "open"
		return ""
	return super()

func light_spots() -> Array[Vector4]:
	var out := super()
	if not quest.is_empty():
		out.append(Vector4(float(quest.x), float(quest.y), 110.0, 0.9))
	if tele_t > 0.0:
		out.append(Vector4(tele_x, ground() - 20.0, 120.0, 0.8))
	for b in bones:
		out.append(Vector4(float(b.x), float(b.y), 70.0, 0.7))
	return out

# ---------------- drawing ----------------

func _draw_phase_fx() -> void:
	if _sheets == null:
		_sheets = BossSheets.open(ART_ROOT)
	var g := ground()
	var ink := Color(0.03, 0.02, 0.05)
	var bone := Color("#e8dcc0")
	if tele_t > 0.0:
		var k := 1.0 - clampf(tele_t / maxf(stat("p1_tele_warn"), 0.01), 0.0, 1.0)
		var th := threat_col(tele_t)
		for i in 7:
			var bx := tele_x - 60.0 + i * 20.0 + sin(i * 2.3) * 6.0
			_fx.draw_line(Vector2(bx - 10, g - 4 - (i % 2) * 6), Vector2(bx + 10, g - 8 + (i % 3) * 3), ink, 8.0)
			_fx.draw_line(Vector2(bx - 10, g - 4 - (i % 2) * 6), Vector2(bx + 10, g - 8 + (i % 3) * 3), bone.lerp(th, k), 4.0)
		_fx.draw_arc(Vector2(tele_x, g - 6.0), 50.0 + 30.0 * (1.0 - k), PI, TAU, 24, th, 4.0)
	if phase == 2 and not quest.is_empty():
		_draw_oak(g)
		_draw_quest(g)
	if phase >= 3:
		_draw_walls(g, ink, bone)
		for b in bones:
			var at := Vector2(float(b.x), float(b.y))
			if float(b.t) < float(b.warn):
				var th := threat_col(float(b.warn) - float(b.t))
				var wx := wall_r if int(b.dir) < 0 else wall_l
				_fx.draw_dashed_line(Vector2(wx, at.y), Vector2(wx - int(b.dir) * -220.0, at.y), th, 4.0, 14.0)
				_fx.draw_circle(Vector2(wx, at.y), 14.0, th)
			else:
				var tip := at + Vector2(int(b.dir) * 40.0, 0)
				var tail := at - Vector2(int(b.dir) * 40.0, 0)
				_fx.draw_line(tail, tip, ink, 12.0)
				_fx.draw_line(tail, tip, bone, 7.0)
				_fx.draw_colored_polygon(PackedVector2Array([tip + Vector2(int(b.dir) * 16.0, 0), tip + Vector2(0, -9), tip + Vector2(0, 9)]), bone)
		if st == "dash_w" and not dead:
			var k2 := 1.0 - clampf(t / maxf(stat("p3_dash_warn"), 0.01), 0.0, 1.0)
			var th2 := threat_col(t)
			var r := Rect2(minf(position.x, dash_to), g - stat("p3_dash_band"), absf(dash_to - position.x), stat("p3_dash_band"))
			_fx.draw_rect(r, Color(th2, LairBoss.zone_fill(k2)))
			_fx.draw_rect(r, ink, false, 6.0)
			_fx.draw_rect(r, th2, false, 3.0)
			for i in 4:
				var ax := position.x + face * (60.0 + i * 70.0 + fposmod(anim * 200.0, 70.0))
				_fx.draw_colored_polygon(PackedVector2Array([Vector2(ax, g - stat("p3_dash_band") * 0.5 - 12), Vector2(ax + face * 22.0, g - stat("p3_dash_band") * 0.5), Vector2(ax, g - stat("p3_dash_band") * 0.5 + 12)]), th2)
		elif st == "dash" and not dead:
			for i in 6:
				var sx := position.x - face * (40.0 + i * 36.0)
				_fx.draw_line(Vector2(sx, g - 20.0 - i * 9.0), Vector2(sx - face * 60.0, g - 20.0 - i * 9.0), Color(0.7, 1.0, 0.5, 0.6 - i * 0.08), 4.0)

func _draw_oak(g: float) -> void:
	var cx := oak_x - 50.0
	var ink := Color(0.03, 0.02, 0.05)
	var trunk := PackedVector2Array([Vector2(cx - 34, g), Vector2(cx - 22, g - 200), Vector2(cx - 60, g - 290), Vector2(cx - 10, g - 250),
		Vector2(cx + 4, g - 320), Vector2(cx + 18, g - 250), Vector2(cx + 70, g - 300), Vector2(cx + 24, g - 196), Vector2(cx + 38, g)])
	_fx.draw_colored_polygon(trunk, Color("#4a3a44"))
	# moonlit rim and bark lines
	_fx.draw_line(Vector2(cx - 26, g - 10), Vector2(cx - 16, g - 196), Color("#8a7a9a"), 3.0)
	for i in 4:
		var by := g - 40.0 - i * 42.0
		_fx.draw_line(Vector2(cx - 8, by), Vector2(cx + 14, by - 18), Color("#2a2030"), 3.0)
	_fx.draw_polyline(trunk + PackedVector2Array([trunk[0]]), ink, 5.0)
	# a crown of dark leaves with an acid-green glint
	for i in 6:
		var lc := Vector2(cx + 4 + (i - 2.5) * 34.0, g - 300.0 - absf(i - 2.5) * -10.0)
		_fx.draw_circle(lc, 34.0, ink)
		_fx.draw_circle(lc, 30.0, Color("#2c3a2e").lerp(Color("#7dff6a"), 0.08 * (i % 3)))
	# the chain the chest hangs on
	if String(quest.stage) == "chest":
		_fx.draw_line(Vector2(oak_x, g - 290), Vector2(oak_x, g - stat("p2_chest_y") - 22.0), Color("#8a8f99"), 3.0)

func _draw_quest(g: float) -> void:
	var q := quest
	var at := Vector2(float(q.x), float(q.y))
	var stage := String(q.stage)
	var ink := Color(0.03, 0.02, 0.05)
	var lit := Color(1, 1, 1).lerp(Color("#b4ff3a"), 0.5) if float(q.flash) > 0.0 else Color.WHITE
	var dir := 1 if float(q.vx) >= 0.0 else -1
	if _sheets.draw(_fx, "quest", stage, anim, at + Vector2(0, 24), dir, 1.0, lit):
		_draw_quest_hint(at, stage)
		return
	match stage:
		"chest":
			var cx := at.x
			var r := Rect2(cx - 34, at.y - 22, 68, 44)
			_fx.draw_rect(r, Color("#6b4423").lerp(lit, 0.2 if float(q.flash) > 0.0 else 0.0))
			_fx.draw_rect(Rect2(cx - 34, at.y - 22, 68, 12), Color("#8a5a2e"))
			_fx.draw_rect(Rect2(cx - 6, at.y - 10, 12, 14), Color("#e0b040"))
			_fx.draw_rect(r, ink, false, 4.0)
		"hare":
			_fx.draw_set_transform(at, 0.0, Vector2(dir, 1))
			_fx.draw_circle(Vector2(0, 0), 20.0, ink)
			_fx.draw_circle(Vector2(0, 0), 17.0, Color("#c8bfae"))
			_fx.draw_circle(Vector2(18, -10), 12.0, ink)
			_fx.draw_circle(Vector2(18, -10), 10.0, Color("#c8bfae"))
			for e in 2:
				var ep := PackedVector2Array([Vector2(14 + e * 6, -18), Vector2(10 + e * 8, -46), Vector2(20 + e * 6, -20)])
				_fx.draw_colored_polygon(ep, Color("#c8bfae"))
				_fx.draw_polyline(ep, ink, 3.0)
			_fx.draw_circle(Vector2(22, -12), 2.5, ink)
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"duck":
			_fx.draw_set_transform(at, 0.0, Vector2(dir, 1))
			_fx.draw_circle(Vector2(0, 0), 20.0, ink)
			_fx.draw_circle(Vector2(0, 0), 17.0, Color("#5f6f4a"))
			_fx.draw_circle(Vector2(20, -12), 11.0, ink)
			_fx.draw_circle(Vector2(20, -12), 9.0, Color("#2f5a3a"))
			_fx.draw_colored_polygon(PackedVector2Array([Vector2(28, -12), Vector2(42, -9), Vector2(28, -6)]), Color("#e0a030"))
			var flap := sin(anim * 14.0) * 18.0
			var wing := PackedVector2Array([Vector2(-8, -4), Vector2(-30, -20 - flap), Vector2(6, -8)])
			_fx.draw_colored_polygon(wing, Color("#7d8a62"))
			_fx.draw_polyline(wing, ink, 3.0)
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"egg":
			_fx.draw_set_transform(at, 0.0, Vector2(1, 1.3))
			_fx.draw_circle(Vector2.ZERO, 14.0, ink)
			_fx.draw_circle(Vector2.ZERO, 11.0, Color("#f2ead8"))
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"needle":
			var a := at + Vector2(-30, 6)
			var b := at + Vector2(30, -6)
			_fx.draw_line(a, b, ink, 7.0)
			_fx.draw_line(a, b, Color("#e8f0ff"), 3.0)
			var k := mortal_t / maxf(stat("p2_mortal_t"), 0.01)
			_fx.draw_arc(at, 36.0, -PI * 0.5, -PI * 0.5 + TAU * k, 32, Color("#b4ff3a"), 4.0)
	_draw_quest_hint(at, stage)

func _draw_quest_hint(at: Vector2, stage: String) -> void:
	var text := ""
	match stage:
		"chest":
			text = "сундук ×%d" % (int(stat("p2_chest_hits")) - int(quest.hits))
		"hare":
			text = "заяц"
		"duck":
			text = "утка"
		"egg":
			text = "яйцо"
		"needle":
			text = "игла сломана!"
	var font := ThemeDB.fallback_font
	var pos := at + Vector2(-60, -48)
	_fx.draw_string_outline(font, pos, Loc.t(text), HORIZONTAL_ALIGNMENT_CENTER, 120, 16, 5, Color(0.03, 0.02, 0.05))
	_fx.draw_string(font, pos, Loc.t(text), HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Color("#d8ff9a"))

func _draw_walls(g: float, ink: Color, bone: Color) -> void:
	var top := g - 720.0
	for side: int in [-1, 1]:
		var ex := wall_l if side < 0 else wall_r
		var outer := ex - 260.0 if side < 0 else ex + 260.0
		if (side < 0 and wall_l <= 0.5) or (side > 0 and room_w > 0.0 and wall_r >= room_w - 0.5):
			continue
		var poly := PackedVector2Array([Vector2(outer, top), Vector2(ex, top), Vector2(ex, g), Vector2(outer, g)])
		_fx.draw_colored_polygon(poly, Color("#2a1e30"))
		# skulls and ribs stacked up the wall face
		for i in 12:
			var y := g - 30.0 - i * 58.0
			var sx := ex + side * (22.0 + (i % 2) * 18.0)
			_fx.draw_circle(Vector2(sx, y), 20.0, ink)
			_fx.draw_circle(Vector2(sx, y), 17.0, bone)
			_fx.draw_circle(Vector2(sx - 6, y - 2), 4.0, ink)
			_fx.draw_circle(Vector2(sx + 6, y - 2), 4.0, ink)
			var spike := PackedVector2Array([Vector2(ex, y + 18), Vector2(ex - side * 34.0, y + 26), Vector2(ex, y + 34)])
			_fx.draw_colored_polygon(spike, bone)
			_fx.draw_polyline(spike, ink, 3.0)
		_fx.draw_line(Vector2(ex, top), Vector2(ex, g), ink, 6.0)
		_fx.draw_line(Vector2(ex, top), Vector2(ex, g), Color("#7dff6a", 0.55), 2.0)
