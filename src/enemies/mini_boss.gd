## Хозяин места, a mini-boss (redesign-plan БС-1): one per location behind the
## dangerous door (MiniBossRules). Водяной, Леший, Метелица, Соловей-разбойник,
## Вий. Built on LairBoss: the lubok poster on wake (БС-3), lines over the head,
## phase roar (hitstop, shake, flash), the kneel and the generic BossFinisher at
## 0 hp, the Надлом kneel in the last phase (БС-4), minions that vanish with it.
## What is its own: phases and moves come from data (assets/data/mini_bosses.json
## row, merged over "defaults"): each phase lists [move, weight]; a move is one
## of a small set of readable, telegraphed kinds:
##   zone   — columns rising from the floor after a warning fill (spouts, ice
##            spikes, tree decoys, the iron fist); from the hero, the boss, or
##            marching from the boss toward the hero;
##   line   — a wave / root furrow / snow drift running along the floor;
##   pull   — a whirlpool drags the hero in, the grab hits inside r;
##   summon — minions up to a cap;
##   swap   — the boss and the hero trade places, roots rise where he landed;
##   veil   — snow veil: the boss turns ghost outside a shrunk ward (light_cap), shards fly at him;
##   volley — a fan of shots at the hero;
##   cone   — the whistle: a cone that pushes back and stuns;
##   dive   — up to the nest, a shadow tracks the hero, then the drop;
##   charge — a run across the floor;
##   beam   — Вий's gaze: the servants lift the lids; open hero = burned, hide
##            behind a grave slab (covers) or dash through.
## Every move winds up with the body squash, the threat rim and its own preview
## (Enemy wind-up rules: min_windup after the phase speed-up). The look is drawn
## in code with the comic ink outline (#0e0a08) until a BossSheets sheet is set
## in the row's "sheet" (forms: <id>, anims: idle, attack1..3).
class_name MiniBoss
extends LairBoss

## Ink of the comic outline (art bible).
const INK: Color = Color("#0e0a08")
## States that hold the body off the ground (no gravity, own motion).
const AIR_STATES: Array[String] = ["dive_up", "dive_hang", "dive_fall"]

## Row id in mini_bosses.json.
var mb_id: String = ""
## Move being played: its id and row.
var move_id: String = ""
var mv: Dictionary = {}
## Wind-up multiplier of the difficulty and Пепел (Difficulty.f("windup")).
var wind_k: float = 1.0
## Seconds of the snow veil left and to the next veil shard.
var veil_t: float = 0.0
var veil_shot_t: float = 0.0
## The veil move's row (its light cap and shards outlive the next move).
var veil_mv: Dictionary = {}
## Grave slabs (Вий): Vector3(x, width, height) on the boss's floor.
var covers: Array[Vector3] = []
## The gaze: true while burning, its angle (rad) and whether it already hit.
var beam_on: bool = false
var beam_ang: float = 0.0
var beam_hit: bool = false
## Cone direction locked at the whistle's wind-up start, and whether it hit.
var cone_dir: int = 1
var cone_hit: bool = false
## Dive: the shadow's x and the floor height the boss left.
var dive_x: float = 0.0
## Swap marks (world x of the boss and of the hero at the wind-up).
var swap_a: float = 0.0
var swap_b: float = 0.0
## Pull: whether the grab already landed.
var pull_hit: bool = false
## Wind-up length of the current move (squash and lid progress).
var wind_total: float = 1.0
## Water drops and spray of the water moves (Водяной): {p, v, life, max, r, c}.
var drops: Array[Dictionary] = []
var _covers_set: bool = false
var _sheets: BossSheets

# ---------------- pure helpers (tests/unit/enemies/mini_boss_test.gd) ----------------

## Phase marks of a phases row: the "from" of every phase after the first.
static func phase_marks_of(phases: Array) -> Array:
	var out: Array = []
	for i in range(1, phases.size()):
		out.append(float((phases[i] as Dictionary).get("from", 0.5)))
	return out

## Phase (1-based) at hp fraction `frac` for a phases row.
static func phase_at(frac: float, phases: Array) -> int:
	return mini(LairBoss.phase_for(frac, phase_marks_of(phases)), maxi(phases.size(), 1))

## Move ids of phase `p` (1-based) in order.
static func move_ids(phases: Array, p: int) -> Array[String]:
	var out: Array[String] = []
	if phases.is_empty():
		return out
	for pair: Variant in (phases[clampi(p, 1, phases.size()) - 1] as Dictionary).get("moves", []):
		out.append(String((pair as Array)[0]))
	return out

## Move weights of phase `p` (1-based), same order as move_ids.
static func move_weights(phases: Array, p: int) -> Array:
	var out: Array = []
	if phases.is_empty():
		return out
	for pair: Variant in (phases[clampi(p, 1, phases.size()) - 1] as Dictionary).get("moves", []):
		out.append(float((pair as Array)[1]))
	return out

## Baseline hero damage per second (the lair bosses' model, boss_ttk_test):
## `strike` × the weapon's `weapon_dmg` × `blows_per_s` × `uptime` (share of
## the fight spent hitting).
static func baseline_dps(strike: float, weapon_dmg: float, blows_per_s: float, uptime: float) -> float:
	return strike * weapon_dmg * blows_per_s * uptime

## Seconds to kill: hp × the tier hp multiplier over the baseline dps grown
## `growth` per location past the first (runes, weapons).
static func ttk_estimate(hp: float, tier: int, tier_hp: float, dps1: float, growth: float) -> float:
	var dps := dps1 * (1.0 + growth * float(maxi(tier, 1) - 1))
	return hp * Enemy.tier_mult(tier, tier_hp) / maxf(dps, 0.001)

## TTK of row `r` from the live tables (tuning strike_dmg / tier_hp, the
## blade's dmg in weapons.json, the table's ttk block).
static func ttk_of(r: Dictionary, tbl: Dictionary) -> float:
	var blade: Dictionary = Tune.table("weapons").get("blade", {})
	var cfg: Dictionary = tbl.get("ttk", {})
	var dps := baseline_dps(Tune.f("strike_dmg"), float(blade.get("dmg", 1.0)), float(cfg.get("blows_per_s", 1.6)), float(cfg.get("uptime", 0.4)))
	return ttk_estimate(float(r.get("hp", 0)), int(r.get("tier", 1)), Tune.f("tier_hp"), dps, float(cfg.get("dps_growth", 0.0)))

## True when point `p` lies in the cone from `mouth` facing `dir` (-1/1),
## `length` long, `half` rad either side of the horizontal.
static func cone_hits(mouth: Vector2, dir: int, length: float, half: float, p: Vector2) -> bool:
	var d := p - mouth
	if d.x * float(dir) <= 0.0 or d.length() > length:
		return false
	return absf(atan2(d.y, absf(d.x))) <= half

## True when point `p` is within `half_w` of the ray from `o` at angle `ang`
## (only ahead of the origin).
static func beam_hits(o: Vector2, ang: float, half_w: float, p: Vector2) -> bool:
	var dir := Vector2(cos(ang), sin(ang))
	var d := p - o
	var along := d.dot(dir)
	if along <= 0.0:
		return false
	return absf(d.cross(dir)) <= half_w

## True when a slab (Vector3 x, width, height on `ground_y`) stands between the
## eye at `eye_x` and a hero whose feet are at `hp` (`hero_h` tall) and hides
## him wholly: his head is below the slab top.
static func behind_cover(eye_x: float, hp: Vector2, hero_h: float, slabs: Array[Vector3], ground_y: float) -> bool:
	for c: Vector3 in slabs:
		var lo := minf(eye_x, hp.x)
		var hi := maxf(eye_x, hp.x)
		if c.x > lo and c.x < hi and absf(hp.x - c.x) > c.y * 0.5 - 1.0 and hp.y - hero_h > ground_y - c.z:
			return true
	return false

## Next gaze angle: toward `target` by at most `rate`·dt rad. Pure.
static func sweep_to(ang: float, target: float, rate: float, dt: float) -> float:
	var d := wrapf(target - ang, -PI, PI)
	return ang + clampf(d, -rate * dt, rate * dt)

## Columns of a zone move: x of each column for `from` ("hero", "self",
## "self_to_hero"), the boss at `bx`, the hero at `hx`.
static func zone_xs(from: String, offsets: Array, bx: float, hx: float) -> Array[float]:
	var out: Array[float] = []
	var dir := 1.0 if hx >= bx else -1.0
	for o: Variant in offsets:
		match from:
			"self":
				out.append(bx + float(o))
			"self_to_hero":
				out.append(bx + dir * float(o))
			_:
				out.append(hx + float(o))
	return out

## New mini-boss of row `id`.
static func make_mb(id: String) -> MiniBoss:
	var b := MiniBoss.new()
	b.mb_id = id
	return b

# ---------------- Enemy / LairBoss hooks ----------------

func _load_stats() -> void:
	var tbl := Tune.table(MiniBossRules.TABLE)
	if mb_id == "":
		mb_id = MiniBossRules.id_here(tbl, tier, EnemyRoster.land_of(tier, Tune.table("locations")))
	stats = MiniBossRules.row(tbl, mb_id)
	kind_id = mb_id
	boss_id = mb_id
	w = stat("w")
	h = stat("h")
	max_hp = stat("hp")
	weight = stat("weight")
	drag = Tune.f("enemy_drag")
	boss = true
	title = String(stats.get("name", Lexicon.ru("warden", "Сторож тропы")))
	stats["name"] = title
	stats["phase_marks"] = phase_marks_of(stats.get("phases", []))
	stats["poster"] = { "nick": String(stats.get("nick", "")), "line": String(stats.get("line", "")) }
	var look: Dictionary = stats.get("look", {})
	stats["eye"] = String(look.get("eye", "#ffffff"))
	stats["rage_eye"] = String(look.get("rage_eye", stats.eye))
	if beaten_before < 0:
		beaten_before = _met()
	clears = 0
	ng_moves = []
	ng_wind = 1.0
	wind_k = Difficulty.f("windup")
	_navi_add_move()
	var sheet := String(stats.get("sheet", ""))
	if sheet != "":
		_sheets = BossSheets.open(sheet)
	st = "idle"

## Times this mini-boss was beaten in the save (story.met).
func _met() -> int:
	var m: MetaState = _meta()
	if m == null:
		return 0
	return int((m.story.get("met", {}) as Dictionary).get(mb_id, 0))

func is_winding() -> bool:
	return not dead and (st.ends_with("_w") or st == "roar")

func contact_damage() -> float:
	match st:
		"charge":
			return stat("dmg") * float(mv.get("dmgk", 1.0))
		"dive_up", "dive_hang", "dive_fall":
			return 0.0
	return stat("dmg") * stat("contact_mult")

## Timer speed-up of the current phase (phases[].fast).
func fast() -> float:
	var ph: Array = stats.get("phases", [])
	if ph.is_empty():
		return 1.0
	return float((ph[clampi(phase, 1, ph.size()) - 1] as Dictionary).get("fast", 1.0))

## The snow veil shrinks the amulet's ward (Ward takes the smallest cap) and
## veils the boss outside it; so do the haze of «Белая мгла» and the dark of
## «Поднимите веки» (витки).
func light_cap() -> float:
	var c := float(veil_mv.get("cap", 0.0)) if veil_t > 0.0 and not dead else 0.0
	if navi_dark_t > 0.0 and not dead:
		c = navi_dark_cap if c <= 0.0 else minf(c, navi_dark_cap)
	return c

func _behave(dt: float) -> void:
	if intro_hold(dt):
		return
	think(dt, hero_pos())
	_redraw_fx()

func _move(dt: float) -> void:
	if st in AIR_STATES:
		position += vel * dt
		position.x = _clamp_x(position.x)
		return
	super(dt)

# ---------------- platform chase (design/gdd/enemy-platform-chase.md §3.7) ----------------

## A Хозяин chases over the platforms of its arena with the "boss" block of
## enemy_chase.json: bigger reach, a longer crouch, a slower re-pick.
func hop_cfg() -> Dictionary:
	return PlatformHop.boss_cfg()

func _hop_mode_of(c: Dictionary) -> String:
	return PlatformHop.boss_mode_of(mb_id, c)

## Hops only between moves: the intro is over, no phase ward, nothing of its
## own on the floor (zones, waves and the gaze are laid on its floor and would
## follow it), not in the air of a dive.
func _hop_ok() -> bool:
	return introduced and poster_t <= 0.0 and not damage_immune() and hazards.is_empty() \
			and not beam_on and st == "idle" and not (st in AIR_STATES)

## After a landing the grave slabs (Вий) rise again around it on the new floor.
func _hop_landed() -> void:
	super()
	_covers_set = false
	if world and world.director:
		world.director._note("mini-boss %s %s to floor %.0f (hero %.0f)" % [mb_id, hop.kind, floor_y, hero_pos().y])

func _rest(extra: float) -> void:
	st = "idle"
	beam_on = false
	t = rest_after(float(mv.get("rest", stat("rest"))), extra, fast(), Tune.data)

## The pause after a mini-boss move: (rest + extra) × tuning mini_rest_mult /
## fast, never under mini_rest_floor (boss pace 2026-12-02: the player found
## bosses spam attacks; before it the pause was (rest + extra) / fast, as low
## as 0.4 s). Pure.
static func rest_after(rest: float, extra: float, fast_k: float, tune: Dictionary) -> float:
	var pace := float(tune.get("mini_rest_mult", 1.0))
	return maxf((rest + extra) * pace / maxf(fast_k, 0.01), float(tune.get("mini_rest_floor", 0.0)))

func _enter_rage() -> void:
	super()
	beam_on = false
	vel = Vector2.ZERO
	if not on_ground():
		position.y = ground()

# ---------------- the state machine ----------------

## One tick of the moves and the hazards; reads no nodes except the hero
## through hurt_hero()/hero(), so tests drive it directly.
func think(dt: float, hp_pos: Vector2) -> void:
	t -= dt
	line_t -= dt
	navi_dark_t = maxf(0.0, navi_dark_t - dt)
	navi_haze_t = maxf(0.0, navi_haze_t - dt)
	if not _covers_set:
		_covers_set = true
		_place_covers()
	if veil_t > 0.0:
		veil_t -= dt
		veil_shot_t -= dt
		if veil_shot_t <= 0.0:
			veil_shot_t = float(veil_mv.get("every", 0.9))
			_veil_shot(hp_pos)
	var dx := hp_pos.x - position.x
	if st not in ["charge", "cone_w", "cone"] and st not in AIR_STATES:
		face = int(signf(dx)) if dx != 0.0 else face
	match st:
		"idle":
			vel.x = face * stat("walk_speed") if absf(dx) > stat("walk_keep") else 0.0
			if t <= 0.0:
				_pick(hp_pos)
		"roar":
			vel.x = 0.0
			if t <= 0.0:
				_rest(0.0)
		"pull":
			vel.x = 0.0
			_tick_pull(dt, hp_pos)
		"cone":
			vel.x = 0.0
			_tick_cone(hp_pos)
		"beam":
			vel.x = 0.0
			_tick_beam(dt, hp_pos)
		"navi_act":
			vel.x = 0.0
			_tick_navi_mb(dt, hp_pos)
		"charge":
			vel.x = face * float(mv.get("speed", 600.0))
			var edge := _at_edge(face)
			if t <= 0.0 or edge:
				vel.x = 0.0
				if world:
					world.add_shake(8.0)
				_rest(0.0)
		"dive_up":
			if t <= 0.0:
				st = "dive_hang"
				vel = Vector2.ZERO
				t = float(mv.get("hang", 0.75)) / fast()
				dive_x = position.x
		"dive_hang":
			vel = Vector2.ZERO
			# the shadow tracks the hero, then locks for windup_blink + 0.25 s
			if t > Tune.f("windup_blink") + 0.25:
				dive_x = _clamp_x(move_toward(dive_x, hp_pos.x, 900.0 * dt))
			position.x = move_toward(position.x, dive_x, 1200.0 * dt)
			if t <= 0.0:
				st = "dive_fall"
				position.x = dive_x
				vel = Vector2(0.0, float(mv.get("up", 300.0)) / maxf(float(mv.get("fall_t", 0.3)), 0.05))
		"dive_fall":
			if position.y >= ground():
				position.y = ground()
				vel = Vector2.ZERO
				_dive_land(hp_pos)
		_:
			if st.ends_with("_w"):
				vel.x = 0.0
				if t <= 0.0:
					_fire(hp_pos)
	_tick_hazards_mb(dt, hp_pos)

## Rolls the next move of this phase (LairBoss.roll_attack memory) and starts its wind-up.
func _pick(hp_pos: Vector2) -> void:
	vel.x = 0.0
	var ph: Array = stats.get("phases", [])
	var ids := move_ids(ph, phase)
	if ids.is_empty():
		t = 1.0
		return
	var i := roll_attack(move_weights(ph, phase))
	start_move(ids[clampi(i, 0, ids.size() - 1)], hp_pos)

## Starts move `id` (its wind-up). Public for the checks and the tests.
func start_move(id: String, hp_pos: Vector2) -> void:
	move_id = id
	mv = (stats.get("moves", {}) as Dictionary).get(id, {})
	var kind := String(mv.get("kind", "zone"))
	attack_log.append(id)
	st = kind + "_w"
	_sfx("wind")
	wind_total = windup(float(mv.get("wind", 0.8)) * wind_k, fast(), stat("min_windup"))
	t = wind_total
	match kind:
		"cone":
			cone_dir = face
			cone_hit = false
		"swap":
			swap_a = position.x
			swap_b = hp_pos.x
		"pull":
			pull_hit = false
		"beam":
			beam_hit = false
		"navi":
			_navi_wind_start(hp_pos)

## The wind-up ended: the move lands (or its active state starts).
func _fire(hp_pos: Vector2) -> void:
	var kind := String(mv.get("kind", "zone"))
	match kind:
		"zone":
			_lay_zone(hp_pos)
			_rest(0.0)
		"line":
			var dirs: Array = [-1, 1] if bool(mv.get("both", false)) else [face]
			for d: int in dirs:
				hazards.append({ "kind": "mline", "x": position.x + d * w * 0.5, "dir": d, "t": float(mv.get("life", 3.0)),
					"wait": float(mv.get("pre", 0.4)), "pre": float(mv.get("pre", 0.4)), "v": float(mv.get("speed", 400.0)),
					"w": float(mv.get("w", 36.0)), "h": float(mv.get("h", 56.0)), "look": String(mv.get("look", "wave")),
					"dmgk": float(mv.get("dmgk", 1.0)), "hit": false })
			_sfx("act")
			_rest(0.0)
		"pull":
			st = "pull"
			t = float(mv.get("act", 1.5))
			_sfx("act")
		"summon":
			_summon_mb()
			_sfx("act")
			_rest(0.0)
		"swap":
			_swap(hp_pos)
			_sfx("act")
			_rest(0.0)
		"veil":
			veil_mv = mv.duplicate()
			veil_t = float(mv.get("time", 4.0))
			veil_shot_t = 0.3
			if world:
				world.add_flash(0.15)
			_sfx("act")
			_rest(0.0)
		"volley":
			_volley(hp_pos)
			_sfx("act")
			_rest(0.0)
		"cone":
			st = "cone"
			t = float(mv.get("act", 0.6))
			if world:
				world.add_shake(6.0)
		"dive":
			st = "dive_up"
			var up_t := maxf(float(mv.get("up_t", 0.5)), 0.05)
			t = up_t
			vel = Vector2(0.0, -float(mv.get("up", 300.0)) / up_t)
		"charge":
			st = "charge"
			t = float(mv.get("time", 0.6))
		"beam":
			st = "beam"
			t = float(mv.get("act", 1.2))
			beam_on = true
			beam_ang = (_hero_mid(hp_pos) - eye_at()).angle()
			if world:
				world.add_shake(5.0)
		"navi":
			_navi_fire(hp_pos)
		_:
			_rest(0.0)

# ---------------- moves ----------------

func _lay_zone(hp_pos: Vector2) -> void:
	var xs := zone_xs(String(mv.get("from", "hero")), mv.get("offsets", [0]), position.x, hp_pos.x)
	var step := float(mv.get("step", 0.0))
	for i in xs.size():
		hazards.append({ "kind": "mzone", "x": _clamp_x(xs[i]), "t": -step * i, "warn": float(mv.get("warn", 0.9)),
			"act": float(mv.get("act", 0.4)), "w": float(mv.get("w", 110.0)), "h": float(mv.get("h", 200.0)),
			"look": String(mv.get("look", "spout")), "dmgk": float(mv.get("dmgk", 1.0)), "hit": false,
			"sfx": (mv.get("sfx", {}) as Dictionary).get("act", "") })
	_sfx("warn")

func _tick_pull(dt: float, hp_pos: Vector2) -> void:
	var p := hero()
	var r := float(mv.get("r", 120.0))
	if p and not p.dead and p.dash_t <= 0.0 and absf(p.position.y - ground()) < 220.0:
		var d := signf(position.x - p.position.x)
		if absf(position.x - p.position.x) > r * 0.5:
			p.position.x += d * float(mv.get("force", 240.0)) * dt
	if t <= 0.0:
		if not pull_hit and absf(hp_pos.x - position.x) < r + Player.W * 0.5 and absf(hp_pos.y - ground()) < 140.0 and _hero_open():
			pull_hit = true
			hurt_hero(stat("dmg") * float(mv.get("dmgk", 1.0)), Hit.Kind.STRIKE)
		if world:
			world.add_shake(10.0)
		_rest(0.0)

func _tick_cone(hp_pos: Vector2) -> void:
	var p := hero()
	if not cone_hit and cone_hits(mouth_at(), cone_dir, float(mv.get("len", 600.0)), float(mv.get("half", 0.35)), _hero_mid(hp_pos)) and _hero_open():
		cone_hit = true
		hurt_hero(stat("dmg") * float(mv.get("dmgk", 0.7)), Hit.Kind.PROJECTILE)
		if p:
			p.velocity.x = cone_dir * float(mv.get("push", 700.0))
			p.velocity.y = -220.0
			p.frozen_t = maxf(p.frozen_t, float(mv.get("stun", 0.6)))
	if t <= 0.0:
		_rest(0.0)

func _tick_beam(dt: float, hp_pos: Vector2) -> void:
	var o := eye_at()
	beam_ang = sweep_to(beam_ang, (_hero_mid(hp_pos) - o).angle(), float(mv.get("sweep", 0.4)), dt)
	if not beam_hit and beam_hits(o, beam_ang, float(mv.get("half_w", 26.0)) + Player.W * 0.5, _hero_mid(hp_pos)) \
			and not behind_cover(o.x, hp_pos, Player.H, covers, ground()) and _hero_open():
		beam_hit = true
		hurt_hero(stat("dmg") * float(mv.get("dmgk", 1.4)), Hit.Kind.PROJECTILE)
	if t <= 0.0:
		_rest(0.0)

func _dive_land(hp_pos: Vector2) -> void:
	if world:
		world.add_shake(float(mv.get("shake", 12.0)))
	if absf(hp_pos.x - position.x) < float(mv.get("r", 120.0)) and hp_pos.y > ground() - 90.0 and _hero_open():
		hurt_hero(stat("dmg") * float(mv.get("dmgk", 1.3)), Hit.Kind.STRIKE)
	_rest(0.0)

func _summon_mb() -> void:
	minions.assign(minions.filter(func(m: Variant) -> bool: return is_instance_valid(m) and not (m as Enemy).dead))
	var kinds: Array = mv.get("kinds", [])
	var room := maxi(int(mv.get("cap", 3)) - minions.size(), 0)
	for j in mini(kinds.size(), room):
		var e := EnemyRoster.make(String(kinds[j]))
		if e == null:
			continue
		var side := -1.0 if j % 2 == 0 else 1.0
		var x := _clamp_x(position.x + side * float(mv.get("dx", 180.0)) * float(1 + (j >> 1)))
		var y := ground()
		if bool(Tune.row("enemies", String(kinds[j])).get("flies", false)):
			y = ground() - float(mv.get("fly_dy", 160.0))
		minions.append(e)
		fx_burst("dead_hands", Vector2(x, ground() + 8.0), "", BossFx.FOOT, 120.0, side > 0.0, 12.0)
		if String(mv.get("look", "")) == "drowned":
			fx_burst("drowned_rise", Vector2(x, ground() + 8.0), "", BossFx.FOOT, 110.0, false, 8.0)
			_splash(Vector2(x, ground()), 14, 260.0)
		if world:
			world.spawn_enemy(e, Vector2(x, y), -1, false, rng.randi())
		else:
			e.position = Vector2(x, y)

func _swap(hp_pos: Vector2) -> void:
	var p := hero()
	var bx := position.x
	var same_floor := absf(hp_pos.y - ground()) < 40.0
	position.x = _clamp_x(hp_pos.x)
	if p and same_floor:
		p.position.x = bx
		p.velocity = Vector2.ZERO
	if world:
		world.add_flash(0.12)
	# roots rise where the hero now stands: he must move
	var land := bx if same_floor else hp_pos.x
	hazards.append({ "kind": "mzone", "x": _clamp_x(land), "t": 0.0, "warn": float(mv.get("post_warn", 0.7)),
		"act": float(mv.get("act", 0.35)), "w": float(mv.get("w", 170.0)), "h": float(mv.get("h", 170.0)),
		"look": "roots", "dmgk": float(mv.get("dmgk", 1.0)), "hit": false })

func _volley(hp_pos: Vector2) -> void:
	var n := int(mv.get("n", 3))
	var from := Vector2(position.x + face * w * 0.4, position.y - h * 0.62)
	var base := (_hero_mid(hp_pos) - from).angle()
	var spread := float(mv.get("spread", 0.4))
	for i in n:
		var a := base + (float(i) - float(n - 1) / 2.0) * (spread / maxf(float(n - 1), 1.0))
		fire(from, Vector2(cos(a), sin(a)) * float(mv.get("speed", 500.0)), float(mv.get("r", 11.0)),
			stat("dmg") * float(mv.get("dmgk", 0.7)), float(mv.get("life", 2.4)))

func _veil_shot(hp_pos: Vector2) -> void:
	var from := Vector2(position.x, position.y - h * 0.7)
	var a := (_hero_mid(hp_pos) - from).angle()
	for i in int(veil_mv.get("n", 1)):
		var ai := a + (float(i) - float(int(veil_mv.get("n", 1)) - 1) / 2.0) * 0.2
		fire(from, Vector2(cos(ai), sin(ai)) * float(veil_mv.get("speed", 320.0)), float(veil_mv.get("r", 12.0)),
			stat("dmg") * float(veil_mv.get("dmgk", 0.6)), float(veil_mv.get("life", 3.0)))

func _place_covers() -> void:
	var c: Dictionary = stats.get("covers", {})
	covers.clear()
	for o: Variant in c.get("offsets", []):
		covers.append(Vector3(_clamp_x(position.x + float(o)), float(c.get("w", 70.0)), float(c.get("h", 92.0))))

# ---------------- hazards ----------------

func _tick_hazards_mb(dt: float, hp_pos: Vector2) -> void:
	var g := ground()
	var dmg := stat("dmg")
	for hz: Dictionary in hazards:
		match String(hz.kind):
			"mzone":
				hz.t = float(hz.t) + dt
				var warn := float(hz.warn)
				if not hz.hit and float(hz.t) >= warn and float(hz.t) < warn + float(hz.act) \
						and absf(hp_pos.x - float(hz.x)) < float(hz.w) * 0.5 + Player.W * 0.5 \
						and hp_pos.y > g - float(hz.h) and hp_pos.y < g + 40.0 and _hero_open():
					hz.hit = true
					hurt_hero(dmg * float(hz.dmgk), Hit.Kind.PROJECTILE)
				if float(hz.t) >= warn and float(hz.t) - dt < warn:
					if world:
						world.add_shake(5.0)
					if String(hz.look) == "spout":
						_splash(Vector2(float(hz.x), g), 18, 420.0)
					_sfx_id(String(hz.get("sfx", "")), Vector2(float(hz.x), g))
			"mline":
				if float(hz.wait) > 0.0:
					hz.wait = float(hz.wait) - dt
					if float(hz.wait) <= 0.0 and int(hz.dir) == face:
						_sfx("act")
					continue
				if String(hz.look) == "wave" and rng.randf() < dt * 30.0:
					drops.append({ "p": Vector2(float(hz.x) - int(hz.dir) * 6.0, g - float(hz.h) * 0.9),
						"v": Vector2(-int(hz.dir) * rng.randf_range(40, 140), -rng.randf_range(120, 260)), "life": 0.6, "max": 0.6,
						"r": rng.randf_range(2.0, 4.0) })
				hz.t = float(hz.t) - dt
				hz.x = float(hz.x) + int(hz.dir) * float(hz.v) * dt
				if _out(float(hz.x)):
					hz.t = 0.0
				if not hz.hit and absf(hp_pos.x - float(hz.x)) < float(hz.w) and hp_pos.y > g - float(hz.h) and hp_pos.y < g + 40.0 and _hero_open():
					hz.hit = true
					hurt_hero(dmg * float(hz.dmgk), Hit.Kind.PROJECTILE)
	_tick_drops(dt)
	if st == "pull" and rng.randf() < dt * 40.0:
		# The whirlpool drags water in: streaks run toward its eye along the floor.
		var r := float(mv.get("r", 120.0)) * 1.6
		var sd := -1.0 if rng.randf() < 0.5 else 1.0
		drops.append({ "p": Vector2(position.x + sd * r, g - rng.randf_range(2, 10)), "v": Vector2(-sd * rng.randf_range(260, 380), 0.0),
			"life": 0.5, "max": 0.5, "r": rng.randf_range(2.0, 3.5), "streak": true, "grav": 0.0 })
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool:
		if String(hz.kind) == "mzone":
			return float(hz.t) < float(hz.warn) + float(hz.act) + 0.25
		return float(hz.t) > 0.0))

## Plays this move's `key` sound (mini_bosses.json move "sfx": {wind, warn,
## act}) near the boss; nothing when the move has none.
func _sfx(key: String) -> void:
	_sfx_id(String((mv.get("sfx", {}) as Dictionary).get(key, "")), position)

func _sfx_id(id: String, at: Vector2) -> void:
	if id == "" or not is_inside_tree():
		return
	var au := get_node_or_null("/root/Audio")
	if au:
		au.call("play_near", StringName(id), at)

## Throws `n` water drops up from `at` (speed up to `up` px/s).
func _splash(at: Vector2, n: int, up: float) -> void:
	fx_burst("splash", at + Vector2(0, 8.0), "", BossFx.FOOT, clampf(up * 0.4, 60.0, 140.0), false, 12.0)
	for i in n:
		var a := rng.randf_range(-PI * 0.85, -PI * 0.15)
		drops.append({ "p": at + Vector2(rng.randf_range(-20, 20), -4.0), "v": Vector2.from_angle(a) * rng.randf_range(up * 0.4, up),
			"life": rng.randf_range(0.5, 0.9), "max": 0.9, "r": rng.randf_range(2.5, 5.0) })

## Moves the drops (gravity, the floor ends them).
func _tick_drops(dt: float) -> void:
	if drops.is_empty():
		return
	var g := ground()
	for d: Dictionary in drops:
		d.life = float(d.life) - dt
		var v: Vector2 = d.v
		v.y += float(d.get("grav", 1400.0)) * dt
		d.v = v
		d.p = (d.p as Vector2) + v * dt
		if (d.p as Vector2).y > g:
			d.life = 0.0
	drops.assign(drops.filter(func(d: Dictionary) -> bool: return float(d.life) > 0.0))

# ---------------- geometry ----------------

## The eye (Вий's gaze origin), world space.
func eye_at() -> Vector2:
	return position + Vector2(face * w * 0.12, -h * 0.74)

## The whistle's mouth, world space.
func mouth_at() -> Vector2:
	return position + Vector2(cone_dir * w * 0.45, -h * 0.68)

func _hero_mid(hp_pos: Vector2) -> Vector2:
	return hp_pos - Vector2(0, Player.H * 0.5)

## Left and right walking limits of the boss's floor (level span, else the room).
func _limits() -> Vector2:
	if span.y > span.x:
		return Vector2(span.x + w * 0.5, maxf(span.x + w * 0.5, span.y - w * 0.5))
	if room_w > 0.0:
		return Vector2(w * 0.5 + 20.0, room_w - w * 0.5 - 20.0)
	return Vector2(-INF, INF)

func _clamp_x(x: float) -> float:
	var l := _limits()
	return clampf(x, l.x, l.y)

func _out(x: float) -> bool:
	var l := _limits()
	return x < l.x - w or x > l.y + w

func _at_edge(dir: int) -> bool:
	var l := _limits()
	return (dir < 0 and position.x <= l.x + 2.0) or (dir > 0 and position.x >= l.y - 2.0)

# ---------------- light ----------------

# ---------------- drawing ----------------

## Wind-up progress 0..1 of the current move (0 outside a wind-up).
func wind_k01() -> float:
	if not st.ends_with("_w"):
		return 0.0
	return clampf(1.0 - t / maxf(wind_total, 0.01), 0.0, 1.0)

## Fill colour with the hit flash (white for `flash` s) and the veil fade.
func _c(hex: String) -> Color:
	var c := Color(hex)
	if flash > 0.0:
		c = c.lerp(Color.WHITE, 0.85)
	return c

## Filled polygon with the thick ink outline and a moonlit rim along its
## upper edge (the art bible's cold top light), so the silhouette reads in the dark.
func _ink(pts: PackedVector2Array, fill: Color, width: float = 5.0) -> void:
	PaintFx.colored_polygon(self, pts, fill)
	var cy := 0.0
	for p: Vector2 in pts:
		cy += p.y
	cy /= maxf(pts.size(), 1.0)
	var moon := Color(String(stats.get("moon", "#c9d2ff")), 0.7)
	var run := PackedVector2Array()
	for i in pts.size() + 1:
		var p2: Vector2 = pts[i % pts.size()]
		if p2.y < cy:
			run.append(p2 + Vector2(0, 3.0))
		elif run.size() > 1:
			PaintFx.polyline(self, run, moon, 3.0)
			run.clear()
		else:
			run.clear()
	if run.size() > 1:
		PaintFx.polyline(self, run, moon, 3.0)
	var closed := pts.duplicate()
	closed.append(pts[0])
	PaintFx.polyline(self, closed, INK, width)

## Ellipse points round `c` with radii `r`.
static func oval(c: Vector2, r: Vector2, n: int = 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	return pts

## Ink-edged thick line (limbs, branches).
func _limb(a: Vector2, b: Vector2, wdt: float, col: Color) -> void:
	PaintFx.line(self, a, b, INK, wdt + 6.0)
	PaintFx.line(self, a, b, col, wdt)
	PaintFx.circle(self, a, wdt * 0.5 + 3.0, INK)
	PaintFx.circle(self, a, wdt * 0.5, col)
	PaintFx.circle(self, b, wdt * 0.5 + 3.0, INK)
	PaintFx.circle(self, b, wdt * 0.5, col)

func _draw() -> void:
	if _skin_draw():
		return
	var k := wind_k01()
	var sq := stat("squash")
	var sy := 1.0 - sq * k
	var sx := 1.0 + sq * 0.6 * k
	if st in ["charge", "cone", "dive_fall", "pull", "beam"]:
		sy = 1.0 + sq * 0.5
		sx = 1.0 - sq * 0.3
	var bob := sin(anim * 2.2) * stat("bob") if st == "idle" else 0.0
	var lift := float(stats.get("flies_h", 0.0)) + (sin(anim * 1.6) * 6.0 if stats.has("flies_h") else 0.0)
	if dead:
		var dk := 0.5 if finisher and is_instance_valid(finisher) else clampf(_linger / maxf(stat("death_linger"), 0.01), 0.0, 1.0)
		sy *= 1.0 - 0.45 * dk
		sx *= 1.0 + 0.15 * dk
		lift *= 1.0 - dk
	else:
		_draw_windup_glow()
	if _sheets and _draw_sheet(sx, sy, bob - lift):
		_draw_overlay_mb()
		return
	# The code-drawn look is a debug placeholder only (art-director TZ VD-02):
	# a release build never ships it (MiniBossRules.shippable keeps such a
	# mini-boss out of the pool there).
	if not OS.is_debug_build():
		_draw_overlay_mb()
		return
	draw_set_transform(Vector2(0, bob - lift), 0.0, Vector2(face * sx, sy))
	var mod_a := 0.4 if veil_t > 0.0 else 1.0
	modulate.a = mod_a if not dead else modulate.a
	match String((stats.get("look", {}) as Dictionary).get("shape", "vodyanoy")):
		"leshy":
			_draw_leshy(k)
		"metelitsa":
			_draw_metelitsa(k)
		"solovey":
			_draw_solovey(k)
		"viy":
			_draw_viy(k)
		_:
			_draw_vodyanoy(k)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_rim(sx, sy, bob - lift)
	_draw_overlay_mb()

## The drawn sheet: form = id; the anim from sheet_anim(), through
## sheet_fallback() when the set lacks it.
func _draw_sheet(sx: float, sy: float, dy: float) -> bool:
	var anim_id := sheet_anim(st, String(mv.get("anim", "attack1")), dead,
		finisher != null and is_instance_valid(finisher), absf(vel.x) > 5.0)
	anim_id = sheet_fallback(anim_id, func(a: String) -> bool: return _sheets.has(mb_id, a))
	var mod := Color(3, 3, 3) if flash > 0.0 else Color.WHITE
	return _sheets.draw(self, mb_id, anim_id, anim, Vector2(0, dy), face, (sx + sy) * 0.5, mod)

## The anim drawn while a sheet set is partial: the anim itself, else death
## sinks to the kneel (both end on the ground), else idle. Pure (tested):
## `has` says whether the set holds an anim.
static func sheet_fallback(anim_id: String, has: Callable) -> String:
	if bool(has.call(anim_id)):
		return anim_id
	if anim_id == "death" and bool(has.call("kneel")):
		return "kneel"
	return "idle"

## Sheet anim for a state. Pure (tested): kneel while the finisher waits,
## death when dead, the move's anim (attack1..3) while a move plays, move
## while walking, else idle.
static func sheet_anim(state: String, move_anim: String, is_dead: bool, kneeling: bool, walking: bool) -> String:
	if is_dead:
		return "kneel" if kneeling else "death"
	if state != "idle" and state != "roar":
		return move_anim
	return "move" if walking else "idle"

## The threat rim round the body while winding up (Enemy rule).
func _draw_rim(sx: float, sy: float, dy: float) -> void:
	if not is_winding():
		return
	var pts := PackedVector2Array()
	for p: Vector2 in oval(Vector2(0, -h * 0.5), Vector2(w * 0.62, h * 0.56), 24):
		pts.append(Vector2(p.x * sx, p.y * sy + dy))
	_draw_windup_outline(pts)

func _draw_overlay_mb() -> void:
	draw_set_transform(Vector2.ZERO)
	# the boss bar is on _ui; only statuses, Надлом and numbers here
	var keep := hp
	hp = max_hp
	_draw_overlay()
	hp = keep

func _eyes(a: Vector2, b: Vector2, size: float) -> void:
	stats["eye"] = String(stats.rage_eye) if phase >= 2 else String((stats.get("look", {}) as Dictionary).get("eye", "#ffffff"))
	if not dead:
		_draw_eyes(a, b, size, face)

func _draw_vodyanoy(k: float) -> void:
	var lk: Dictionary = stats.look
	var body := _c(lk.body)
	var belly := _c(lk.belly)
	var hair := _c(lk.hair)
	var acc := _c(lk.accent)
	# webbed feet
	_ink(PackedVector2Array([Vector2(-w * 0.38, 0), Vector2(-w * 0.1, 0), Vector2(-w * 0.2, -14)]), body)
	_ink(PackedVector2Array([Vector2(w * 0.08, 0), Vector2(w * 0.4, 0), Vector2(w * 0.2, -14)]), body)
	# the fat body and the belly
	_ink(oval(Vector2(0, -h * 0.36), Vector2(w * 0.55, h * 0.33)), body, 6.0)
	PaintFx.colored_polygon(self, oval(Vector2(w * 0.08, -h * 0.3), Vector2(w * 0.32, h * 0.22)), belly)
	# head hunched into the shoulders
	_ink(oval(Vector2(w * 0.12, -h * 0.72), Vector2(w * 0.36, h * 0.2)), body, 6.0)
	# wide frog mouth
	PaintFx.arc(self, Vector2(w * 0.2, -h * 0.66), w * 0.2, 0.2, 2.6, 10, INK, 4.0)
	# weed beard and hair, swaying
	for i in 6:
		var x := -w * 0.1 + i * w * 0.08
		var sway := sin(anim * 2.0 + i) * 5.0
		_limb(Vector2(x, -h * 0.6), Vector2(x - 4 + sway, -h * 0.42 + (i % 3) * 8.0), 4.0, hair)
	for i in 4:
		var x2 := -w * 0.18 + i * w * 0.1
		_limb(Vector2(x2, -h * 0.88), Vector2(x2 - 18 + sin(anim * 1.4 + i) * 4.0, -h * 0.98), 4.0, hair)
	# the arm: raised in the wind-up (gathering the water), a webbed hand
	var sh := Vector2(w * 0.36, -h * 0.5)
	var hand := sh + (Vector2(10, -h * 0.4 * (0.5 + k)) if k > 0.0 else Vector2(w * 0.3, h * 0.12))
	_limb(sh, hand, 12.0, body)
	_ink(PackedVector2Array([hand + Vector2(-12, 0), hand + Vector2(14, -14), hand + Vector2(16, 10)]), acc, 3.0)
	# drips
	for i in 3:
		var ph := fmod(anim * 1.3 + i * 0.33, 1.0)
		PaintFx.circle(self, Vector2(-w * 0.3 + i * w * 0.3, -h * 0.2 + ph * h * 0.2), 3.0, Color(acc, 1.0 - ph))
	_eyes(Vector2(w * 0.04, -h * 0.84), Vector2(w * 0.28, -h * 0.84), 5.0)

func _draw_leshy(k: float) -> void:
	var lk: Dictionary = stats.look
	var bark := _c(lk.body)
	var moss := _c(lk.belly)
	var leaf := _c(lk.accent)
	# root legs
	_limb(Vector2(-w * 0.15, -h * 0.3), Vector2(-w * 0.45, 0), 10.0, bark)
	_limb(Vector2(w * 0.12, -h * 0.3), Vector2(w * 0.4, 0), 10.0, bark)
	# the trunk, tapering, leaning back in the wind-up
	var lean := -k * 14.0
	_ink(PackedVector2Array([Vector2(-w * 0.3, -h * 0.25), Vector2(w * 0.3, -h * 0.25), Vector2(w * 0.2 + lean, -h * 0.82),
		Vector2(lean, -h * 0.9), Vector2(-w * 0.22 + lean, -h * 0.82)]), bark, 6.0)
	# bark cracks
	for i in 3:
		PaintFx.line(self, Vector2(-w * 0.1 + i * w * 0.1, -h * 0.3), Vector2(-w * 0.08 + i * w * 0.1 + lean * 0.5, -h * 0.6), INK, 2.5)
	# moss beard
	_ink(PackedVector2Array([Vector2(-w * 0.05 + lean, -h * 0.68), Vector2(w * 0.25 + lean, -h * 0.68), Vector2(w * 0.12 + lean, -h * 0.42)]), moss, 4.0)
	# antler branches with leaves
	for s: float in [-1.0, 1.0]:
		var base := Vector2(s * w * 0.12 + lean, -h * 0.88)
		var tip := base + Vector2(s * w * 0.4, -h * 0.22 - k * 10.0)
		_limb(base, tip, 6.0, bark)
		_limb(base.lerp(tip, 0.5), base.lerp(tip, 0.5) + Vector2(s * 4.0, -h * 0.16), 4.0, bark)
		_ink(oval(tip, Vector2(12, 8), 10), leaf, 3.0)
	# the long arm with twig fingers, swung back in the wind-up
	var sh := Vector2(w * 0.25 + lean, -h * 0.7)
	var hand := sh + (Vector2(-w * 0.3, -h * 0.25) if k > 0.0 else Vector2(w * 0.38, h * 0.3))
	_limb(sh, hand, 8.0, bark)
	for f in 3:
		_limb(hand, hand + Vector2(14.0 + f * 4.0, -10.0 + f * 10.0), 3.0, bark)
	_eyes(Vector2(w * 0.02 + lean, -h * 0.76), Vector2(w * 0.18 + lean, -h * 0.76), 4.5)

func _draw_metelitsa(k: float) -> void:
	var lk: Dictionary = stats.look
	var gown := _c(lk.body)
	var pale := _c(lk.belly)
	var snow := _c(lk.accent)
	var hair := _c(lk.hair)
	# hair streaming back in the wind
	var hp2 := PackedVector2Array([Vector2(-w * 0.05, -h * 0.92), Vector2(-w * 0.9 - sin(anim * 2.0) * 10.0, -h * 0.8),
		Vector2(-w * 1.1, -h * 0.55 + sin(anim * 2.5) * 8.0), Vector2(-w * 0.2, -h * 0.66)])
	_ink(hp2, hair, 4.0)
	# the gown: a bell of snow with a ragged hem
	var gw := PackedVector2Array([Vector2(-w * 0.16, -h * 0.68), Vector2(w * 0.16, -h * 0.68)])
	for i in 7:
		var f := float(i) / 6.0
		gw.append(Vector2(lerpf(w * 0.55, -w * 0.55, f), -(i % 2) * 12.0 + sin(anim * 3.0 + i) * 3.0))
	_ink(gw, gown, 5.0)
	PaintFx.colored_polygon(self, PackedVector2Array([Vector2(-w * 0.08, -h * 0.66), Vector2(w * 0.08, -h * 0.66), Vector2(w * 0.25, -h * 0.05), Vector2(-w * 0.25, -h * 0.05)]), pale)
	# the wide sleeves: spread in the wind-up
	for s: float in [-1.0, 1.0]:
		var sh := Vector2(s * w * 0.14, -h * 0.64)
		var hand := sh + Vector2(s * w * (0.35 + 0.4 * k), -h * (0.05 + 0.3 * k))
		_ink(PackedVector2Array([sh, hand + Vector2(0, -10), hand + Vector2(0, 18)]), pale, 4.0)
		PaintFx.circle(self, hand, 5.0 + k * 4.0, Color(snow, 0.9))
	# head with an ice crown
	_ink(oval(Vector2(0, -h * 0.8), Vector2(w * 0.16, h * 0.11), 16), pale, 4.0)
	for i in 5:
		var cx := -w * 0.12 + i * w * 0.06
		_ink(PackedVector2Array([Vector2(cx - 4, -h * 0.88), Vector2(cx + 4, -h * 0.88), Vector2(cx, -h * 0.98 - (i % 2) * 8.0)]), snow, 2.5)
	# snowflakes round her
	for i in 6:
		var a := anim * 0.8 + i * TAU / 6.0
		PaintFx.circle(self, Vector2(cos(a) * w * 0.8, -h * 0.5 + sin(a) * h * 0.4), 2.5, Color(snow, 0.8))
	_eyes(Vector2(-w * 0.04, -h * 0.8), Vector2(w * 0.08, -h * 0.8), 3.5)

func _draw_solovey(k: float) -> void:
	var lk: Dictionary = stats.look
	var coat := _c(lk.body)
	var skin := _c(lk.belly)
	var gold := _c(lk.accent)
	var dark := _c(lk.hair)
	# legs in boots
	_limb(Vector2(-w * 0.12, -h * 0.32), Vector2(-w * 0.2, 0), 11.0, dark)
	_limb(Vector2(w * 0.12, -h * 0.32), Vector2(w * 0.22, 0), 11.0, dark)
	# the feathered cape: a wing behind him, flared in the wind-up
	var spread := 0.7 + 0.3 * k
	var cape := PackedVector2Array([Vector2(-w * 0.1, -h * 0.82), Vector2(-w * spread, -h * 0.66),
		Vector2(-w * (spread + 0.12), -h * 0.42), Vector2(-w * (spread - 0.02), -h * 0.38), Vector2(-w * (spread + 0.04), -h * 0.2),
		Vector2(-w * (spread - 0.16), -h * 0.26), Vector2(-w * (spread - 0.12), -h * 0.08), Vector2(-w * 0.32, -h * 0.2), Vector2(-w * 0.2, -h * 0.3)])
	_ink(cape, dark, 5.0)
	for i in 3:
		PaintFx.line(self, Vector2(-w * 0.2, -h * (0.7 - i * 0.12)), Vector2(-w * (0.65 + 0.2 * k), -h * (0.55 - i * 0.1)), Color(gold, 0.6), 2.0)
	# barrel chest, hunched
	_ink(PackedVector2Array([Vector2(-w * 0.3, -h * 0.3), Vector2(w * 0.32, -h * 0.3), Vector2(w * 0.38, -h * 0.62), Vector2(w * 0.1, -h * 0.8), Vector2(-w * 0.26, -h * 0.72)]), coat, 6.0)
	PaintFx.line(self, Vector2(-w * 0.28, -h * 0.4), Vector2(w * 0.34, -h * 0.4), gold, 4.0)
	# head with the bird-beak nose and a cap with a feather
	var hc := Vector2(w * 0.2, -h * 0.84)
	_ink(oval(hc, Vector2(w * 0.2, h * 0.1), 16), skin, 4.0)
	var beak := 1.0 + k * 0.5
	_ink(PackedVector2Array([hc + Vector2(w * 0.12, -4), hc + Vector2(w * 0.12 + 26.0 * beak, 4), hc + Vector2(w * 0.12, 10)]), gold, 3.5)
	_ink(PackedVector2Array([hc + Vector2(-w * 0.2, -h * 0.05), hc + Vector2(w * 0.18, -h * 0.07), hc + Vector2(0, -h * 0.16)]), coat, 4.0)
	_limb(hc + Vector2(0, -h * 0.14), hc + Vector2(-w * 0.35, -h * 0.3), 3.0, gold)
	# the flail (кистень): swung back over the shoulder in the wind-up
	var sh := Vector2(w * 0.3, -h * 0.6)
	var hand := sh + (Vector2(-w * 0.1, -h * 0.35) if k > 0.0 else Vector2(w * 0.3, h * 0.1))
	_limb(sh, hand, 9.0, coat)
	var ball := hand + Vector2(cos(anim * 3.0) * 26.0, 30.0 + sin(anim * 3.0) * 8.0) if k <= 0.0 else hand + Vector2(-30, -26)
	PaintFx.line(self, hand, ball, INK, 3.0)
	_ink(oval(ball, Vector2(11, 11), 12), Color("#5a5560"), 3.0)
	# whistle rings in the wind-up of the whistle
	if st == "cone_w" or st == "cone":
		for i in 3:
			PaintFx.arc(self, hc + Vector2(w * 0.4, 0), 14.0 + i * 12.0 + k * 10.0, -0.6, 0.6, 8, Color(gold, 0.8 - i * 0.2), 3.0)
	_eyes(hc + Vector2(-2, -4), hc + Vector2(w * 0.1, -4), 3.5)

func _draw_viy(k: float) -> void:
	var lk: Dictionary = stats.look
	var iron := _c(lk.body)
	var earth := _c(lk.belly)
	var rust := _c(lk.accent)
	var dark := _c(lk.hair)
	# squat stone body, legs like stumps
	_ink(PackedVector2Array([Vector2(-w * 0.45, 0), Vector2(w * 0.45, 0), Vector2(w * 0.38, -h * 0.55), Vector2(-w * 0.38, -h * 0.55)]), earth, 6.0)
	_ink(PackedVector2Array([Vector2(-w * 0.4, -h * 0.5), Vector2(w * 0.4, -h * 0.5), Vector2(w * 0.3, -h * 0.82), Vector2(-w * 0.3, -h * 0.82)]), iron, 6.0)
	# roots clinging to him
	for i in 4:
		var x := -w * 0.35 + i * w * 0.23
		PaintFx.line(self, Vector2(x, -h * 0.5), Vector2(x + sin(i * 2.0) * 8.0, -h * 0.05), dark, 4.0)
	# long iron arms to the ground; the fist raised in a slam wind-up
	for s: float in [-1.0, 1.0]:
		var sh := Vector2(s * w * 0.38, -h * 0.72)
		var fist := Vector2(s * w * 0.62, -10.0)
		if st == "zone_w":
			fist = Vector2(s * w * 0.5, -h * (0.7 + 0.3 * k))
		_limb(sh, fist, 14.0, iron)
		_ink(oval(fist, Vector2(16, 14), 12), iron, 4.0)
	# the head with the heavy lids hanging to the floor
	var hc := Vector2(0, -h * 0.86)
	_ink(oval(hc, Vector2(w * 0.3, h * 0.12), 18), iron, 5.0)
	var lift := 0.0
	if st == "beam_w":
		lift = k
	elif st == "beam":
		lift = 1.0
	var eye_open := lift > 0.6
	for s: float in [-1.0, 1.0]:
		var top := hc + Vector2(s * w * 0.13, -4.0)
		var bottom_y := lerpf(-10.0, hc.y - h * 0.05, lift)
		_ink(PackedVector2Array([top + Vector2(-16, 0), top + Vector2(16, 0), Vector2(top.x + 12.0, bottom_y), Vector2(top.x - 12.0, bottom_y)]), dark, 4.0)
		for j in 4:
			var yy := lerpf(top.y, bottom_y, float(j + 1) / 5.0)
			PaintFx.line(self, Vector2(top.x - 12, yy), Vector2(top.x + 12, yy), Color(rust, 0.5), 2.0)
	# the servants lifting the lids: two small imps on his shoulders
	if lift > 0.0:
		for s: float in [-1.0, 1.0]:
			var sp := hc + Vector2(s * w * 0.42, -h * 0.05 - lift * 20.0)
			_ink(oval(sp, Vector2(10, 13), 12), Color("#2a2228"), 3.0)
			PaintFx.circle(self, sp + Vector2(s * 3.0, -4.0), 2.0, Color("#ffb04a"))
			_limb(sp, hc + Vector2(s * w * 0.13, -6.0 - lift * 6.0), 3.0, Color("#2a2228"))
	if eye_open:
		var ec := Color(String(stats.rage_eye) if phase >= 2 else String(lk.eye))
		for s: float in [-1.0, 1.0]:
			PaintFx.circle(self, hc + Vector2(s * w * 0.13, 4.0), 10.0, INK)
			PaintFx.circle(self, hc + Vector2(s * w * 0.13, 4.0), 7.0, ec)
		eye_pts.assign([Vector2(-w * 0.13 * face, hc.y + 4.0), Vector2(w * 0.13 * face, hc.y + 4.0)])
		eye_size = 7.0
	else:
		# shut: only a dull glow under the lids
		eye_pts.assign([Vector2(0, hc.y + 6.0)])
		eye_size = 2.0

## Hazards, covers, the beam, the cone and the move previews, world space.
func _draw_fx() -> void:
	var g := ground()
	var th := GameSettings.threat()
	for c: Vector3 in covers:
		_slab(c, g)
	var k := wind_k01()
	_draw_late_fx(g, k)
	match st:
		"pull_w", "pull":
			_whirl_fx(g, k if st == "pull_w" else 1.0)
		"summon_w":
			if String(mv.get("look", "")) == "drowned":
				_puddles_fx(g, k)
		"cone_w", "cone":
			var m := mouth_at()
			var ln := float(mv.get("len", 600.0))
			var half := float(mv.get("half", 0.35))
			var pts := PackedVector2Array([m])
			for i in 9:
				var a := -half + 2.0 * half * float(i) / 8.0
				pts.append(m + Vector2(cos(a) * cone_dir, sin(a)) * ln)
			var col := threat_col(t) if st == "cone_w" else Color(1.0, 0.95, 0.8)
			PaintFx.colored_polygon(_fx, pts, Color(col, zone_fill(k) if st == "cone_w" else 0.45))
			var edge := pts.duplicate()
			edge.append(m)
			PaintFx.polyline(_fx, edge, INK, 6.0)
			PaintFx.polyline(_fx, edge, col, 3.0)
			if st == "cone":
				for i in 4:
					var ph := fmod(anim * 3.0 + i * 0.25, 1.0)
					var a0 := -half if cone_dir > 0 else PI - half
					PaintFx.arc(_fx, m, ln * ph, a0, a0 + 2.0 * half, 12, Color(1, 1, 1, 0.7 * (1.0 - ph)), 4.0)
		"dive_hang", "dive_up":
			var left := t if st == "dive_hang" else 1.0
			var sx := dive_x if st == "dive_hang" else position.x
			var r2 := float(mv.get("r", 120.0))
			_fx.draw_set_transform(Vector2(sx, g - 3.0), 0.0, Vector2(1.0, 0.25))
			PaintFx.circle(_fx, Vector2.ZERO, r2 + 5.0, Color(INK, 0.8))
			PaintFx.circle(_fx, Vector2.ZERO, r2, Color(threat_col(left), 0.6))
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"swap_w":
			for x: float in [swap_a, swap_b]:
				_fx.draw_set_transform(Vector2(x, g - 4.0), 0.0, Vector2(1.0, 0.3))
				PaintFx.arc(_fx, Vector2.ZERO, 60.0 + 10.0 * k, 0.0, TAU, 24, INK, 8.0)
				PaintFx.arc(_fx, Vector2.ZERO, 60.0 + 10.0 * k, 0.0, TAU, 24, threat_col(t), 4.0)
				_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var mid := (swap_a + swap_b) * 0.5
			PaintFx.line(_fx, Vector2(swap_a, g - 30.0), Vector2(mid, g - 70.0), Color(th, 0.8), 3.0)
			PaintFx.line(_fx, Vector2(mid, g - 70.0), Vector2(swap_b, g - 30.0), Color(th, 0.8), 3.0)
		"beam_w":
			# the lids creep up: a growing glow line toward the hero
			var o := eye_at()
			var p := hero()
			if p:
				var to := _hero_mid(p.position)
				PaintFx.line(_fx, o, o + (to - o).normalized() * 1800.0, Color(th, 0.12 + 0.3 * k), 2.0 + 6.0 * k)
	if beam_on:
		var o2 := eye_at()
		var end := o2 + Vector2(cos(beam_ang), sin(beam_ang)) * 2400.0
		var hw := float(mv.get("half_w", 26.0))
		if sin(beam_ang) > 0.05:
			end = o2 + Vector2(cos(beam_ang), sin(beam_ang)) * minf(2400.0, (g - o2.y) / sin(beam_ang))
		if not _draw_beam_art(o2, end, hw):
			PaintFx.line(_fx, o2, end, Color(INK, 0.85), hw * 2.0 + 8.0)
			PaintFx.line(_fx, o2, end, Color(1.0, 0.35, 0.15, 0.85), hw * 2.0)
			PaintFx.line(_fx, o2, end, Color(1.0, 0.95, 0.8), hw * 0.6)
	for hz: Dictionary in hazards:
		match String(hz.kind):
			"mzone":
				_zone_fx(hz, g)
			"mline":
				_line_fx(hz, g)
	if not dead:
		_drops_fx()

# ---------------- water moves (Водяной) ----------------

## Water of the water moves: deep, body, light, foam (art bible swamp water).
const WATER_DEEP: Color = Color("#1f4a5c")
const WATER_BODY: Color = Color("#3f86a3")
const WATER_LIGHT: Color = Color("#9fd8e6")
const WATER_FOAM: Color = Color("#eefaff")

## A flat ellipse on the floor (squash `sy`), filled.
func _floor_ellipse(c: Vector2, rx: float, sy: float, col: Color) -> void:
	_fx.draw_set_transform(c, 0.0, Vector2(1.0, sy))
	PaintFx.circle(_fx, Vector2.ZERO, rx, col)
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## A flat ring on the floor.
func _floor_ring(c: Vector2, rx: float, sy: float, col: Color, wdt: float, a0: float = 0.0, a1: float = TAU) -> void:
	_fx.draw_set_transform(c, 0.0, Vector2(1.0, sy))
	PaintFx.arc(_fx, Vector2.ZERO, rx, a0, a1, 32, col, wdt / maxf(sy, 0.2) * 0.5)
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Spout (zone look "spout"): the water boils in a spreading pool with rings and
## bubbles while it warns (threat rim on the pool, a thin threat column so the
## reach reads), then a geyser bursts up with a foam crown and falls back.
func _spout_fx(hz: Dictionary, g: float) -> void:
	var x := float(hz.x)
	var hw := float(hz.w) * 0.5
	var zt := float(hz.t)
	var warn := float(hz.warn)
	var act := float(hz.act)
	var hh := float(hz.h)
	var seed_k := fposmod(x * 0.013, 1.0)
	if zt < warn:
		var kk := clampf(zt / maxf(warn, 0.01), 0.0, 1.0)
		var th := threat_col(warn - zt)
		# the column the spout will fill: a faint threat wash with inked edges
		var top := g - hh
		_soft_wash(x, hw, top, g, th, 0.06 + 0.16 * kk)
		_soft_edges(x, hw, g - hh * (0.25 + 0.75 * kk), g, th, 0.6)
		# the boiling pool
		var pr := hw * (0.5 + 0.6 * kk)
		_floor_ellipse(Vector2(x, g - 2.0), pr + 6.0, 0.26, Color(INK, 0.75))
		_floor_ellipse(Vector2(x, g - 2.0), pr, 0.26, Color(WATER_DEEP, 0.95))
		_floor_ellipse(Vector2(x, g - 3.0), pr * 0.7, 0.22, Color(WATER_BODY, 0.9))
		_floor_ring(Vector2(x, g - 2.0), pr + 3.0, 0.26, th, 4.0)
		for i in 3:
			var ph := fmod(anim * 1.6 + i / 3.0 + seed_k, 1.0)
			_floor_ring(Vector2(x, g - 3.0), pr * (0.25 + 0.75 * ph), 0.24, Color(WATER_LIGHT, 0.8 * (1.0 - ph)), 3.0)
		# bubbles rising, faster and bigger toward the burst
		for i in 6:
			var ph2 := fmod(anim * (1.2 + kk * 2.0) + i * 0.17 + seed_k, 1.0)
			var bx := x + sin(i * 2.3 + seed_k * 6.0) * pr * 0.6
			var by := g - 4.0 - ph2 * (14.0 + 50.0 * kk)
			var br := 2.0 + 3.5 * kk * (1.0 - ph2)
			PaintFx.circle(_fx, Vector2(bx, by), br + 1.5, Color(INK, 0.6 * (1.0 - ph2)))
			PaintFx.circle(_fx, Vector2(bx, by), br, Color(WATER_FOAM, 0.85 * (1.0 - ph2)))
		return
	# The geyser: up fast, holds while it hits, sinks back after.
	var k2 := (zt - warn) / maxf(act, 0.01)
	var up := minf(k2 * 4.0, 1.0)
	var sink := clampf((zt - warn - act) / 0.25, 0.0, 1.0)
	# the painted column (Водяной's fx sheet): rises, plays while it hits, falls
	var col_row := BossFx.row(fx_id(), "water_column")
	if not col_row.is_empty():
		var cf := posmod(int(anim * 10.0), 3) if sink <= 0.0 else 3 + mini(int(sink * 3.0), 2)
		var ch := hh * 1.15 * maxf(up, 0.35)
		_floor_ellipse(Vector2(x, g - 2.0), hw * (0.9 + 0.3 * up), 0.24, Color(WATER_DEEP, 0.9 * (1.0 - sink)))
		BossFx.draw(_fx, fx_id(), "water_column", cf, Vector2(x, g + 8.0), ch, 0.0, false, BossFx.FOOT, Color(1, 1, 1, 1.0 - sink * 0.5))
		return
	var top2 := g - hh * up * (1.0 - sink)
	var cw := hw * (0.62 + 0.08 * sin(anim * 30.0))
	var n := 10
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n + 1:
		var f := float(i) / n
		var y := lerpf(g, top2, f)
		var wob := sin(anim * 18.0 + f * 9.0 + seed_k * 7.0) * 6.0 * f
		var wdt := cw * lerpf(1.15, 0.7, f)
		left.append(Vector2(x - wdt + wob, y))
		right.append(Vector2(x + wdt + wob, y))
	var col := PackedVector2Array()
	col.append_array(left)
	var rr := right.duplicate()
	rr.reverse()
	col.append_array(rr)
	var ink := col.duplicate()
	ink.append(col[0])
	PaintFx.colored_polygon(_fx, col, Color(WATER_BODY, 0.92 * (1.0 - sink * 0.6)))
	PaintFx.polyline(_fx, ink, Color(INK, 0.9 * (1.0 - sink)), 5.0)
	# light core and streaks
	var core := PackedVector2Array()
	for i in n + 1:
		var f2 := float(i) / n
		core.append(Vector2(x - cw * 0.25 + sin(anim * 22.0 + f2 * 8.0) * 4.0 * f2, lerpf(g, top2, f2)))
	PaintFx.polyline(_fx, core, Color(WATER_LIGHT, 0.9 * (1.0 - sink)), 7.0)
	for i in 3:
		var sx := x + (float(i) - 1.0) * cw * 0.55
		var ph3 := fmod(anim * 3.0 + i * 0.33, 1.0)
		PaintFx.line(_fx, Vector2(sx, lerpf(g, top2, ph3)), Vector2(sx, lerpf(g, top2, minf(ph3 + 0.25, 1.0))), Color(WATER_FOAM, 0.7 * (1.0 - sink)), 2.5)
	# foam crown
	if up > 0.2 and sink < 1.0:
		for i in 7:
			var a := -PI + PI * float(i) / 6.0
			var cr := (9.0 + 5.0 * sin(anim * 20.0 + i)) * (1.0 - sink)
			var cp := Vector2(x, top2) + Vector2(cos(a) * cw * 0.9, sin(a) * 16.0)
			PaintFx.circle(_fx, cp, cr + 2.5, Color(INK, 0.8))
			PaintFx.circle(_fx, cp, cr, WATER_FOAM)
	# the splash ring at the base
	_floor_ellipse(Vector2(x, g - 2.0), hw * (0.9 + 0.3 * up), 0.24, Color(WATER_DEEP, 0.9 * (1.0 - sink)))
	_floor_ring(Vector2(x, g - 2.0), hw * (1.0 + 0.5 * k2), 0.24, Color(WATER_FOAM, 0.9 * (1.0 - sink)), 4.0)

## Wave (line look "wave"): while it gathers, the water swells at its start
## with a threat arrow on the floor; then a curling wave runs, foam on its
## crest, spray behind, a wet trail on the floor.
func _wave_fx(hz: Dictionary, g: float) -> void:
	var x := float(hz.x)
	var hh := float(hz.h)
	var d := float(int(hz.dir))
	var ww := float(hz.w)
	if float(hz.wait) > 0.0:
		var th := threat_col(float(hz.wait))
		var kk := 1.0 - float(hz.wait) / maxf(float(hz.get("pre", 0.4)), 0.01)
		var sw := hh * 0.45 * kk
		var hump := PackedVector2Array([Vector2(x - ww * 1.2, g), Vector2(x - ww * 0.4, g - sw), Vector2(x + ww * 0.4, g - sw * 0.9), Vector2(x + ww * 1.2, g)])
		PaintFx.colored_polygon(_fx, hump, Color(WATER_BODY, 0.9))
		PaintFx.polyline(_fx, hump, INK, 4.0)
		var tip := x + d * (70.0 + 110.0 * kk)
		PaintFx.line(_fx, Vector2(x, g - 6.0), Vector2(tip, g - 6.0), Color(INK, 0.9), 8.0)
		PaintFx.line(_fx, Vector2(x, g - 6.0), Vector2(tip, g - 6.0), th, 4.0)
		PaintFx.colored_polygon(_fx, PackedVector2Array([Vector2(tip + d * 16.0, g - 6.0), Vector2(tip, g - 16.0), Vector2(tip, g + 4.0)]), th)
		return
	# wet trail
	PaintFx.line(_fx, Vector2(x - d * ww, g - 1.0), Vector2(x - d * (ww + 220.0), g - 1.0), Color(WATER_DEEP, 0.55), 5.0)
	var wob := sin(anim * 14.0) * 3.0
	var back := x - d * ww * 1.6
	var crest := Vector2(x + d * ww * 0.1, g - hh - wob)
	var lip := Vector2(x + d * ww * 0.75, g - hh * 0.62)
	var body := PackedVector2Array([Vector2(back, g), Vector2(x - d * ww * 0.8, g - hh * 0.55), crest,
		Vector2(x + d * ww * 0.55, g - hh * 0.95), lip, Vector2(x + d * ww * 0.5, g - hh * 0.4), Vector2(x + d * ww * 0.85, g)])
	if d < 0:
		body.reverse()
	PaintFx.colored_polygon(_fx, body, Color(WATER_BODY, 0.95))
	var ol := body.duplicate()
	ol.append(body[0])
	PaintFx.polyline(_fx, ol, INK, 5.0)
	# inner light band under the crest
	PaintFx.polyline(_fx, PackedVector2Array([Vector2(x - d * ww * 0.9, g - hh * 0.35), Vector2(x - d * ww * 0.2, g - hh * 0.7), Vector2(x + d * ww * 0.35, g - hh * 0.72)]),
		Color(WATER_LIGHT, 0.85), 5.0)
	# foam on the crest and the curl
	for i in 5:
		var f := float(i) / 4.0
		var fp := crest.lerp(lip, f) + Vector2(0, sin(anim * 16.0 + i) * 2.0)
		var fr := 6.0 - f * 2.0
		PaintFx.circle(_fx, fp, fr + 2.0, Color(INK, 0.85))
		PaintFx.circle(_fx, fp, fr, WATER_FOAM)

## Whirlpool (pull): an ink-edged pool on the floor with spiral arms turning
## in; the reach ring in the threat colour (white in the last blink).
func _whirl_fx(g: float, kk: float) -> void:
	var r := float(mv.get("r", 120.0))
	var c := Vector2(position.x, g - 3.0)
	var sy := 0.3
	var rr := r * (0.55 + 0.45 * kk)
	_floor_ellipse(c, rr * 1.45 + 6.0, sy, Color(INK, 0.7 * kk))
	_floor_ellipse(c, rr * 1.45, sy, Color(WATER_DEEP, 0.9 * kk))
	_floor_ellipse(c, rr * 0.9, sy, Color(WATER_BODY, 0.8 * kk))
	_floor_ellipse(c, rr * 0.35, sy, Color(INK, 0.85 * kk))
	var spin := anim * (3.0 + 3.0 * kk)
	var wr := BossFx.row(fx_id(), "whirl")
	if not wr.is_empty():
		BossFx.draw(_fx, fx_id(), "whirl", BossFx.frame_loop(wr, "loop", anim, 10.0), c + Vector2(0, 10.0), rr * 2.2, 0.0, false,
			BossFx.FOOT, Color(1, 1, 1, kk))
		_floor_ring(c, r, sy, threat_col(t), 5.0)
		return
	for arm in 4:
		var pts := PackedVector2Array()
		for i in 13:
			var f := float(i) / 12.0
			var a := spin + arm * TAU / 4.0 + f * 3.2
			var rad := rr * 1.4 * (1.0 - f * 0.85)
			pts.append(c + Vector2(cos(a) * rad, sin(a) * rad * sy))
		PaintFx.polyline(_fx, pts, Color(INK, 0.8 * kk), 5.0)
		PaintFx.polyline(_fx, pts, Color(WATER_FOAM if arm % 2 == 0 else WATER_LIGHT, 0.9 * kk), 2.5)
	# white in the last blink before the wind-up ends and before the grab lands
	_floor_ring(c, r, sy, threat_col(t), 5.0)

## Drowners (summon look "drowned"): pools open where they will rise, bubbling,
## with a hand-shaped ripple; the splash comes when they climb out.
func _puddles_fx(g: float, kk: float) -> void:
	var kinds: Array = mv.get("kinds", [])
	var room := maxi(int(mv.get("cap", 3)) - minions.filter(func(m: Variant) -> bool: return is_instance_valid(m) and not (m as Enemy).dead).size(), 0)
	for j in mini(kinds.size(), room):
		var sd := -1.0 if j % 2 == 0 else 1.0
		var px := _clamp_x(position.x + sd * float(mv.get("dx", 180.0)) * float(1 + (j >> 1)))
		var c := Vector2(px, g - 2.0)
		var pr := 34.0 * (0.3 + 0.7 * kk)
		_floor_ellipse(c, pr + 5.0, 0.28, Color(INK, 0.7))
		_floor_ellipse(c, pr, 0.28, Color(WATER_DEEP, 0.95))
		for i in 2:
			var ph := fmod(anim * 1.4 + i * 0.5 + j * 0.3, 1.0)
			_floor_ring(c, pr * (0.3 + 0.9 * ph), 0.26, Color(WATER_LIGHT, 0.8 * (1.0 - ph)), 3.0)
		if kk > 0.5:
			# fingers break the surface
			for f in 3:
				var fx := px + (f - 1) * 7.0
				var fh := (kk - 0.5) * 2.0 * (10.0 + f % 2 * 5.0)
				PaintFx.line(_fx, Vector2(fx, g - 3.0), Vector2(fx + sd * 2.0, g - 3.0 - fh), INK, 5.0)
				PaintFx.line(_fx, Vector2(fx, g - 3.0), Vector2(fx + sd * 2.0, g - 3.0 - fh), Color("#7d9a86"), 2.5)

## Water drops and floor streaks.
func _drops_fx() -> void:
	for d: Dictionary in drops:
		var a := clampf(float(d.life) / maxf(float(d.max), 0.01), 0.0, 1.0)
		var p := d.p as Vector2
		var rr := float(d.r)
		if bool(d.get("streak", false)):
			var v := d.v as Vector2
			PaintFx.line(_fx, p, p - v.normalized() * 22.0, Color(WATER_FOAM, 0.8 * a), rr)
			continue
		PaintFx.circle(_fx, p, rr + 1.5, Color(INK, 0.7 * a))
		PaintFx.circle(_fx, p, rr, Color(WATER_LIGHT, 0.95 * a))

## A grave slab Вий's servants raised: cover from the gaze.
## The painted gaze (Вий's fx sheet): one beam frame stretched from the eye to
## `end`, hw half-width. False when there is no art.
func _draw_beam_art(o: Vector2, end: Vector2, hw: float) -> bool:
	var br := BossFx.row(fx_id(), "gaze")
	var tex := BossFx.texture(br)
	if tex == null:
		return false
	var cell: Array = br.get("cell", [1, 1])
	var cw := float(cell[0])
	var ch := float(cell[1])
	var f := BossFx.frame_loop(br, "loop", anim, 12.0)
	_fx.draw_set_transform(o, (end - o).angle(), Vector2(o.distance_to(end) / cw, hw * 2.6 / ch))
	_fx.draw_texture_rect_region(tex, Rect2(0.0, -ch * 0.5, cw, ch), Rect2(cw * f, 0.0, cw, ch))
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

func _slab(c: Vector3, g: float) -> void:
	# the painted grave slab (Вий's fx sheet); cracked while the gaze burns on it
	var fr := 0
	if beam_on and absf(c.x - eye_at().x) > 1.0:
		fr = 1 + posmod(int(anim * 6.0), 2)
	# Visual audit 2026-12-02 (RM-44): the hero hiding behind a slab shows
	# through it instead of vanishing (only the sword stuck out).
	var mod := Color.WHITE
	var p := hero()
	if p and absf(p.position.x - c.x) < c.y * 0.5 + Player.W * 0.5 and p.position.y > g - c.z:
		mod.a = 0.55
	if BossFx.draw(_fx, fx_id(), "grave_slab", fr, Vector2(c.x, g + 10.0), c.z * 1.3, 0.0, false, BossFx.FOOT, mod):
		return
	var hw := c.y * 0.5
	var pts := PackedVector2Array([Vector2(c.x - hw, g), Vector2(c.x - hw, g - c.z + 12.0), Vector2(c.x - hw * 0.6, g - c.z),
		Vector2(c.x + hw * 0.6, g - c.z), Vector2(c.x + hw, g - c.z + 12.0), Vector2(c.x + hw, g)])
	PaintFx.colored_polygon(_fx, pts, Color("#4b4a55"))
	var closed := pts.duplicate()
	closed.append(pts[0])
	PaintFx.polyline(_fx, closed, INK, 5.0)
	PaintFx.line(_fx, Vector2(c.x, g - c.z + 16.0), Vector2(c.x, g - c.z + 50.0), INK, 4.0)
	PaintFx.line(_fx, Vector2(c.x - 12.0, g - c.z + 28.0), Vector2(c.x + 12.0, g - c.z + 28.0), INK, 4.0)

func _zone_fx(hz: Dictionary, g: float) -> void:
	var x := float(hz.x)
	var hw := float(hz.w) * 0.5
	var zt := float(hz.t)
	var warn := float(hz.warn)
	if zt < 0.0:
		return
	var look := String(hz.look)
	if look == "spout":
		_spout_fx(hz, g)
		return
	if zt < warn:
		var kk := zt / maxf(warn, 0.01)
		var th := threat_col(warn - zt)
		var top := g - float(hz.h)
		_soft_wash(x, hw, top, g, th, zone_fill(kk))
		# Soft glowing edges instead of hard ruled lines (boss-attack-style.md
		# rules 4 and 6): the zone reads as light rising from the ground.
		_soft_edges(x, hw, top + 30.0, g, th, 0.75)
		var dot := Atmosphere.dot()
		var gr := hw * (0.6 + 0.5 * kk)
		_fx.draw_texture_rect(dot, Rect2(x - gr * 1.3, g - gr * 0.42, gr * 2.6, gr * 0.84), false, Color(0.05, 0.0, 0.0, 0.5))
		_fx.draw_texture_rect(dot, Rect2(x - gr, g - gr * 0.3, gr * 2.0, gr * 0.6), false, Color(th, 0.9))
		_fx.draw_set_transform(Vector2(x, g - 2.0), 0.0, Vector2(1.0, 0.28))
		PaintFx.arc(_fx, Vector2.ZERO, hw, 0.0, TAU, 40, Color(th, 0.8), 3.0, true)
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# motes rising through the zone
		for i in 6:
			var mk := fposmod(anim * 0.9 + float(i) * 0.37, 1.0)
			var mx := x + (fposmod(float(i) * 0.618, 1.0) - 0.5) * hw * 1.6
			PaintFx.circle(_fx, Vector2(mx, g - mk * float(hz.h)), 3.0 * (1.0 - mk) + 1.0, Color(th.lightened(0.4), 0.8 * (1.0 - mk)))
		if look == "tree":
			_decoy(x, g, kk, false)
		return
	var k2 := clampf((zt - warn) / maxf(float(hz.act), 0.01), 0.0, 1.0)
	var rise := minf(k2 * 3.0, 1.0) * float(hz.h)
	match look:
		"spout":
			var pts := PackedVector2Array([Vector2(x - hw * 0.7, g), Vector2(x - hw * 0.45, g - rise), Vector2(x, g - rise - 20.0),
				Vector2(x + hw * 0.45, g - rise), Vector2(x + hw * 0.7, g)])
			PaintFx.colored_polygon(_fx, pts, Color(0.45, 0.72, 0.78, 0.9))
			var cl := pts.duplicate()
			cl.append(pts[0])
			PaintFx.polyline(_fx, cl, INK, 5.0)
			PaintFx.line(_fx, Vector2(x - hw * 0.15, g), Vector2(x - hw * 0.1, g - rise * 0.9), Color(0.85, 0.97, 1.0), 4.0)
		"slam" when BossFx.has(fx_id(), "fist_quake"):
			BossFx.draw(_fx, fx_id(), "fist_quake", BossFx.frame_k(BossFx.row(fx_id(), "fist_quake"), "", k2),
				Vector2(x, g + 10.0), hw * 2.0 * 255.0 / 339.0 * 1.2)
		"spike", "roots", "slam", "earth":
			var col := Color("#b8dcff") if look == "spike" else (Color("#5a4630") if look == "roots" else Color("#6a6470"))
			var n := 3 if look != "slam" else 1
			for i in n:
				var sx := x + (float(i) - float(n - 1) / 2.0) * hw * 0.6
				var sw := hw * (0.35 if n > 1 else 0.9)
				var sh := rise * (1.0 if i == 1 or n == 1 else 0.75)
				var pts2 := PackedVector2Array([Vector2(sx - sw, g), Vector2(sx, g - sh), Vector2(sx + sw, g)])
				if look == "slam":
					pts2 = PackedVector2Array([Vector2(sx - sw, g), Vector2(sx - sw * 0.6, g - sh * 0.5), Vector2(sx + sw * 0.6, g - sh * 0.5), Vector2(sx + sw, g)])
				PaintFx.colored_polygon(_fx, pts2, col)
				var cl2 := pts2.duplicate()
				cl2.append(pts2[0])
				PaintFx.polyline(_fx, cl2, INK, 5.0)
		"tree":
			_decoy(x, g, 1.0, true)

## A threat column's wash: brightest low in its middle, fading up and to its
## sides, so it reads as light rising off the floor and not as a pane.
func _soft_wash(x: float, hw: float, top: float, g: float, th: Color, a: float) -> void:
	PaintFx.pillar(_fx, x, hw, top, g, Color(th, a))

## Soft glowing side edges of a threat column from `top` to the floor `g`
## (boss-attack-style.md rules 4 and 6: light, not ruled lines).
func _soft_edges(x: float, hw: float, top: float, g: float, th: Color, a: float) -> void:
	for sd: float in [-1.0, 1.0]:
		PaintFx.pillar(_fx, x + sd * hw, 7.0, top + (g - top) * 0.35, g, Color(th, a * 0.8))

## A tree decoy (Леший): his own drawn double, dark as bark, with his eyes
## glowing; it lunges (attack frames) when it strikes. Falls back to a drawn
## pine while the sheet set is missing.
func _decoy(x: float, g: float, kk: float, strike: bool) -> void:
	var ec := Color(String((stats.get("look", {}) as Dictionary).get("eye", "#e6ff8a")))
	var dot := Atmosphere.dot()
	var face_to := 1 if hero_pos().x >= x else -1
	if _sheets:
		var a := "attack1" if strike and _sheets.has(mb_id, "attack1") else "idle"
		var mod := Color(0.32, 0.4, 0.3, 0.55 + 0.4 * kk)
		_fx.draw_texture_rect(dot, Rect2(x - 70.0, g - 24.0, 140.0, 40.0), false, Color(0.0, 0.0, 0.0, 0.45 * kk))
		if _sheets.draw(_fx, mb_id, a, anim + x * 0.01, Vector2(x, g), face_to, 1.0, mod):
			var hy := g - h * 0.86
			_fx.draw_texture_rect(dot, Rect2(x - 30.0, hy - 20.0, 60.0, 40.0), false, Color(ec, 0.35 + 0.5 * kk))
			return
	var trunk := Color("#3a3f2e")
	var hh := 150.0
	var pts := PackedVector2Array([Vector2(x - 18, g), Vector2(x + 18, g), Vector2(x + 8, g - hh), Vector2(x - 8, g - hh)])
	PaintFx.colored_polygon(_fx, pts, trunk)
	var cl := pts.duplicate()
	cl.append(pts[0])
	PaintFx.polyline(_fx, cl, INK, 5.0)
	var sw := (1.0 if strike else 0.15 * sin(anim * 4.0)) * 0.9
	for s: float in [-1.0, 1.0]:
		var b := Vector2(x, g - hh * 0.7)
		var tip := b + Vector2(s * 70.0, -40.0 + sw * 50.0)
		PaintFx.line(_fx, b, tip, INK, 10.0)
		PaintFx.line(_fx, b, tip, trunk, 5.0)
	PaintFx.circle(_fx, Vector2(x - 6, g - hh * 0.8), 3.5, Color(ec, 0.4 + 0.6 * kk))
	PaintFx.circle(_fx, Vector2(x + 6, g - hh * 0.8), 3.5, Color(ec, 0.4 + 0.6 * kk))

func _line_fx(hz: Dictionary, g: float) -> void:
	var x := float(hz.x)
	var hh := float(hz.h)
	var d := int(hz.dir)
	var look := String(hz.look)
	if look == "wave":
		_wave_fx(hz, g)
		return
	if float(hz.wait) > 0.0:
		var th := threat_col(float(hz.wait))
		var kk := 1.0 - float(hz.wait) / maxf(float(hz.get("pre", 0.4)), 0.01)
		PaintFx.circle(_fx, Vector2(x, g - 8.0), 13.0, Color(INK, 0.9))
		PaintFx.circle(_fx, Vector2(x, g - 8.0), 10.0, th)
		PaintFx.line(_fx, Vector2(x, g - 8.0), Vector2(x + d * (60.0 + 80.0 * kk), g - 8.0), Color(INK, 0.9), 7.0)
		PaintFx.line(_fx, Vector2(x, g - 8.0), Vector2(x + d * (60.0 + 80.0 * kk), g - 8.0), th, 3.0)
		return
	var col := Color(0.35, 0.6, 0.55, 0.95)
	if look == "ring":
		_ring_fx(x, g, hh, d)
		return
	match look:
		"roots":
			col = Color("#5a4630")
		"frost":
			col = Color("#cfe4ff")
		"earth":
			col = Color("#6a6470")
	var ww := float(hz.w)
	var pts := PackedVector2Array([Vector2(x - ww * d, g), Vector2(x - ww * 0.2 * d, g - hh), Vector2(x + ww * 0.3 * d, g - hh * 0.7), Vector2(x + ww * 0.7 * d, g)])
	if d < 0:
		pts.reverse()
	PaintFx.colored_polygon(_fx, pts, col)
	var cl := pts.duplicate()
	cl.append(pts[0])
	PaintFx.polyline(_fx, cl, INK, 5.0)
	# the furrow it leaves
	PaintFx.line(_fx, Vector2(x - ww * d, g - 2.0), Vector2(x - (ww + 90.0) * d, g - 2.0), Color(col, 0.5), 4.0)

## The screen BossBar (UX-5): the name, the nickname to its right (a mini
## boss has no folk weakness), its own bar colours.
func bar_info() -> Dictionary:
	var d := super()
	d.name = Loc.t(title)
	d.colour = Color("#c8503e") if phase >= 2 else Color("#d8a34a")
	d.art = "mini"
	if String(d.weak) == "":
		d.weak = Loc.t(String(stats.get("nick", "")))
		d.weak_colour = Color("#e8dcb8")
	return d

## The bubble points over the head (and the flight height of a flyer).
func bubble_anchor() -> Vector2:
	return position + Vector2(0, -h - 20.0 - float(stats.get("flies_h", 0.0)))

## The bar, name and line are the screen BossBar (UX-5).
func _draw_ui() -> void:
	pass

# ---------------- Витки Нави (design/gdd/navi-turns.md §3.7, F7) ----------------
# On a виток a Хозяин места takes hp ×(1 + hp_per_level·N) and damage
# ×(1 + dmg_per_level·N) INSTEAD of the plain step (boss_hp / enemy_dmg), and
# from its move_from виток one new move (navi.json mini_bosses.<id>.move):
#   Водяной «Омут» (4)          — a ring of bubbles round the hero pulls him to its
#                                 centre and bites every tick; walk out, or jump;
#   Леший «Кружение» (6)        — a ring of root columns round the hero, one gap;
#   Метелица «Белая мгла» (9)   — white haze closes the light, an ice path runs at him;
#   Соловей «Пересвист» (13)    — two low whistle rings roll along the floor: jump both;
#   Вий «Поднимите веки» (16)   — the light goes out while the lids rise; whoever
#                                 stands open on the ground when they open burns.
# Trophies and seals are never scaled. At виток 0 nothing here changes anything.

## Seconds the hero's light stays capped by a виток move, and the cap (px).
var navi_dark_t: float = 0.0
var navi_dark_cap: float = 0.0
## Seconds of the white haze of «Белая мгла» left (drawn round the hero).
var navi_haze_t: float = 0.0
## «Омут»: the whirl's centre x and the time to its next bite.
var omut_x: float = 0.0
var omut_tick: float = 0.0
## «Поднимите веки»: whether the gaze already burned the hero.
var veki_hit: bool = false

## F7 hp: the виток step of a mini-boss replaces the plain boss step.
func setup() -> void:
	super()
	if Navi.level > 0:
		max_hp *= NaviLateLaws.mini_fix(mb_id, "hp", Navi.level, Navi.table())
		hp = max_hp

## F7 damage: the виток step of a mini-boss replaces the plain enemy_dmg step.
func dmg_mult() -> float:
	var m := super()
	if Navi.level > 0:
		m *= NaviLateLaws.mini_fix(mb_id, "dmg", Navi.level, Navi.table())
	return m

## Adds the виток's new move (mini_move) to the moves and to every phase.
func _navi_add_move() -> void:
	var nm := NaviLateLaws.mini_move(mb_id, Navi.level, Navi.table())
	if nm.is_empty():
		return
	var id := String(nm.get("id", ""))
	nm["kind"] = "navi"
	var moves: Dictionary = (stats.get("moves", {}) as Dictionary).duplicate()
	moves[id] = nm
	stats["moves"] = moves
	stats["phases"] = NaviLateLaws.phases_with(stats.get("phases", []), id)

## Wind-up start of a виток move: the dark of Вий falls at once.
func _navi_wind_start(_hp_pos: Vector2) -> void:
	match String(mv.get("id", "")):
		"viy_n_veki":
			veki_hit = false
			navi_dark_t = wind_total + float(mv.get("dark", 2.0))
			navi_dark_cap = float(mv.get("cap", 90.0))
		"vod_n_omut":
			omut_x = _hero_x()

func _hero_x() -> float:
	var p := hero()
	return p.position.x if p else position.x

## The wind-up of a виток move ended: the move lands.
func _navi_fire(hp_pos: Vector2) -> void:
	var g := ground()
	match String(mv.get("id", "")):
		"vod_n_omut":
			omut_x = _clamp_x(hp_pos.x)
			omut_tick = float(mv.get("tick", 0.5))
			st = "navi_act"
			t = float(mv.get("time", 2.5))
			if world:
				world.add_shake(6.0)
		"lesh_n_krug":
			var n := int(mv.get("ring_n", 8))
			var gap := rng.randi_range(0, n - 1) if rng else n / 2
			for x in NaviLateLaws.ring_xs(hp_pos.x, n, float(mv.get("w", 100.0)), gap):
				hazards.append({ "kind": "mzone", "x": _clamp_x(x), "t": 0.0, "warn": float(mv.get("warn", 0.8)),
					"act": float(mv.get("act", 0.4)), "w": float(mv.get("w", 100.0)), "h": float(mv.get("h", 180.0)),
					"look": "roots", "dmgk": float(mv.get("dmg", 1.0)), "hit": false })
			_rest(0.0)
		"met_n_mgla":
			navi_haze_t = float(mv.get("haze", 3.0))
			navi_dark_t = navi_haze_t
			navi_dark_cap = float(mv.get("cap", 170.0))
			var xs := NaviLateLaws.path_xs(position.x, hp_pos.x, int(mv.get("path_n", 6)), float(mv.get("path_gap", 140.0)))
			for i in xs.size():
				hazards.append({ "kind": "mzone", "x": _clamp_x(xs[i]), "t": -float(mv.get("step", 0.12)) * i, "warn": float(mv.get("path_warn", 0.7)),
					"act": float(mv.get("act", 0.4)), "w": float(mv.get("w", 90.0)), "h": float(mv.get("h", 130.0)),
					"look": "spike", "dmgk": float(mv.get("dmg", 0.9)), "hit": false })
			if world:
				world.add_flash(0.12)
			_rest(0.0)
		"sol_n_peresvist":
			var d := 1 if hp_pos.x >= position.x else -1
			for i in int(mv.get("rings", 2)):
				var wait := 0.15 + float(mv.get("ring_gap", 0.5)) * i
				hazards.append({ "kind": "mline", "x": position.x + d * w * 0.5, "dir": d, "t": float(mv.get("life", 3.0)),
					"wait": wait, "pre": wait, "v": float(mv.get("ring_speed", 520.0)), "w": float(mv.get("w", 40.0)),
					"h": float(mv.get("ring_h", 40.0)), "look": "ring", "dmgk": float(mv.get("dmg", 1.0)), "hit": false })
			if world:
				world.add_shake(4.0)
			_rest(0.0)
		"viy_n_veki":
			var p := hero()
			var air: bool = hp_pos.y < g - 12.0  # feet off the floor: in the air
			var covered := behind_cover(eye_at().x, hp_pos, Player.H, covers, g)
			if NaviLateLaws.veki_hits(air, covered) and _hero_open():
				veki_hit = true
				hurt_hero(stat("dmg") * float(mv.get("dmg", 1.6)), Hit.Kind.PROJECTILE)
			st = "navi_act"
			t = float(mv.get("gaze_time", 1.5))
			if world:
				world.add_shake(8.0)
				world.add_flash(0.2)
		_:
			_rest(0.0)

## The active part of «Омут» (the pull and the bites) and of the open eyes.
func _tick_navi_mb(dt: float, hp_pos: Vector2) -> void:
	match String(mv.get("id", "")):
		"vod_n_omut":
			var p := hero()
			if p and not p.dead:
				var air: bool = p.position.y < ground() - 12.0
				p.position.x += NaviLateLaws.omut_pull(p.position.x, omut_x, air, mv, dt)
			omut_tick -= dt
			if omut_tick <= 0.0:
				omut_tick = float(mv.get("tick", 0.5))
				if absf(hp_pos.x - omut_x) <= float(mv.get("r", 220.0)) and absf(hp_pos.y - ground()) < 140.0 and _hero_open():
					hurt_hero(stat("dmg") * float(mv.get("dmg", 0.6)), Hit.Kind.STRIKE)
	if t <= 0.0:
		_rest(0.0)

## Previews and actives of the виток moves (world space, on _fx).
func _draw_late_fx(g: float, k: float) -> void:
	if navi_haze_t > 0.0:
		var p := hero()
		if p:
			var c := p.position - Vector2(0, Player.H * 0.5)
			var a := clampf(navi_haze_t, 0.0, 1.0)
			for i in 7:
				PaintFx.arc(_fx, c, 300.0 + i * 110.0, 0.0, TAU, 64, Color(0.93, 0.96, 1.0, (0.12 + 0.07 * i) * a), 130.0)
	var id := String(mv.get("id", ""))
	if st == "navi_w" or st == "navi_act":
		match id:
			"vod_n_omut":
				var cx := _hero_x() if st == "navi_w" else omut_x
				var r := float(mv.get("r", 220.0))
				_fx.draw_set_transform(Vector2(cx, g - 6.0), 0.0, Vector2(1.0, 0.22))
				var kk := k if st == "navi_w" else 1.0
				for i in 3:
					var rr := r * (1.0 - i * 0.28) * (1.0 + 0.05 * sin(anim * 7.0 + i))
					PaintFx.arc(_fx, Vector2.ZERO, rr, -anim * 2.5 + i, -anim * 2.5 + i + 5.0, 32, INK, 9.0)
					PaintFx.arc(_fx, Vector2.ZERO, rr, -anim * 2.5 + i, -anim * 2.5 + i + 5.0, 32, Color(0.55, 0.9, 0.85, 0.9 * kk + 0.1), 4.0)
				PaintFx.circle(_fx, Vector2.ZERO, r, Color(threat_col(t if st == "navi_w" else 1.0), zone_fill(kk) * 0.8))
				_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				# bubbles rising round the edge
				for i in 10:
					var ang := TAU * float(i) / 10.0 + anim
					var ph := fmod(anim * 1.3 + i * 0.31, 1.0)
					var bp := Vector2(cx + cos(ang) * r, g - 8.0 - ph * 60.0)
					PaintFx.circle(_fx, bp, 7.0 - 4.0 * ph, INK)
					PaintFx.circle(_fx, bp, 4.5 - 3.0 * ph, Color(0.75, 0.97, 1.0, 1.0 - ph))
			"sol_n_peresvist":
				if st == "navi_w":
					var m := position + Vector2(face * w * 0.45, -h * 0.68)
					for i in int(mv.get("rings", 2)):
						var rr2 := 16.0 + 10.0 * i + 8.0 * k
						PaintFx.arc(_fx, m + Vector2(face * 22.0 * i, 0), rr2, 0.0, TAU, 20, INK, 7.0)
						PaintFx.arc(_fx, m + Vector2(face * 22.0 * i, 0), rr2, 0.0, TAU, 20, Color(threat_col(t), 0.95), 3.5)
			"viy_n_veki":
				var e := eye_at()
				if st == "navi_w":
					# servants haul the lids: two slits widen, ropes go taut
					var open := k
					for s2 in [-1.0, 1.0]:
						var ep := e + Vector2(s2 * 26.0, 0)
						_fx.draw_set_transform(ep, 0.0, Vector2(1.0, maxf(open, 0.08)))
						PaintFx.circle(_fx, Vector2.ZERO, 18.0, INK)
						PaintFx.circle(_fx, Vector2.ZERO, 13.0, Color(1.0, 0.4, 0.15, 0.4 + 0.6 * open))
						_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
						PaintFx.line(_fx, ep + Vector2(0, -18), ep + Vector2(s2 * 60.0, -h * 0.5), INK, 4.0)
				else:
					# the eyes are open: the gaze floods the floor
					for s2 in [-1.0, 1.0]:
						var ep2 := e + Vector2(s2 * 26.0, 0)
						PaintFx.circle(_fx, ep2, 24.0, INK)
						PaintFx.circle(_fx, ep2, 19.0, Color(1.0, 0.55, 0.2))
						PaintFx.circle(_fx, ep2, 8.0, Color(1.0, 0.95, 0.8))
					for i in 9:
						var ang2 := PI * 0.08 + PI * 0.84 * float(i) / 8.0
						var to := e + Vector2(cos(ang2), sin(ang2)) * 2200.0
						PaintFx.line(_fx, e, to, Color(1.0, 0.45, 0.15, 0.22), 26.0)

## A whistle ring of «Пересвист» rolling along the floor (low: jump it).
func _ring_fx(x: float, g: float, hh: float, d: int) -> void:
	var c := Vector2(x, g - hh * 0.5)
	_fx.draw_set_transform(c, 0.0, Vector2(0.45, 1.0))
	PaintFx.arc(_fx, Vector2.ZERO, hh * 0.55, 0.0, TAU, 24, INK, 9.0)
	PaintFx.arc(_fx, Vector2.ZERO, hh * 0.55, 0.0, TAU, 24, Color(0.95, 0.9, 0.6), 4.5)
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in 3:
		var tx := x - d * (20.0 + i * 18.0)
		PaintFx.line(_fx, Vector2(tx, g - hh * 0.8), Vector2(tx, g - hh * 0.2), Color(0.95, 0.9, 0.6, 0.6 - i * 0.18), 3.0)
