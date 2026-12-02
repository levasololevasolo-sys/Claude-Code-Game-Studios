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
## - Навьи стадии (виток 11 «Кощеево царство», виток 19 also «Смерть в игле»,
##   design/gdd/navi-turns.md §3.6): see the stage section at the end.
## All numbers: bosses.json "koschei" (its base is "morena") and navi.json
## boss_stages.koschei.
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
## LD-3: RunState.needle_stage carried in from the oak trail; the first quest of
## phase 2 starts at quest_start(needle_stage), later ones from the chest.
var needle_stage: String = ""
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
## The painted oak's own layer behind the hero (the _fx layer draws over him;
## the 320 px tree would hide him at the chest). Drawn by _draw_oak_layer().
var _oak_fx: Node2D
## What _draw_phase_fx() asked of the oak this frame: Vector2(ground, shake), or
## x = NAN when no oak is shown.
var _oak_want: Vector2 = Vector2(NAN, 0.0)

# ---------------- pure helpers (tests) ----------------

## Order of RunState.needle_stage values (LD-3).
const TRAIL: Array[String] = ["", "chest", "hare", "duck", "egg"]

## First quest stage of phase 2 for a hero who reached `needle_stage` on the oak
## trail: "" -> chest, chest -> hare, hare -> duck, duck -> egg, egg -> egg (the
## egg in hand: one hit breaks the needle). Unknown values start at the chest. Pure.
static func quest_start(needle_stage: String) -> String:
	match needle_stage:
		"chest":
			return "hare"
		"hare":
			return "duck"
		"duck", "egg":
			return "egg"
	return "chest"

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
	if in_stage() and not dead and not gate_off:
		hit.dmg = stage_dmg(hit.dmg, nv_immortal, mortal_t > 0.0, nv_mortal_k)
		if hit.dmg <= 0.0:
			flash = 0.06
			say(String((stats.get("lines", {}) as Dictionary).get("immortal", "")), 1.0)
			return 0.0
		return super(hit)
	if phase == 2 and not dead and not gate_off:
		hit.dmg = koschei_dmg(hit.dmg, phase, mortal_t > 0.0, stat("p2_mortal_mult"))
		if hit.dmg <= 0.0:
			flash = 0.06
			say(String((stats.get("lines", {}) as Dictionary).get("immortal", "")), 1.0)
			return 0.0
	return super(hit)

func think(dt: float, hp_pos: Vector2) -> void:
	if navi_think(dt, hp_pos):
		return
	if phase >= 3 and wall_st != "":
		dash_cd -= dt
	elif phase == 1:
		tele_cd -= dt
	if not dead and phase >= 3 and st == "idle" and t <= dt and dash_cd <= 0.0 and summon_queue.is_empty() and wall_st != "":
		_start_dash(hp_pos)
	elif not dead and phase == 1 and st == "idle" and tele_cd <= 0.0 and tele_t <= 0.0:
		_start_tele(hp_pos)
	super(dt, hp_pos)

## The phase 1 bone teleport plays its own sheet while the bones glow.
func skin_st() -> String:
	return "teleport" if not dead and st == "idle" and tele_t > 0.0 else st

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
	if in_stage():
		if not dead and action == &"swing":
			nv_swing(hero_pos())
		return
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
		var first := quest_start(needle_stage)
		needle_stage = ""
		if first != "chest":
			_quest_to(first)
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
				note_lapse()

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
	egg = {}
	needle = {}
	nv_immortal = false
	wall_l = 0.0
	wall_r = room_w
	tele_t = 0.0
	if room_w > 0.0:
		position.x = move_toward(position.x, clampf(position.x, room_w * 0.35, room_w * 0.7), 1600.0 * dt)
	super(dt)

func contact_damage() -> float:
	if st in ["dash", "dash_w", "nv_dash", "nv_dash_w", "nv_spent", "nv_stagger", "nv_tele"]:
		return 0.0
	return super()

## Where the check driver should walk: the quest item in phase 2.
func goal_rect() -> Rect2:
	if phase == 2 and mortal_t <= 0.0 and not quest.is_empty() and String(quest.stage) != "needle":
		return Rect2(float(quest.x) - 30.0, float(quest.y) - 30.0, 60.0, 60.0)
	return hurt_rect()

func check_moment() -> String:
	if in_stage():
		return stage_moment()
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

# ---------------- drawing ----------------

## Кощей's own painted effects for the moves he shares with Морена.
func fxn(role: String) -> String:
	return String({ "breath": "grave_breath", "spear": "bone_spear", "arc": "sword_arc" }.get(role, ""))

func _draw_phase_fx() -> void:
	_oak_want = Vector2(NAN, 0.0)
	if _sheets == null:
		_sheets = BossSheets.open(ART_ROOT)
	var g := ground()
	var ink := Color(0.03, 0.02, 0.05)
	var bone := Color("#e8dcc0")
	if tele_t > 0.0:
		var k := 1.0 - clampf(tele_t / maxf(stat("p1_tele_warn"), 0.01), 0.0, 1.0)
		var th := threat_col(tele_t)
		var sr := BossFx.row(fx_id(), "bone_scatter")
		# the painted bones gather where he will stand (the scatter run backwards)
		if not sr.is_empty():
			BossFx.draw(_fx, fx_id(), "bone_scatter", BossFx.frame_k(sr, "", 1.0 - k), Vector2(tele_x, g + 10.0), 170.0)
		for i in (0 if not sr.is_empty() else 7):
			var bx := tele_x - 60.0 + i * 20.0 + sin(i * 2.3) * 6.0
			PaintFx.line(_fx, Vector2(bx - 10, g - 4 - (i % 2) * 6), Vector2(bx + 10, g - 8 + (i % 3) * 3), ink, 8.0)
			PaintFx.line(_fx, Vector2(bx - 10, g - 4 - (i % 2) * 6), Vector2(bx + 10, g - 8 + (i % 3) * 3), bone.lerp(th, k), 4.0)
		PaintFx.arc(_fx, Vector2(tele_x, g - 6.0), 50.0 + 30.0 * (1.0 - k), PI, TAU, 24, th, 4.0)
	if phase == 2 and not quest.is_empty():
		_draw_oak(g)
		_draw_quest(g)
	if in_stage() and (not egg.is_empty() or (st == "nv_w" and String(stage_move.get("id", "")) == "kos_n_egg")):
		_draw_oak(g, sin(anim * 40.0) * 6.0 if st == "nv_w" else 0.0)
	if phase >= 3:
		_draw_walls(g, ink, bone)
		for b in bones:
			var at := Vector2(float(b.x), float(b.y))
			if float(b.t) < float(b.warn):
				var th := threat_col(float(b.warn) - float(b.t))
				var wx := wall_r if int(b.dir) < 0 else wall_l
				PaintFx.dashed_line(_fx, Vector2(wx, at.y), Vector2(wx - int(b.dir) * -220.0, at.y), th, 4.0, 14.0)
				PaintFx.circle(_fx, Vector2(wx, at.y), 14.0, th)
			elif BossFx.draw_shot(_fx, fx_id(), "bone_shot", BossFx.frame_loop(BossFx.row(fx_id(), "bone_shot"), "fly", anim, 12.0),
					at, 64.0, 0.0, int(b.dir) < 0, BossFx.MID, Vector2(int(b.dir) * 700.0, 0.0), BossFx.shot_hue(fx_id(), "bone_shot"), anim):
				pass
			else:
				var tip := at + Vector2(int(b.dir) * 40.0, 0)
				var tail := at - Vector2(int(b.dir) * 40.0, 0)
				PaintFx.line(_fx, tail, tip, ink, 12.0)
				PaintFx.line(_fx, tail, tip, bone, 7.0)
				PaintFx.colored_polygon(_fx, PackedVector2Array([tip + Vector2(int(b.dir) * 16.0, 0), tip + Vector2(0, -9), tip + Vector2(0, 9)]), bone)
		if st == "dash_w" and not dead:
			var k2 := 1.0 - clampf(t / maxf(stat("p3_dash_warn"), 0.01), 0.0, 1.0)
			var th2 := threat_col(t)
			var r := Rect2(minf(position.x, dash_to), g - stat("p3_dash_band"), absf(dash_to - position.x), stat("p3_dash_band"))
			PaintFx.rect(_fx, r, Color(th2, LairBoss.zone_fill(k2)))
			PaintFx.rect(_fx, r, ink, false, 6.0)
			PaintFx.rect(_fx, r, th2, false, 3.0)
			for i in 4:
				var ax := position.x + face * (60.0 + i * 70.0 + fposmod(anim * 200.0, 70.0))
				PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(ax, g - stat("p3_dash_band") * 0.5 - 12), Vector2(ax + face * 22.0, g - stat("p3_dash_band") * 0.5), Vector2(ax, g - stat("p3_dash_band") * 0.5 + 12)]), th2)
		elif st == "dash" and not dead and BossFx.draw(_fx, fx_id(), "dash_trail",
				BossFx.frame_loop(BossFx.row(fx_id(), "dash_trail"), "", anim, 12.0), Vector2(position.x - face * 150.0, g + 8.0),
				120.0, 0.0, face < 0):
			pass
		elif st == "dash" and not dead:
			for i in 6:
				var sx := position.x - face * (40.0 + i * 36.0)
				PaintFx.line(_fx, Vector2(sx, g - 20.0 - i * 9.0), Vector2(sx - face * 60.0, g - 20.0 - i * 9.0), Color(0.7, 1.0, 0.5, 0.6 - i * 0.08), 4.0)

## LD-9 B8 art of the chained oak (shut chest / broken open), shared with the
## oak trail's OakPiece; its chest hangs over oak_x.
func oak_tex() -> Texture2D:
	var shut := String(quest.get("stage", "")) == "chest"
	return PieceArt.tex(OakPiece.ART_OAK + ("closed" if shut else "open"))

func _ready() -> void:
	super()
	_oak_fx = Node2D.new()
	_oak_fx.top_level = true
	_oak_fx.z_as_relative = false
	_oak_fx.z_index = -1
	_oak_fx.draw.connect(_draw_oak_layer)
	add_child(_oak_fx)

func _redraw_fx() -> void:
	super()
	if _oak_fx:
		_oak_fx.queue_redraw()

## The painted oak on its back layer, where _draw_phase_fx() last asked for it.
func _draw_oak_layer() -> void:
	var art := oak_tex()
	if art == null or is_nan(_oak_want.x):
		return
	var sz := PieceArt.size_of(art)
	var hot := String(quest.get("stage", "")) == "chest" and float(quest.get("flash", 0.0)) > 0.0
	_oak_fx.draw_texture_rect(art, Rect2(Vector2(oak_x - sz.x * OakPiece.OAK_CHEST.x + _oak_want.y, _oak_want.x - sz.y), sz), false, Color(1.5, 1.5, 1.5) if hot else Color.WHITE)

func _draw_oak(g: float, shake: float = 0.0) -> void:
	if oak_tex():  # painted: drawn behind the hero by _draw_oak_layer()
		_oak_want = Vector2(g, shake)
		return
	var cx := oak_x - 50.0 + shake
	var ink := Color(0.03, 0.02, 0.05)
	var trunk := PackedVector2Array([Vector2(cx - 34, g), Vector2(cx - 22, g - 200), Vector2(cx - 60, g - 290), Vector2(cx - 10, g - 250),
		Vector2(cx + 4, g - 320), Vector2(cx + 18, g - 250), Vector2(cx + 70, g - 300), Vector2(cx + 24, g - 196), Vector2(cx + 38, g)])
	PaintFx.colored_polygon(_fx, trunk, Color("#4a3a44"))
	# moonlit rim and bark lines
	PaintFx.line(_fx, Vector2(cx - 26, g - 10), Vector2(cx - 16, g - 196), Color("#8a7a9a"), 3.0)
	for i in 4:
		var by := g - 40.0 - i * 42.0
		PaintFx.line(_fx, Vector2(cx - 8, by), Vector2(cx + 14, by - 18), Color("#2a2030"), 3.0)
	PaintFx.polyline(_fx, trunk + PackedVector2Array([trunk[0]]), ink, 5.0)
	# a crown of dark leaves with an acid-green glint
	for i in 6:
		var lc := Vector2(cx + 4 + (i - 2.5) * 34.0, g - 300.0 - absf(i - 2.5) * -10.0)
		PaintFx.circle(_fx, lc, 34.0, ink)
		PaintFx.circle(_fx, lc, 30.0, Color("#2c3a2e").lerp(Color("#7dff6a"), 0.08 * (i % 3)))
	# the chain the chest hangs on
	if String(quest.get("stage", "")) == "chest":
		PaintFx.line(_fx, Vector2(oak_x, g - 290), Vector2(oak_x, g - stat("p2_chest_y") - 22.0), Color("#8a8f99"), 3.0)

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
			var oak := oak_tex()
			if oak:  # the painted oak holds the chest; the hint goes over it
				var lift := PieceArt.size_of(oak).y * (1.0 - OakPiece.OAK_CHEST.y)
				_draw_quest_hint(Vector2(at.x, g - lift + 8.0), stage)
				return
			var cx := at.x
			var r := Rect2(cx - 34, at.y - 22, 68, 44)
			PaintFx.rect(_fx, r, Color("#6b4423").lerp(lit, 0.2 if float(q.flash) > 0.0 else 0.0))
			PaintFx.rect(_fx, Rect2(cx - 34, at.y - 22, 68, 12), Color("#8a5a2e"))
			PaintFx.rect(_fx, Rect2(cx - 6, at.y - 10, 12, 14), Color("#e0b040"))
			PaintFx.rect(_fx, r, ink, false, 4.0)
		"hare":
			_fx.draw_set_transform(at, 0.0, Vector2(dir, 1))
			PaintFx.circle(_fx, Vector2(0, 0), 20.0, ink)
			PaintFx.circle(_fx, Vector2(0, 0), 17.0, Color("#c8bfae"))
			PaintFx.circle(_fx, Vector2(18, -10), 12.0, ink)
			PaintFx.circle(_fx, Vector2(18, -10), 10.0, Color("#c8bfae"))
			for e in 2:
				var ep := PackedVector2Array([Vector2(14 + e * 6, -18), Vector2(10 + e * 8, -46), Vector2(20 + e * 6, -20)])
				PaintFx.colored_polygon(_fx, ep, Color("#c8bfae"))
				PaintFx.polyline(_fx, ep, ink, 3.0)
			PaintFx.circle(_fx, Vector2(22, -12), 2.5, ink)
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"duck":
			_fx.draw_set_transform(at, 0.0, Vector2(dir, 1))
			PaintFx.circle(_fx, Vector2(0, 0), 20.0, ink)
			PaintFx.circle(_fx, Vector2(0, 0), 17.0, Color("#5f6f4a"))
			PaintFx.circle(_fx, Vector2(20, -12), 11.0, ink)
			PaintFx.circle(_fx, Vector2(20, -12), 9.0, Color("#2f5a3a"))
			PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(28, -12), Vector2(42, -9), Vector2(28, -6)]), Color("#e0a030"))
			var flap := sin(anim * 14.0) * 18.0
			var wing := PackedVector2Array([Vector2(-8, -4), Vector2(-30, -20 - flap), Vector2(6, -8)])
			PaintFx.colored_polygon(_fx, wing, Color("#7d8a62"))
			PaintFx.polyline(_fx, wing, ink, 3.0)
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"egg":
			_fx.draw_set_transform(at, 0.0, Vector2(1, 1.3))
			PaintFx.circle(_fx, Vector2.ZERO, 14.0, ink)
			PaintFx.circle(_fx, Vector2.ZERO, 11.0, Color("#f2ead8"))
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"needle":
			var a := at + Vector2(-30, 6)
			var b := at + Vector2(30, -6)
			PaintFx.line(_fx, a, b, ink, 7.0)
			PaintFx.line(_fx, a, b, Color("#e8f0ff"), 3.0)
			var k := mortal_t / maxf(stat("p2_mortal_t"), 0.01)
			PaintFx.arc(_fx, at, 36.0, -PI * 0.5, -PI * 0.5 + TAU * k, 32, Color("#b4ff3a"), 4.0)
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
	var font := UiFont.get_font()
	var pos := at + Vector2(-60, -48)
	_fx.draw_string_outline(font, pos, Loc.t(text), HORIZONTAL_ALIGNMENT_CENTER, 120, UiFont.px(16), 5, Color(0.03, 0.02, 0.05))
	_fx.draw_string(font, pos, Loc.t(text), HORIZONTAL_ALIGNMENT_CENTER, 120, UiFont.px(16), Color("#d8ff9a"))

## The painted bone wall (PC art, visual audit 2026-12-02).
const BONE_WALL_TEX: String = "res://assets/art/fx/bosses/koschei/bone_wall.png"
var _bone_wall: Texture2D

func _draw_walls(g: float, ink: Color, bone: Color) -> void:
	var top := g - 720.0
	for side: int in [-1, 1]:
		var ex := wall_l if side < 0 else wall_r
		var outer := ex - 260.0 if side < 0 else ex + 260.0
		if (side < 0 and wall_l <= 0.5) or (side > 0 and room_w > 0.0 and wall_r >= room_w - 0.5):
			continue
		if ResourceLoader.exists(BONE_WALL_TEX):
			# Visual audit 2026-12-02: the painted wall of skulls and bones
			# (it was a flat polygon with vector skull circles and spikes).
			if _bone_wall == null:
				_bone_wall = load(BONE_WALL_TEX) as Texture2D
			_fx.draw_set_transform(Vector2(ex, top), 0.0, Vector2(float(side), 1.0))  # grows outward from the face
			# The painting tiles vertically: stack it at its own aspect.
			var tw := float(_bone_wall.get_width())
			var th := float(_bone_wall.get_height())
			var seg := th * 260.0 / tw
			var full := g - top + 20.0
			var y := 0.0
			while y < full:
				var h := minf(seg, full - y)
				_fx.draw_texture_rect_region(_bone_wall, Rect2(0.0, y, 260.0, h), Rect2(0.0, 0.0, tw, th * h / seg))
				y += seg
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			PaintFx.line(_fx, Vector2(ex, top), Vector2(ex, g), Color("#7dff6a", 0.45), 5.0)
			continue
		var poly := PackedVector2Array([Vector2(outer, top), Vector2(ex, top), Vector2(ex, g), Vector2(outer, g)])
		PaintFx.colored_polygon(_fx, poly, Color("#2a1e30"))
		# skulls and ribs stacked up the wall face
		for i in 12:
			var y := g - 30.0 - i * 58.0
			var sx := ex + side * (22.0 + (i % 2) * 18.0)
			PaintFx.circle(_fx, Vector2(sx, y), 20.0, ink)
			PaintFx.circle(_fx, Vector2(sx, y), 17.0, bone)
			PaintFx.circle(_fx, Vector2(sx - 6, y - 2), 4.0, ink)
			PaintFx.circle(_fx, Vector2(sx + 6, y - 2), 4.0, ink)
			var spike := PackedVector2Array([Vector2(ex, y + 18), Vector2(ex - side * 34.0, y + 26), Vector2(ex, y + 34)])
			PaintFx.colored_polygon(_fx, spike, bone)
			PaintFx.polyline(_fx, spike, ink, 3.0)
		PaintFx.line(_fx, Vector2(ex, top), Vector2(ex, g), ink, 6.0)
		PaintFx.line(_fx, Vector2(ex, top), Vector2(ex, g), Color("#7dff6a", 0.55), 2.0)

# ---------------- Навьи стадии (navi-turns.md §3.6) ----------------
# «Кощеево царство» (виток 11):
# - Костяная буря: bones glow behind the hero (tele_warn s), he gathers there
#   and throws spears_low bone spears low along the floor at him (turn, jump);
#   `teles` times.
# - Тесные стены: bone walls crawl in round the hero to p3_wall_min + gap_add,
#   then `dashes` dashes through the gap, each after a floor stripe (roll or
#   jump); spent after the last (open), the walls draw back.
# - Яйцо с дуба: the oak shakes, an egg falls and bounces; he is immortal while
#   it is in play. A swing at it before its third bounce makes him mortal
#   ×mortal_mult for mortal_t s; a missed egg heals heal_if_missed of his hp
#   (never back over the stage mark).
# «Смерть в игле» (виток 19):
# - Игла летит: the needle flies the duck's path for needle_time s, he is
#   immortal until it takes needle_hits swings: then he staggers stagger s.
#   A needle that flies away does not come back before one other move.
# - Морена в нём: an ice double on the hero's far side sweeps low (jump), then
#   he breathes the frost cone (break the line: a pillar, or out of the cone).
# - Последний рывок: three dashes through the hero, sides alternate, gap s
#   apart, each after its floor stripe; a long opening after.

## Immortal while the egg / the needle is in play (hits do nothing).
var nv_immortal: bool = false
## Damage taken ×this while mortal_t > 0 after the egg.
var nv_mortal_k: float = 1.0
## The egg {x, y, vx, vy, b (bounces), bounces, heal, mortal_t, mult, hit_r};
## the needle {x, y, dir, hits, need, cd, t, stagger, hit_r, ...}; {} = none.
var egg: Dictionary = {}
var needle: Dictionary = {}
## A move that may not be picked next (the needle that flew away).
var nv_no_repeat: String = ""
## True while Тесные стены holds the walls in; they draw back otherwise.
var nv_walls_on: bool = false

## Damage he takes in a stage: 0 while immortal, ×mult while mortal. Pure.
static func stage_dmg(dmg: float, immortal: bool, mortal: bool, mult: float) -> float:
	if immortal:
		return 0.0
	return dmg * mult if mortal else dmg

## True when a swing from a hero centred at hc reaches an item at `at`. Pure.
static func item_hit(at: Vector2, hc: Vector2, r: float, ry: float) -> bool:
	return absf(hc.x - at.x) <= r and absf(hc.y - at.y) <= ry

## Where the bones glow: tele_dx behind the hero (the side away from him). Pure.
static func behind_x(boss_x: float, hx: float, dx: float, room_w: float, edge: float) -> float:
	var side := 1.0 if hx >= boss_x else -1.0
	var x := hx + side * dx
	if room_w > 0.0 and (x < edge or x > room_w - edge):
		x = hx - side * dx
	return clampf(x, edge, room_w - edge) if room_w > 0.0 else x

## Where the oak drops the egg: egg_dx beyond the hero (away from Кощей), kept
## in the room; a hero with his back to the wall gets it half that far on
## Кощей's side instead (never at the wall, out of sight). Pure.
static func egg_x(boss_x: float, hx: float, dx: float, room_w: float, edge: float) -> float:
	var side := 1.0 if hx >= boss_x else -1.0
	var x := hx + side * dx
	if room_w <= 0.0:
		return x
	x = clampf(x, edge, room_w - edge)
	if absf(x - hx) < dx * 0.5:
		x = clampf(hx - side * dx * 0.5, edge, room_w - edge)
	return x

## The stage move weights with the move that may not repeat set to 0 (when
## another move can still be picked). Pure.
static func weights_without(ids: Array[String], weights: Array, banned: String) -> Array:
	var out := weights.duplicate()
	var i := ids.find(banned)
	if i < 0:
		return out
	var rest := 0.0
	for j in out.size():
		if j != i:
			rest += float(out[j])
	if rest > 0.0:
		out[i] = 0.0
	return out

func _stage_weights() -> Array:
	return weights_without(NaviStage.move_ids(stage_row), NaviStage.weights(stage_row), nv_no_repeat)

func _on_stage_enter(k: int) -> void:
	super(k)
	wall_st = ""
	wall_l = 0.0
	wall_r = room_w if room_w > 0.0 else 1800.0
	bones.clear()
	quest.clear()
	mortal_t = 0.0
	tele_t = 0.0
	egg = {}
	needle = {}
	nv_immortal = false
	nv_no_repeat = ""
	nv_walls_on = false
	if not _acted_hooked:
		_acted_hooked = true
		Events.hero_acted.connect(_on_hero_acted)

func _stage_begin(id: String, hp_pos: Vector2) -> void:
	super(id, hp_pos)
	if id != "kos_n2_needle":
		nv_no_repeat = ""
	match id:
		"kos_n2_morena":
			nv_then = String(stage_move.get("then", "breath"))
			var side := 1.0 if hp_pos.x >= position.x else -1.0
			_nv_clone(hp_pos.x + side * nvv("mirror_dx", 200.0), t, nvv("dmg", 1.0))
		"kos_n_egg":
			oak_x = egg_x(position.x, hp_pos.x, nvv("egg_dx", 440.0), room_w, stat("spear_edge") + 60.0)

func _nv_tele(hp_pos: Vector2) -> void:
	tele_x = behind_x(position.x, hp_pos.x, nvv("tele_dx", stat("p1_tele_dx")), room_w, stat("spear_edge"))
	st = "nv_tele"
	t = nv_wind(nvv("tele_warn", stat("p1_tele_warn")))
	tele_t = t

## A dash from x0 to x1 after its floor stripe (Тесные стены, Последний рывок).
func _nv_dash(x0: float, x1: float) -> void:
	position.x = x0
	nv_x = x1
	face = 1 if x1 >= x0 else -1
	nv_hit = false
	flash = 0.15
	st = "nv_dash_w"
	t = nv_wind(nvv("dash_warn", stat("p3_dash_warn")))

## Последний рывок: a dash through the hero along nv_dir, span px long.
func _nv_dash_through(hp_pos: Vector2) -> void:
	var half := nvv("span", 1000.0) * 0.5
	var lo := w
	var hi := room_w - w if room_w > 0.0 else hp_pos.x + half
	_nv_dash(clampf(hp_pos.x - nv_dir * half, lo, hi), clampf(hp_pos.x + nv_dir * half, lo, hi))

## Тесные стены: a dash across the gap, from the side away from the hero.
func _nv_dash_walls(hp_pos: Vector2) -> void:
	var lo := wall_l + w * 0.6
	var hi := wall_r - w * 0.6
	var from_lo := hp_pos.x > (lo + hi) * 0.5
	if absf(position.x - lo) < 2.0 or absf(position.x - hi) < 2.0:
		from_lo = absf(position.x - lo) < 2.0
	_nv_dash(lo if from_lo else hi, hi if from_lo else lo)

func _stage_fire(id: String, hp_pos: Vector2) -> void:
	var g := ground()
	match id:
		"kos_n_bone_storm":
			nv_n = int(nvv("teles", 3))
			_nv_tele(hp_pos)
		"kos_n_close_walls":
			var rw := room_w if room_w > 0.0 else 1800.0
			var gap := stat("p3_wall_min") + nvv("gap_add", 60.0)
			nv_x = clampf(hp_pos.x, gap * 0.5, rw - gap * 0.5)
			nv_walls_on = true
			st = "nv_walls"
			t = 12.0
			attack_log.append("walls")
		"kos_n_egg":
			egg = { "x": oak_x, "y": g - nvv("drop_h", 320.0), "vx": nvv("roll", 80.0) * (1.0 if oak_x >= hp_pos.x else -1.0), "vy": 0.0,
				"b": 0, "bounces": int(nvv("bounces", 3)), "heal": nvv("heal_if_missed", 0.05), "mortal_t": nvv("mortal_t", 4.0),
				"mult": nvv("mortal_mult", 1.5), "hit_r": nvv("hit_r", 110.0), "flash": 0.0 }
			nv_immortal = bool(stage_move.get("immortal", true))
			st = "nv_egg"
			t = 12.0
		"kos_n2_needle":
			needle = { "x": position.x, "y": g - stat("p2_duck_high"), "dir": 1 if position.x >= hp_pos.x else -1, "hits": 0,
				"need": int(nvv("needle_hits", 3)), "cd": 0.0, "flash": 0.0, "stagger": nvv("stagger", 2.5), "hit_r": nvv("hit_r", 110.0),
				"hit_cd": nvv("hit_cd", 0.25), "speed": nvv("speed", 260.0) }
			nv_immortal = bool(stage_move.get("immortal_until_hits", true))
			st = "nv_needle"
			t = nvv("needle_time", 6.0)
		"kos_n2_morena":
			st = "nv_mirror"
			t = 0.0
		"kos_n2_last_dash":
			nv_n = int(nvv("dashes", 3))
			nv_dir = 1 if hp_pos.x >= position.x else -1
			_nv_dash_through(hp_pos)
		_:
			super(id, hp_pos)

func _stage_tick(dt: float, hp_pos: Vector2) -> void:
	var g := ground()
	match st:
		"nv_tele":
			vel = Vector2.ZERO
			tele_t = t
			if t <= 0.0:
				tele_t = 0.0
				position.x = tele_x
				flash = 0.2
				face = 1 if hp_pos.x >= position.x else -1
				if world:
					world.add_shake(4.0)
				var n := int(nvv("spears_low", 2))
				for i in n:
					nv_hz.append({ "kind": "nv_bone", "x": position.x + face * w * 0.4, "y": g - stat("p3_bone_y"), "dir": face,
						"t": -nvv("spear_gap", 0.35) * i, "warn": nvv("spear_warn", 0.35), "speed": stat("p3_bone_speed"),
						"hit": false, "dmgk": nvv("dmg", 1.0) })
				st = "nv_volley"
				t = nvv("spear_gap", 0.35) * n + nvv("spear_warn", 0.35) + 0.25
		"nv_volley":
			vel = Vector2.ZERO
			if t <= 0.0:
				nv_n -= 1
				if nv_n > 0:
					_nv_tele(hp_pos)
				else:
					_rest(0.0)
		"nv_walls":
			vel = Vector2.ZERO
			var gap := stat("p3_wall_min") + nvv("gap_add", 60.0)
			var sp := nvv("wall_speed", 420.0) * dt
			wall_l = move_toward(wall_l, nv_x - gap * 0.5, sp)
			wall_r = move_toward(wall_r, nv_x + gap * 0.5, sp)
			position.x = clampf(position.x, wall_l + w * 0.6, wall_r - w * 0.6)
			if (absf(wall_l - (nv_x - gap * 0.5)) < 1.0 and absf(wall_r - (nv_x + gap * 0.5)) < 1.0) or t <= 0.0:
				nv_n = int(nvv("dashes", 2))
				_nv_dash_walls(hp_pos)
		"nv_dash_w":
			vel = Vector2.ZERO
			position.y = move_toward(position.y, g - stat("p3_dash_lift"), stat("rise_speed") * dt * 2.0)
			if t <= 0.0:
				st = "nv_dash"
				t = absf(nv_x - position.x) / maxf(stat("p3_dash_speed"), 1.0) + 0.2
		"nv_dash":
			vel = Vector2.ZERO
			position.y = g - stat("p3_dash_lift")
			position.x = move_toward(position.x, nv_x, stat("p3_dash_speed") * dt)
			if not nv_hit and band_hits(position.x, w * 0.5, stat("p3_dash_band"), g, hp_pos) and _hero_open():
				nv_hit = true
				hurt_hero(nv_dmg("dmg"), Hit.Kind.STRIKE)
			if absf(position.x - nv_x) < 1.0 or t <= 0.0:
				if world:
					world.add_shake(8.0)
				nv_n -= 1
				if nv_n > 0:
					if nv_walls_on:
						_nv_dash_walls(hp_pos)
					else:
						st = "nv_dash_gap"
						t = nvv("gap", 0.5)
				else:
					nv_walls_on = false
					stuck_k = 1.0
					st = "nv_spent"
					t = nvv("open", nvv("spent", stat("p3_dash_rest")))
		"nv_dash_gap":
			vel = Vector2.ZERO
			if t <= 0.0:
				nv_dir = -nv_dir
				_nv_dash_through(hp_pos)
		"nv_spent", "nv_stagger":
			vel = Vector2.ZERO
			if t <= 0.0:
				_rest(0.0)
		"nv_egg":
			vel = Vector2.ZERO
			if egg.is_empty():
				_rest(0.0)
				return
			egg.vy = float(egg.vy) + Tune.f("gravity") * dt
			egg.y = float(egg.y) + float(egg.vy) * dt
			egg.x = float(egg.x) + float(egg.vx) * dt
			egg.flash = maxf(float(egg.flash) - dt, 0.0)
			if room_w > 0.0:
				egg.x = clampf(float(egg.x), stat("spear_edge"), room_w - stat("spear_edge"))
			if float(egg.y) >= g - 14.0:
				egg.y = g - 14.0
				egg.b = int(egg.b) + 1
				if int(egg.b) >= int(egg.bounces):
					# missed: it cracks on the floor and he takes the life back
					hp = NaviStage.heal_capped(hp, max_hp, float(egg.heal), stage_mark(stage_i))
					attack_log.append("egg_missed")
					egg = {}
					nv_immortal = false
					flash = 0.2
					_rest(0.0)
					return
				egg.vy = -nvv("bounce_v", 760.0)
				if world:
					world.add_shake(3.0)
			if t <= 0.0:
				egg = {}
				nv_immortal = false
				_rest(0.0)
		"nv_needle":
			vel = Vector2.ZERO
			if needle.is_empty():
				return
			var dir := int(needle.dir)
			needle.x = float(needle.x) + dir * float(needle.speed) * dt
			var edge := stat("spear_edge")
			if room_w > 0.0 and (float(needle.x) < edge or float(needle.x) > room_w - edge):
				needle.dir = -dir
				needle.x = clampf(float(needle.x), edge, room_w - edge)
			# the duck's path: dips low enough to be struck at the bottom of each
			var k := 0.5 + 0.5 * cos(anim * TAU / maxf(stat("p2_duck_period"), 0.1))
			needle.y = g - stat("p2_duck_low") - k * (stat("p2_duck_high") - stat("p2_duck_low"))
			needle.cd = float(needle.cd) - dt
			needle.flash = maxf(float(needle.flash) - dt, 0.0)
			if t <= 0.0:
				# it flies away: he is open again, the needle waits one other move
				needle = {}
				nv_immortal = false
				nv_no_repeat = "kos_n2_needle"
				attack_log.append("needle_gone")
				_rest(0.0)
		_:
			super(dt, hp_pos)

func _stage_hazards(dt: float, hp_pos: Vector2) -> void:
	super(dt, hp_pos)
	mortal_t = maxf(mortal_t - dt, 0.0)
	if mortal_t <= 0.0:
		nv_mortal_k = 1.0
	wall_hit_cd -= dt
	var rw := room_w if room_w > 0.0 else 1800.0
	if not nv_walls_on and (wall_l > 0.0 or wall_r < rw):
		var e := wall_step(wall_l, wall_r, false, nvv("wall_speed", 420.0) if String(stage_move.get("id", "")) == "kos_n_close_walls" else stat("p3_wall_speed") * 1.5, 0.0, rw, dt)
		wall_l = e.x
		wall_r = e.y
	if wall_l > 0.5 or wall_r < rw - 0.5:
		# the walls push and bite (as in phase 3)
		var p := hero()
		if p and not p.dead:
			var lo := wall_l + Player.W
			var hi := wall_r - Player.W
			if p.position.x < lo or p.position.x > hi:
				p.position.x = clampf(p.position.x, lo, hi)
				if wall_hit_cd <= 0.0 and _hero_open():
					wall_hit_cd = stat("p3_wall_hit_cd")
					hurt_hero(stat("dmg") * stat("p3_wall_dmg_mult"), Hit.Kind.STRIKE)

## A swing of the hero at hp (Events.hero_acted; tests call it): hits the egg
## or the needle when in reach. True when it hit one.
func nv_swing(hp_pos: Vector2) -> bool:
	var hc := hp_pos - Vector2(0, Player.H * 0.5)
	if not egg.is_empty() and item_hit(Vector2(float(egg.x), float(egg.y)), hc, float(egg.hit_r), stat("p2_hit_ry")):
		mortal_t = float(egg.mortal_t)
		nv_mortal_k = float(egg.mult)
		nv_immortal = false
		egg = {}
		attack_log.append("egg_broken")
		say(String((stats.get("lines", {}) as Dictionary).get("needle", "")), 1.6)
		if world:
			world.request_hitstop(0.12)
			world.add_flash(0.3)
		if st == "nv_egg":
			_rest(0.0)
		return true
	if not needle.is_empty() and float(needle.cd) <= 0.0 and item_hit(Vector2(float(needle.x), float(needle.y)), hc, float(needle.hit_r), stat("p2_hit_ry")):
		needle.hits = int(needle.hits) + 1
		needle.cd = float(needle.hit_cd)
		needle.flash = 0.25
		if world:
			world.add_shake(4.0)
		if int(needle.hits) >= int(needle.need):
			var stagger := float(needle.stagger)
			needle = {}
			nv_immortal = false
			attack_log.append("needle_broken")
			say(String((stats.get("lines", {}) as Dictionary).get("needle", "")), 1.6)
			if world:
				world.request_hitstop(0.12)
				world.add_flash(0.3)
			st = "nv_stagger"
			t = stagger
		return true
	return false

## Where the check driver should walk: the egg / the needle in a stage.
func stage_goal() -> Vector2:
	if not egg.is_empty():
		return Vector2(float(egg.x), float(egg.y))
	if not needle.is_empty():
		return Vector2(float(needle.x), float(needle.y))
	return position

func _draw_stage_fx(c: CanvasItem) -> void:
	super(c)
	if dead:
		return
	var g := ground()
	var ink := Color(0.03, 0.02, 0.05)
	var acid := Color("#b4ff3a")
	var font := UiFont.get_font()
	# the dash stripe on the floor (and the arrows of its way)
	if st == "nv_dash_w":
		var k := 1.0 - clampf(t / maxf(nv_wind(nvv("dash_warn", stat("p3_dash_warn"))), 0.01), 0.0, 1.0)
		var th := threat_col(t)
		var band := stat("p3_dash_band")
		var r := Rect2(minf(position.x, nv_x), g - band, absf(nv_x - position.x), band)
		PaintFx.rect(c, r, Color(th, zone_fill(k)))
		PaintFx.rect(c, r, ink, false, 6.0)
		PaintFx.rect(c, r, th, false, 3.0)
		for i in 4:
			var ax := position.x + face * (60.0 + i * 70.0 + fposmod(anim * 200.0, 70.0))
			PaintFx.colored_polygon(c, PackedVector2Array([Vector2(ax, g - band * 0.5 - 12), Vector2(ax + face * 22.0, g - band * 0.5), Vector2(ax, g - band * 0.5 + 12)]), th)
	elif st == "nv_dash":
		for i in 6:
			var sx := position.x - face * (40.0 + i * 36.0)
			PaintFx.line(c, Vector2(sx, g - 20.0 - i * 9.0), Vector2(sx - face * 60.0, g - 20.0 - i * 9.0), Color(0.7, 1.0, 0.5, 0.6 - i * 0.08), 4.0)
	# immortal: a deathless green ward round him while the egg / needle is out
	if nv_immortal:
		var pk := 0.5 + 0.5 * sin(anim * 5.0)
		PaintFx.arc(c, center(), w * 1.05, 0.0, TAU, 40, Color(acid, 0.35 + 0.3 * pk), 4.0)
	if mortal_t > 0.0:
		var km := mortal_t / maxf(nvv("mortal_t", 4.0), 0.01)
		PaintFx.arc(c, center(), w * 1.1, -PI * 0.5, -PI * 0.5 + TAU * km, 40, Color(1.0, 0.4, 0.3, 0.9), 5.0)
	# the egg: a pale egg with the swings it still allows
	if not egg.is_empty():
		var at := Vector2(float(egg.x), float(egg.y))
		PaintFx.circle(c, at, float(egg.hit_r) * 0.45, Color(acid, 0.18 + 0.1 * sin(anim * 9.0)))
		c.draw_set_transform(at, 0.0, Vector2(1, 1.3))
		PaintFx.circle(c, Vector2.ZERO, 15.0, ink)
		PaintFx.circle(c, Vector2.ZERO, 12.0, Color("#f2ead8").lerp(acid, 0.4 if float(egg.flash) > 0.0 else 0.0))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var left := int(egg.bounces) - int(egg.b)
		var txt := "яйцо! бей ×%d" % left
		c.draw_string_outline(font, at + Vector2(-70, -40), txt, HORIZONTAL_ALIGNMENT_CENTER, 140, UiFont.px(16), 5, ink)
		c.draw_string(font, at + Vector2(-70, -40), txt, HORIZONTAL_ALIGNMENT_CENTER, 140, UiFont.px(16), Color("#d8ff9a"))
		PaintFx.colored_polygon(c, Room._oval(Vector2(at.x, g - 2.0), 26.0, 6.0), Color(0, 0, 0, 0.4))
	# the needle: a glowing needle on the duck's path, swings it still needs
	if not needle.is_empty():
		var at2 := Vector2(float(needle.x), float(needle.y))
		var dir := float(int(needle.dir))
		var a := at2 + Vector2(-34.0 * dir, 6)
		var b := at2 + Vector2(34.0 * dir, -6)
		PaintFx.circle(c, at2, 34.0, Color(acid, 0.18))
		PaintFx.line(c, a, b, ink, 8.0)
		PaintFx.line(c, a, b, Color("#e8f0ff").lerp(acid, 0.6 if float(needle.flash) > 0.0 else 0.0), 4.0)
		PaintFx.circle(c, b, 5.0, acid)
		var kt := t / maxf(nvv("needle_time", 6.0), 0.01) if st == "nv_needle" else 0.0
		PaintFx.arc(c, at2, 42.0, -PI * 0.5, -PI * 0.5 + TAU * kt, 32, Color(acid, 0.9), 3.0)
		var txt2 := "игла ×%d" % (int(needle.need) - int(needle.hits))
		c.draw_string_outline(font, at2 + Vector2(-60, -52), txt2, HORIZONTAL_ALIGNMENT_CENTER, 120, UiFont.px(16), 5, ink)
		c.draw_string(font, at2 + Vector2(-60, -52), txt2, HORIZONTAL_ALIGNMENT_CENTER, 120, UiFont.px(16), Color("#d8ff9a"))

# ---------------- koschei_fled (narrative N-4 option Б) ----------------

## Chain cycles of phase 2 he outlived in this fight: the needle came out of the
## egg, its mortal window ran out and the chain started over with him alive.
var chain_lapses: int = 0
## Events.story_beat("koschei_fled") already sent in this fight.
var fled_sent: bool = false

## True when `lapses` outlived chain cycles reach `need` (tuning
## koschei_fled_cycles) on Навий виток `navi_level` >= `from_level`
## (koschei_fled_from). Pure.
static func fled_due(lapses: int, need: int, navi_level: int, from_level: int) -> bool:
	return need > 0 and lapses >= need and navi_level >= from_level

## One chain cycle of phase 2 ended with him alive (the needle went away):
## counts it, and on the koschei_fled_cycles-th one on a Навий виток sends
## Events.story_beat("koschei_fled") once; RunDirector keeps it for Пряха.
func note_lapse() -> void:
	chain_lapses += 1
	attack_log.append("chain_lapse")
	if not fled_sent and fled_due(chain_lapses, int(Tune.f("koschei_fled_cycles")), Navi.level, int(Tune.f("koschei_fled_from"))):
		fled_sent = true
		Events.story_beat.emit("koschei_fled")

## The hero brought the egg from the Дубовая тропа (RunState.needle_stage
## "egg", level-designer LD-3; RunDirector sets it before the fight).
var egg_carried: bool = false

## The needle of his boss lines (when.needle, narrative N-4): true once the
## needle came out of the egg in this fight (defeat lines), or when the hero
## walked in with the egg (kos_intro_needle).
func story_needle() -> bool:
	return needle_broken or egg_carried
