## Boss finisher (assets/data/finishers.json, design/narrative/boss-finishers.md).
## At 0 hp a lair boss kneels and this node waits next to it: «[E] Добить» shows
## once the hero is within `reach`; interact (or a scripted hero, on its own)
## starts a short scene on real time. The hero is held still (scripted, no
## input, invulnerable), letterbox bars slide in, the finisher's title shows,
## and the boss row's beats fire: the folk weapon of the boss's weakness
## appears (prop), the blow lands (strike: hero swing, hitstop, shake, flash),
## the boss comes apart in its own style (burst), then the bars leave, the
## boss's defeat line shows and control comes back. While it waits or plays,
## RunDirector does not count the lair as cleared (busy()).
## Styles: moonstone (Кикимора, куриный бог), stake (Лихо, калёный кол в око),
## effigy (Морена, сожжённое чучело и весна), heads (Горыныч, три головы,
## прижжённые шеи), needle (Кощей, игла из яйца). Art: assets/art/fx/finishers/,
## shapes drawn in code when a file is missing.
class_name BossFinisher
extends Node2D

## Emitted once the scene ended and control is back with the player.
signal finished(boss: LairBoss)

## Group of live finishers (busy()).
const GROUP: StringName = &"boss_finisher"
## Data file of the finishers.
const TABLE: String = "finishers"

## The kneeling boss.
var boss: LairBoss
## The boss's row merged over "defaults" (row_for()).
var row: Dictionary = {}
## "wait" (kneeling, prompt), "play" (scene), "done".
var state: String = "wait"
## Scene clock, real seconds since the press.
var t: float = 0.0
## Seconds spent waiting (a scripted hero starts after auto_wait on its own).
var wait_t: float = 0.0
## True while the hero is within reach (the prompt shows).
var near: bool = false
## Death sheet progress the boss shows (kneel_k, then up to 1 in the burst).
var death_k: float = 0.42
## Alpha of the boss body (1 -> 0 over the burst).
var boss_alpha: float = 1.0
## Beats already fired (id -> true).
var fired: Dictionary = {}
## Live particles: {p, v, life, max, col, r, g, kind, rot, spin}.
var parts: Array[Dictionary] = []
## Defeat line shown at the end (the boss's own, picked at the start).
var defeat_line: String = ""

var _world: World
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _layer: CanvasLayer
var _screen: Node2D
var _tex: Dictionary = {}
var _saved: Dictionary = {}
var _swing: int = 0
var _anim: float = 0.0
## Heads already cut (Горыныч): their flight {p, v, rot}.
var _heads: Array[Dictionary] = []
## Sprouts grown (Морена): {x, k, s}.
var _sprouts: Array[Dictionary] = []
var _hero_from: float = 0.0
var _boss_pos: Vector2 = Vector2.ZERO
var _zoom0: Vector2 = Vector2.ONE
var _scene_prev: Node
## Real seconds since the last blow (the screen impact frame).
var _impact_t: float = 99.0

# ---------------- pure rules (tests/unit/enemies/boss_finisher_test.gd) ----------------

## The finisher row of boss `id`: "defaults" with the boss's own row over it.
## A boss without a row gets the defaults and style "generic". Pure on `tbl`.
static func row_for(tbl: Dictionary, id: String) -> Dictionary:
	var out: Dictionary = (tbl.get("defaults", {}) as Dictionary).duplicate(true)
	var own: Variant = tbl.get(id, null)
	if own is Dictionary:
		out.merge((own as Dictionary).duplicate(true), true)
	else:
		out["style"] = "generic"
		out["title"] = "Добивание"
		out["beats"] = { "strike": 1.2, "burst": 1.4, "end": 3.6 }
	out["id"] = id
	return out

## Beat ids whose time lies in (before, after], earliest first. Pure.
static func beats_crossed(beats: Dictionary, before: float, after: float) -> Array[String]:
	var hit: Array = []
	for k: String in beats:
		var bt := float(beats[k])
		if bt > before and bt <= after:
			hit.append([bt, k])
	hit.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array[String] = []
	for h: Array in hit:
		out.append(String(h[1]))
	return out

## Letterbox share 0..1 at scene time `t`: in over bars_in, out over bars_in after `end`. Pure.
static func bar_k(t: float, bars_in: float, end: float) -> float:
	var d := maxf(bars_in, 0.01)
	if t < end:
		return clampf(t / d, 0.0, 1.0)
	return clampf(1.0 - (t - end) / d, 0.0, 1.0)

## Death sheet progress at `t`: kneel_k until the burst, then up to 1 over
## `fade` s. Pure.
static func death_progress(t: float, burst: float, fade: float, kneel_k: float) -> float:
	if t <= burst:
		return kneel_k
	return lerpf(kneel_k, 1.0, clampf((t - burst) / maxf(fade, 0.01), 0.0, 1.0))

## Body alpha at `t`: 1 until the burst, 0 after `fade` s. Pure.
static func body_alpha(t: float, burst: float, fade: float) -> float:
	return 1.0 - clampf((t - burst) / maxf(fade, 0.01), 0.0, 1.0)

## Camera zoom factor at `t`: 1 -> `zoom` over zoom_in s, back over `out` s after `end`. Pure.
static func zoom_at(t: float, zoom: float, zoom_in: float, end: float, out: float) -> float:
	var k := clampf(t / maxf(zoom_in, 0.01), 0.0, 1.0)
	if t > end:
		k = minf(k, 1.0 - clampf((t - end) / maxf(out, 0.01), 0.0, 1.0))
	k = k * k * (3.0 - 2.0 * k)
	return lerpf(1.0, zoom, k)

## True while any finisher in `tree` waits or plays (the lair is not cleared yet).
static func busy(tree: SceneTree) -> bool:
	if tree == null:
		return false
	for n in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(n) and (n as BossFinisher).state != "done":
			return true
	return false

## The kneeling finisher for `b`, added to its world. Null without a world.
static func start_for(b: LairBoss) -> BossFinisher:
	if b == null or b.world == null:
		return null
	var f := BossFinisher.new()
	f.boss = b
	f.row = row_for(Tune.table(TABLE), b.boss_id)
	f.death_k = float(f.row.get("kneel_k", 0.42))
	b.world.add_child(f)
	return f

## Plan З-8: the music cuts on the first blow and comes back `hold` s later
## over `out` s (the Music bus, tweened on the Audio autoload so it outlives
## this node). No-op without a Music bus.
static func hush_music(fade_in: float, hold: float, out: float) -> void:
	var bus := AudioServer.get_bus_index(&"Music")
	if bus < 0:
		return
	var db0 := AudioServer.get_bus_volume_db(bus)
	var set_db := func(v: float) -> void: AudioServer.set_bus_volume_db(bus, v)
	var tw := Audio.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_method(set_db, db0, -60.0, maxf(fade_in, 0.01))
	tw.tween_interval(maxf(hold, 0.0))
	tw.tween_method(set_db, -60.0, db0, maxf(out, 0.01))

## Floating hint over the hero (the boss's last phase): its weakness.
static func show_hint(b: LairBoss) -> void:
	if b == null or b.world == null:
		return
	var r := row_for(Tune.table(TABLE), b.boss_id)
	var text := String(r.get("hint", ""))
	if text == "":
		return
	var h := FinisherHint.new()
	h.text = text
	h.life = float(r.get("hint_time", 4.0))
	h.world = b.world
	b.world.add_child(h)

func is_done() -> bool:
	return state == "done"

## True when the hero holds the folk weapon (the boss's cache was opened, or
## the boss has no cache).
func has_item() -> bool:
	if boss == null or not is_instance_valid(boss):
		return true
	return boss.cache == null or not is_instance_valid(boss.cache) or boss.cache.taken

# ---------------- node ----------------

func _ready() -> void:
	_world = get_parent() as World
	add_to_group(GROUP)
	add_to_group(&"vfx_lights")
	z_index = Darkness.Z + 1
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = hash(String(row.get("id", "boss")))
	_boss_pos = boss.position if boss else Vector2.ZERO
	if boss:
		defeat_line = boss.story_line("defeat")
	# Load the art now: a texture first loaded in _draw stays blank on the
	# compatibility renderer (see Chest).
	for k: String in row:
		if row[k] is String and String(row[k]).begins_with("res://"):
			_texture(k)
	_layer = CanvasLayer.new()
	_layer.layer = 15
	add_child(_layer)
	_screen = Node2D.new()
	_screen.draw.connect(_draw_screen)
	_layer.add_child(_screen)

func _hero() -> Player:
	return _world.player if _world and is_instance_valid(_world.player) else null

func _physics_process(dt: float) -> void:
	_anim += dt
	if boss and is_instance_valid(boss):
		_boss_pos = boss.position
	match state:
		"wait":
			_tick_wait(dt)
		"play":
			_tick_play(dt)
	_tick_parts(dt)
	queue_redraw()
	_screen.queue_redraw()

func _tick_wait(dt: float) -> void:
	wait_t += dt
	var p := _hero()
	if p == null or p.dead:
		near = false
		return
	near = absf(p.position.x - _boss_pos.x) <= float(row.get("reach", 190.0)) \
		and absf(p.position.y - (boss.ground() if boss else p.position.y)) <= 260.0
	# Breath of the kneeling boss: a faint swirl of its colour.
	if _rng.randf() < dt * 6.0:
		_spawn(_boss_pos + Vector2(_rng.randf_range(-40, 40), -_rng.randf_range(20, 120)), Vector2(0, -30), 1.2, _col(0), 3.0, 0.0, "dot")
	if p.scripted:
		# A bot or a check fetches the weapon on its own.
		if not has_item():
			boss.cache.take()
		if near or wait_t >= float(row.get("auto_wait", 3.0)):
			begin()
	elif near and Input.is_action_just_pressed(&"interact"):
		if has_item():
			begin()
		else:
			Audio.play(&"ui_error_clank")

## Starts the scene: the hero is held (scripted, empty input, invulnerable).
func begin() -> void:
	if state != "wait":
		return
	var p := _hero()
	state = "play"
	t = 0.0
	if p:
		_saved = { "scripted": p.scripted, "fake": p.fake.duplicate() }
		p.scripted = true
		p.fake = {}
		p.inv = maxf(p.inv, 999.0)
		p.velocity = Vector2.ZERO
		_hero_from = p.position.x
	if _world:
		if _world.cam:
			_zoom0 = _world.cam.zoom
		# The HUD hides while a scene node is in the tree (World._physics_process).
		_scene_prev = _world.scene_node
		_world.scene_node = self
		# Lines floating over the hero (the hint, the cache's take line) leave the scene.
		for c in _world.get_children():
			if c is FinisherHint:
				c.queue_free()
	if boss:
		boss.line_t = 0.0
	Audio.play(&"ui_confirm_gold")

func _tick_play(dt: float) -> void:
	var before := t
	t += dt
	var beats: Dictionary = row.get("beats", {})
	var end := float(beats.get("end", 4.0))
	var bars := float(row.get("bars_in", 0.35))
	# Skip: interact again after skip_after (real players only).
	if not bool(_saved.get("scripted", false)) and t >= float(row.get("skip_after", 1.0)) and t < end \
			and Input.is_action_just_pressed(&"interact"):
		for k in beats_crossed(beats, before, end - 0.001):
			_fire(k, true)
		before = end - 0.001
		t = end
	for k in beats_crossed(beats, before, t):
		_fire(k, false)
	_hold_hero(dt)
	var burst := float(beats.get("burst", end))
	death_k = death_progress(t, burst, float(row.get("fade", 0.9)), float(row.get("kneel_k", 0.42)))
	boss_alpha = body_alpha(t, burst, float(row.get("fade", 0.9)))
	_tick_style(dt)
	_impact_t += dt
	if _world and _world.cam:
		_world.cam.zoom = _zoom0 * zoom_at(t, float(row.get("zoom", 1.4)), float(row.get("zoom_in", 0.6)), end, bars)
	if t >= end + bars:
		_finish()

## Keeps the hero standing stand_dx from the boss, facing it; swings on a strike.
func _hold_hero(_dt: float) -> void:
	var p := _hero()
	if p == null:
		return
	var side := -1.0 if _hero_from < _boss_pos.x else 1.0
	var want := _boss_pos.x + side * (_bw() * 0.5 + float(row.get("stand_dx", 90.0)))
	var k := clampf(t / maxf(float(row.get("bars_in", 0.35)), 0.01), 0.0, 1.0)
	p.position.x = lerpf(_hero_from, want, k)
	p.velocity.x = 0.0
	p.face = 1 if _boss_pos.x > p.position.x else -1
	if _swing > 0:
		p.fake = { "strike": _swing % 2 == 0 }
		_swing -= 1
	else:
		p.fake = {}

func _finish() -> void:
	state = "done"
	if _world:
		if _world.cam:
			_world.cam.zoom = _zoom0
		if _world.scene_node == self:
			_world.scene_node = _scene_prev if is_instance_valid(_scene_prev) else null
	var p := _hero()
	if p:
		p.scripted = bool(_saved.get("scripted", false))
		p.fake = _saved.get("fake", {})
		p.inv = 0.6
	finished.emit(boss)
	# The finisher is the boss's Добивание (plan Б-1): the hero gets its reward.
	if boss and is_instance_valid(boss) and p:
		Events.break_finished.emit(boss)
	if boss and is_instance_valid(boss):
		boss.on_finisher_done()
	queue_free()

# ---------------- beats ----------------

func _fire(beat: String, skipping: bool) -> void:
	var sfx: Dictionary = row.get("sfx", {})
	var id := String(sfx.get(beat, sfx.get("strike", "") if beat.begins_with("strike") else ""))
	if id != "" and not (skipping and beat != "end"):
		Audio.play(StringName(id))
	if skipping and beat != "end":
		if beat == "burst":
			_burst_style()
		return
	if beat.begins_with("strike"):
		_swing = 4
		_impact_t = 0.0
		if not fired.has("hush"):
			fired["hush"] = true
			hush_music(float(row.get("hush_in", 0.08)), float(row.get("hush_hold", 2.0)) + float(row.get("beats", {}).get("end", 5.0)) - t, float(row.get("hush_out", 1.5)))
		if _world:
			_world.request_hitstop(float(row.get("hitstop", 0.15)))
			_world.add_shake(float(row.get("shake", 14.0)))
			_world.add_flash(float(row.get("flash", 0.8)))
		_strike_style(beat)
	elif beat == "burst":
		if _world:
			_world.add_flash(float(row.get("flash", 0.8)))
			_world.add_shake(float(row.get("shake", 14.0)) * 0.6)
			_world.add_ring(Vector2(_boss_pos.x, boss.ground() if boss else _boss_pos.y), 260.0)
		_burst_style()
	elif beat == "crack":
		_ring_of(_hand(), 26, 260.0, _col(0), "spark")

# ---------------- style effects ----------------

func _strike_style(beat: String) -> void:
	match String(row.get("style", "generic")):
		"moonstone":
			_ring_of(_body_c(), 30, 380.0, _col(3), "spark")
		"stake":
			_ring_of(_eye(), 48, 620.0, _col(0), "spark")
			_ring_of(_eye(), 16, 220.0, _col(1), "dot")
		"effigy":
			for i in 40:
				_spawn(_body_c() + Vector2(_rng.randf_range(-50, 50), _rng.randf_range(-60, 80)),
					Vector2(_rng.randf_range(-60, 60), -_rng.randf_range(120, 320)), 1.4, _col(0 if i % 2 == 0 else 1), 5.0, -60.0, "flame")
		"heads":
			var n := 0 if beat == "strike" else (1 if beat == "strike2" else 2)
			var neck := _neck(n)
			_heads.append({ "p": neck, "v": Vector2(_side() * -_rng.randf_range(160, 260), -_rng.randf_range(420, 560)), "rot": 0.0, "spin": _rng.randf_range(-7, 7), "t": 0.0 })
			for i in 26:
				_spawn(neck, Vector2.from_angle(_rng.randf_range(-PI, 0)) * _rng.randf_range(80, 300), 0.9, _col(i % 2), 5.0, -40.0, "flame")
		"needle":
			_ring_of(_hand() + Vector2(0, -30), 60, 700.0, _col(1), "spark")
		_:
			_ring_of(_body_c(), 30, 400.0, _col(0), "spark")

func _burst_style() -> void:
	match String(row.get("style", "generic")):
		"moonstone":
			# Bog slime splashes and sinks; drops fall.
			for i in 70:
				_spawn(_body_c() + Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-80, 60)),
					Vector2(_rng.randf_range(-360, 360), -_rng.randf_range(100, 520)), 1.6, _col(1 if i % 3 else 0), _rng.randf_range(4, 10), 900.0, "drop")
		"stake":
			for i in 60:
				_spawn(_eye(), Vector2.from_angle(_rng.randf_range(0, TAU)) * _rng.randf_range(60, 380), 2.0, _col(i % 2), 4.0, -50.0, "ember")
		"effigy":
			# Snow turns to rain; the sprouts start to grow.
			for i in 50:
				_spawn(_boss_pos + Vector2(_rng.randf_range(-420, 420), -_rng.randf_range(300, 600)), Vector2(_rng.randf_range(-10, 10), _rng.randf_range(260, 420)),
					1.8, _col(2), 3.0, 300.0, "drop")
			_sprouts.clear()
			var gy := boss.ground() if boss else _boss_pos.y
			for i in 13:
				_sprouts.append({ "x": _boss_pos.x - 360.0 + i * 60.0 + _rng.randf_range(-18, 18), "y": gy, "k": -0.12 * i, "s": _rng.randf_range(0.7, 1.2), "f": i % 3 })
		"heads":
			_ring_of(_body_c(), 70, 520.0, _col(0), "flame")
		"needle":
			for i in 140:
				var at := _boss_pos + Vector2(_rng.randf_range(-50, 50), -_rng.randf_range(0, boss.h if boss else 220.0))
				_spawn(at, Vector2(_side() * -_rng.randf_range(80, 320), -_rng.randf_range(10, 120)), _rng.randf_range(1.2, 2.6), _col(2 if i % 3 else 3), _rng.randf_range(2, 6), -20.0, "dust")
		_:
			_ring_of(_body_c(), 60, 420.0, _col(0), "dot")

func _tick_style(dt: float) -> void:
	var style := String(row.get("style", "generic"))
	var beats: Dictionary = row.get("beats", {})
	if style == "stake" and t >= float(beats.get("prop", 0.5)) and t < float(beats.get("strike", 2.0)) and _rng.randf() < dt * 30.0:
		_spawn(_hand() + Vector2(_side() * -54.0, -8.0), Vector2(_rng.randf_range(-30, 30), -_rng.randf_range(60, 140)), 0.8, _col(_rng.randi() % 2), 2.5, -30.0, "ember")
	if style == "effigy" and t < float(beats.get("burst", 2.2)) and _rng.randf() < dt * 40.0:
		_spawn(_boss_pos + Vector2(_rng.randf_range(-420, 420), -_rng.randf_range(280, 520)), Vector2(_rng.randf_range(-30, 30), _rng.randf_range(60, 120)), 3.0, _col(2), 3.0, 0.0, "flake")
	if style == "effigy" and t >= float(beats.get("strike", 2.0)) and t < float(beats.get("end", 5.0)) - 0.8 and _rng.randf() < dt * 50.0:
		_spawn(_boss_pos + Vector2(_rng.randf_range(-40, 40), -_rng.randf_range(20, 180)), Vector2(_rng.randf_range(-30, 30), -_rng.randf_range(120, 260)), 0.9, _col(_rng.randi() % 2), 6.0, -40.0, "flame")
	if style == "heads" and t >= float(beats.get("prop", 0.45)) and _rng.randf() < dt * 20.0:
		_spawn(_hand() + Vector2(0, -60), Vector2(_rng.randf_range(-20, 20), -_rng.randf_range(80, 150)), 0.6, _col(_rng.randi() % 2), 4.0, -20.0, "flame")
	for hd: Dictionary in _heads:
		hd.t = float(hd.t) + dt
		var v: Vector2 = hd.v
		v.y += 1500.0 * dt
		var np: Vector2 = hd.p + v * dt
		var gy := (boss.ground() if boss else _boss_pos.y) - 30.0
		if np.y > gy:
			np.y = gy
			v = Vector2(v.x * 0.4, -absf(v.y) * 0.25)
			hd.spin = float(hd.spin) * 0.5
		hd.v = v
		hd.p = np
		hd.rot = float(hd.rot) + float(hd.spin) * dt
	for s: Dictionary in _sprouts:
		s.k = minf(1.0, float(s.k) + dt * 0.9)

func _tick_parts(dt: float) -> void:
	for pt: Dictionary in parts:
		pt.life = float(pt.life) - dt
		var v: Vector2 = pt.v
		v.y += float(pt.g) * dt
		if String(pt.kind) == "dust":
			v.x *= pow(0.6, dt)
		pt.v = v
		pt.p = (pt.p as Vector2) + v * dt
		pt.rot = float(pt.rot) + float(pt.spin) * dt
	parts.assign(parts.filter(func(pt: Dictionary) -> bool: return float(pt.life) > 0.0))

func _spawn(at: Vector2, v: Vector2, life: float, c: Color, r: float, g: float, kind: String) -> void:
	if parts.size() >= 600:
		return
	parts.append({ "p": at, "v": v, "life": life, "max": life, "col": c, "r": r, "g": g, "kind": kind, "rot": _rng.randf_range(0, TAU), "spin": _rng.randf_range(-6, 6) })

func _ring_of(at: Vector2, n: int, speed: float, c: Color, kind: String) -> void:
	for i in n:
		var a := TAU * float(i) / float(n) + _rng.randf_range(-0.1, 0.1)
		_spawn(at, Vector2.from_angle(a) * speed * _rng.randf_range(0.5, 1.0), _rng.randf_range(0.5, 1.0), c, _rng.randf_range(2.5, 5.0), 200.0, kind)

# ---------------- geometry ----------------

func _col(i: int) -> Color:
	var cs: Array = row.get("colors", ["#ffffff"])
	return Color(String(cs[clampi(i, 0, cs.size() - 1)]))

## -1 when the hero stands left of the boss, +1 right.
func _side() -> float:
	return -1.0 if _hero_from < _boss_pos.x else 1.0

func _bh() -> float:
	return boss.h if boss else 220.0

func _bw() -> float:
	return boss.w if boss else 120.0

func _body_c() -> Vector2:
	return _boss_pos + Vector2(0, -_bh() * 0.4)

func _eye() -> Vector2:
	if boss is LikhoBoss:
		return (boss as LikhoBoss).eye_pos() + Vector2(0, _bh() * float(row.get("eye_drop", 0.1)))
	return _boss_pos + Vector2(0, -_bh() * 0.55)

## Neck of head n (Горыныч): three heights across the body.
func _neck(n: int) -> Vector2:
	return _boss_pos + Vector2(_side() * (20.0 - n * 30.0), -_bh() * (0.7 - n * 0.08))

func _hand() -> Vector2:
	var p := _hero()
	if p == null:
		return _boss_pos
	return p.position + Vector2(-_side() * 26.0, -Player.H * 0.8)

## Glows through the darkness: the prop and the burst.
func light_spots() -> Array[Vector4]:
	var out: Array[Vector4] = []
	if state == "wait":
		out.append(Vector4(_boss_pos.x, _boss_pos.y - _bh() * 0.5, 160.0, 0.6))
		return out
	out.append(Vector4(_hand().x, _hand().y, 220.0, 0.9))
	out.append(Vector4(_body_c().x, _body_c().y, 320.0, 0.9))
	return out

# ---------------- drawing ----------------

func _texture(key: String) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	var path := String(row.get(key, ""))
	var tx: Texture2D = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null
	_tex[key] = tx
	return tx

## Draws texture `key` with its bottom centre at `at`, `hgt` px tall, or false.
func _sprite(key: String, at: Vector2, hgt: float, rot: float = 0.0, a: float = 1.0, flip: bool = false) -> bool:
	var tx := _texture(key)
	if tx == null:
		return false
	var s := hgt / maxf(float(tx.get_height()), 1.0)
	var sz := Vector2(tx.get_width(), tx.get_height()) * s
	draw_set_transform(at, rot, Vector2(-1.0 if flip else 1.0, 1.0))
	draw_texture_rect(tx, Rect2(Vector2(-sz.x / 2.0, -sz.y), sz), false, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	if state == "wait":
		var top := _boss_pos + Vector2(0, -_bh() - 30.0)
		var pulse := 0.6 + 0.4 * sin(_anim * 5.0)
		draw_circle(top + Vector2(0, -8), 10.0 + 4.0 * pulse, Color(_col(0), 0.35 * pulse))
		draw_circle(top + Vector2(0, -8), 5.0, Color(1, 0.95, 0.8, 0.9))
		if near:
			var ok := has_item()
			var txt := String(row.get("prompt", "[E] Добить")) if ok else String((row.get("cache", {}) as Dictionary).get("need", "Нужно оружие"))
			draw_string_outline(font, top + Vector2(-260, -26), txt, HORIZONTAL_ALIGNMENT_CENTER, 520, 28, 7, Color(0, 0, 0, 0.95))
			draw_string(font, top + Vector2(-260, -26), txt, HORIZONTAL_ALIGNMENT_CENTER, 520, 28, Color(1.0, 0.9, 0.6) if ok else Color(0.8, 0.85, 1.0))
	else:
		_draw_style()
	for pt: Dictionary in parts:
		var k := clampf(float(pt.life) / maxf(float(pt.max), 0.01), 0.0, 1.0)
		var c: Color = pt.col
		var p: Vector2 = pt.p
		var r := float(pt.r)
		match String(pt.kind):
			"spark":
				var v: Vector2 = pt.v
				draw_line(p, p - v.normalized() * r * 4.0, Color(c, k), r * 0.6)
			"flake":
				draw_circle(p, r, Color(c, minf(1.0, k * 2.0)))
			"drop":
				draw_line(p, p - (pt.v as Vector2).normalized() * r * 1.8, Color(c, k), r * 0.8)
			"flame":
				draw_circle(p, r * (0.6 + k), Color(c, k * 0.8))
			"ember":
				draw_circle(p, r * 0.7, Color(c, k))
				draw_circle(p, r * 1.8, Color(c, k * 0.25))
			_:
				draw_circle(p, r * (0.5 + 0.5 * k), Color(c, k * 0.85))

func _draw_style() -> void:
	var beats: Dictionary = row.get("beats", {})
	var prop_t := float(beats.get("prop", 0.5))
	var strike := float(beats.get("strike", 2.0))
	var burst := float(beats.get("burst", strike + 0.2))
	var end := float(beats.get("end", 5.0))
	var hand := _hand()
	var flip := _side() > 0.0
	var gy := boss.ground() if boss else _boss_pos.y
	match String(row.get("style", "generic")):
		"moonstone":
			if t >= prop_t and t < end:
				var rise := clampf((t - prop_t) / 0.5, 0.0, 1.0)
				var at := hand + Vector2(0, -40.0 * rise)
				if not _sprite("prop", at + Vector2(0, 50), 100.0):
					draw_circle(at, 22.0, Color("#8c8f96"))
					draw_circle(at, 8.0, Color(0.85, 0.9, 1.0, 0.6 + 0.4 * rise))
					draw_line(at + Vector2(0, -22), hand, Color("#b0302a"), 3.0)
				if t >= strike - 0.6:
					# Moonlight through the hole onto her: a widening beam.
					var k := clampf((t - (strike - 0.6)) / 0.6, 0.0, 1.0) * clampf((end - t) / 1.0, 0.0, 1.0)
					var c := _body_c()
					var perp := (c - at).orthogonal().normalized()
					var far := c + (c - at).normalized() * 120.0
					for j in 4:
						var wd := (40.0 + 45.0 * j) * k
						draw_colored_polygon(PackedVector2Array([at + perp * 3.0, at - perp * 3.0, far - perp * wd, far + perp * wd]), Color(_col(3), 0.16 * k))
					draw_circle(at, 6.0 + 6.0 * k, Color(1, 1, 1, 0.9 * k))
					# Her true shape in the moonlight: a pale ring of light on the body.
					draw_arc(c, 60.0 + 30.0 * sin(_anim * 6.0), 0.0, TAU, 40, Color(_col(3), 0.6 * k), 4.0)
			if t >= burst:
				var k2 := clampf((t - burst) / 1.2, 0.0, 1.0)
				var fade := clampf((end - t) / 1.0, 0.0, 1.0)
				# Slime pool that spreads and sinks, the water clearing around it.
				draw_set_transform(Vector2(_boss_pos.x, gy - 4), 0.0, Vector2(1.0, 0.22))
				draw_circle(Vector2.ZERO, 70.0 + 170.0 * k2, Color(_col(2), 0.8 * fade))
				draw_circle(Vector2.ZERO, 40.0 + 110.0 * k2, Color(_col(1), 0.7 * fade))
				draw_arc(Vector2.ZERO, 120.0 + 420.0 * k2, 0.0, TAU, 48, Color(_col(3), 0.45 * (1.0 - k2)), 8.0)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				# The slime splash she comes apart into, sinking back into the bog.
				var sink := clampf((t - burst - 0.5) / 1.5, 0.0, 1.0)
				_sprite("slime", Vector2(_boss_pos.x, gy + 8.0), 150.0 * minf(1.0, k2 * 3.0) * (1.0 - 0.7 * sink), 0.0, fade * (1.0 - 0.5 * sink), flip)
		"stake":
			if t >= prop_t and t < burst + 1.4:
				var k := clampf((t - prop_t) / 0.4, 0.0, 1.0)
				var tip := hand + Vector2(-_side() * 60.0, -10.0)
				var butt := hand + Vector2(_side() * 40.0, 10.0)
				if t >= strike:
					var kk := clampf((t - strike) / 0.12, 0.0, 1.0)
					tip = tip.lerp(_eye(), kk)
					butt = butt.lerp(_eye() + (_eye() - hand).normalized() * -110.0, kk)
				var ang := (tip - butt).angle()
				var mid := (tip + butt) / 2.0
				var tx := _texture("prop")
				if tx:
					var len := tip.distance_to(butt)
					var s := len / maxf(float(tx.get_width()), 1.0)
					draw_set_transform(mid, ang, Vector2(s, s))
					draw_texture(tx, -Vector2(tx.get_width(), tx.get_height()) / 2.0, Color(1, 1, 1, k))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					draw_line(butt, tip, Color("#6b4a2a", k), 9.0)
				var glow := 0.5 + 0.5 * sin(_anim * 14.0)
				draw_circle(tip, 9.0 + 5.0 * glow, Color(_col(0), 0.8 * k))
				draw_circle(tip, 22.0 + 6.0 * glow, Color(_col(1), 0.25 * k))
			if t >= strike and t < end:
				# Rays from the pierced eye.
				var k3 := clampf((t - strike) / 0.5, 0.0, 1.0) * clampf((end - 0.6 - t) / 1.2, 0.0, 1.0)
				var e := _eye()
				for i in 12:
					var a := TAU * i / 12.0 + _anim * 0.6
					var l := (140.0 + 60.0 * sin(_anim * 9.0 + i)) * k3
					draw_colored_polygon(PackedVector2Array([e, e + Vector2.from_angle(a - 0.06) * l, e + Vector2.from_angle(a + 0.06) * l]), Color(_col(1), 0.55 * k3))
				draw_circle(e, 30.0 * k3, Color(1, 0.95, 0.8, 0.9 * k3))
		"effigy":
			if t >= prop_t and t < end - 0.3:
				# The hero carries the effigy from the cache and plants it before her.
				var rise := clampf((t - prop_t) / 0.7, 0.0, 1.0)
				rise = rise * rise * (3.0 - 2.0 * rise)
				var at := (hand + Vector2(0, 70)).lerp(Vector2(_boss_pos.x - _side() * 10.0, gy), rise)
				var burning := t >= strike
				var a := clampf((end - 0.3 - t) / 1.5, 0.0, 1.0) if burning else 1.0
				if not _sprite("prop_burn" if burning else "prop", at, lerpf(150.0, 240.0, rise), 0.0, a, flip):
					draw_line(at, at + Vector2(0, -230), Color("#8a6f48", a), 8.0)
					draw_line(at + Vector2(-60, -170), at + Vector2(60, -170), Color("#8a6f48", a), 6.0)
					draw_colored_polygon(PackedVector2Array([at + Vector2(-50, -40), at + Vector2(50, -40), at + Vector2(24, -170), at + Vector2(-24, -170)]), Color(0.92, 0.9, 0.82, a))
					draw_circle(at + Vector2(0, -195), 26.0, Color("#d8b060", a))
				if burning:
					var fk := clampf((t - strike) / 0.6, 0.0, 1.0) * a
					for i in 6:
						var fx := at + Vector2((i - 2.5) * 18.0, -60.0 - 25.0 * sin(_anim * 8.0 + i))
						draw_circle(fx, 28.0 * fk, Color(_col(0), 0.5 * fk))
						draw_circle(fx + Vector2(0, -20), 16.0 * fk, Color(_col(1), 0.6 * fk))
			# Torch in the hero's hand from the prop beat to the strike.
			if t >= prop_t and t < strike + 0.2:
				draw_line(hand + Vector2(0, 20), hand + Vector2(0, -30), Color("#6b4a2a"), 6.0)
				draw_circle(hand + Vector2(0, -38), 12.0 + 3.0 * sin(_anim * 20.0), Color(_col(0), 0.9))
				draw_circle(hand + Vector2(0, -46), 7.0, Color(_col(1), 0.9))
			for s: Dictionary in _sprouts:
				var k4 := clampf(float(s.k), 0.0, 1.0)
				if k4 <= 0.0:
					continue
				var base := Vector2(float(s.x), float(s.y))
				if not _sprite("sprouts", base + Vector2(0, 6), 70.0 * float(s.s) * k4):
					var top := base + Vector2(0, -40.0 * float(s.s) * k4)
					draw_line(base, top, Color("#5fae4a"), 3.0)
					draw_circle(top, 6.0 * k4, Color(["#9ec8ff", "#ffe066", "#ffffff"][int(s.f)]))
		"heads":
			if t >= float(beats.get("prop", 0.45)) and t < end - 0.4:
				if not _sprite("prop", hand + Vector2(0, 30), 90.0, 0.0, 1.0, flip):
					draw_line(hand + Vector2(0, 20), hand + Vector2(0, -50), Color("#6b4a2a"), 6.0)
					draw_circle(hand + Vector2(0, -56), 13.0 + 3.0 * sin(_anim * 20.0), Color(_col(0), 0.9))
			# Slashes: a bright arc at each strike, fading fast.
			for b: String in ["strike", "strike2", "strike3"]:
				if not beats.has(b):
					continue
				var bt := float(beats[b])
				if t >= bt and t < bt + 0.35:
					var k5 := 1.0 - (t - bt) / 0.35
					var n := 0 if b == "strike" else (1 if b == "strike2" else 2)
					var c := _neck(n)
					draw_arc(c, 90.0, -2.2 + n * 0.4, -0.6 + n * 0.4, 18, Color(1, 1, 0.92, k5), 10.0 * k5)
					draw_arc(c, 90.0, -2.2 + n * 0.4, -0.6 + n * 0.4, 18, Color(_col(1), k5 * 0.6), 22.0 * k5)
				if t >= bt and t < end:
					# Cauterised neck: a fire knot that dies down.
					var k6 := clampf(1.0 - (t - bt) / 2.0, 0.2, 1.0) * clampf((end - t) / 0.8, 0.0, 1.0) * boss_alpha
					var nk := _neck(0 if b == "strike" else (1 if b == "strike2" else 2))
					draw_circle(nk, 16.0 * k6 + 3.0 * sin(_anim * 18.0), Color(_col(0), 0.85 * k6))
			for hd: Dictionary in _heads:
				var ha := clampf((end - t) / 0.8, 0.0, 1.0)
				if not _sprite("head", (hd.p as Vector2) + Vector2(0, 40), 80.0, float(hd.rot), ha, flip):
					draw_set_transform(hd.p, float(hd.rot), Vector2.ONE)
					draw_colored_polygon(PackedVector2Array([Vector2(-30, -16), Vector2(34, -6), Vector2(34, 10), Vector2(-30, 18)]), Color(_col(2), ha))
					draw_circle(Vector2(18, -4), 4.0, Color(0.1, 0.1, 0.1, ha))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"needle":
			var crack := float(beats.get("crack", strike - 0.8))
			if t >= prop_t and t < strike:
				var rise := clampf((t - prop_t) / 0.4, 0.0, 1.0)
				var at := hand + Vector2(0, -20.0 * rise)
				if t < crack:
					if not _sprite("prop", at + Vector2(0, 26), 52.0):
						draw_set_transform(at, 0.0, Vector2(0.8, 1.0))
						draw_circle(Vector2.ZERO, 22.0, Color("#efe6d2"))
						draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					var k7 := clampf((t - crack) / 0.5, 0.0, 1.0)
					# The egg cracks in the hand and the needle rises out of it.
					_sprite("egg_cracked", at + Vector2(0, 26), 52.0, 0.0, 1.0 - 0.6 * k7)
					var nd := at + Vector2(0, -40.0 * k7)
					if not _sprite("needle", nd + Vector2(7, 0), 16.0, -PI / 2.0, 1.0):
						draw_line(nd + Vector2(0, 36), nd + Vector2(0, -36), _col(0), 3.0)
					draw_circle(nd, 16.0 + 6.0 * sin(_anim * 12.0), Color(_col(1), 0.35))
			if t >= strike and t < end:
				# Two halves fly apart, a shock ring from the break.
				var k8 := clampf((t - strike) / 1.2, 0.0, 1.0)
				var at2 := hand + Vector2(0, -60)
				var al := 1.0 - k8
				draw_line(at2 + Vector2(-80, -40) * k8, at2 + Vector2(-80, -40) * k8 + Vector2(-6, -34).rotated(k8 * 9.0), Color(_col(0), al), 3.0)
				draw_line(at2 + Vector2(80, -30) * k8, at2 + Vector2(80, -30) * k8 + Vector2(6, 34).rotated(-k8 * 9.0), Color(_col(0), al), 3.0)
				draw_arc(at2, 40.0 + 900.0 * k8, 0.0, TAU, 64, Color(_col(1), 0.7 * al), 14.0 * al + 1.0)
			if t >= burst:
				var k9 := clampf((t - burst) / 1.4, 0.0, 1.0)
				var da := clampf((end + 0.4 - t) / 0.8, 0.0, 1.0)
				if not _sprite("dust", Vector2(_boss_pos.x, gy + 6), 90.0 * k9, 0.0, da):
					draw_set_transform(Vector2(_boss_pos.x, gy), 0.0, Vector2(1.0, 0.35))
					draw_circle(Vector2.ZERO, 70.0 * k9, Color(_col(2), da))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_:
			pass

## Letterbox, the title and the defeat line, in screen space.
func _draw_screen() -> void:
	if state != "play":
		return
	var vs := get_viewport().get_visible_rect().size
	var beats: Dictionary = row.get("beats", {})
	var end := float(beats.get("end", 4.0))
	var bk := bar_k(t, float(row.get("bars_in", 0.35)), end)
	var bh := vs.y * float(row.get("bar_h", 0.11)) * bk
	# Colour grade of the scene and a dark vignette at the edges.
	var grade := Color(String(row.get("grade", "#000000")))
	_screen.draw_rect(Rect2(Vector2.ZERO, vs), Color(grade, float(row.get("grade_a", 0.16)) * bk))
	var vg := 0.5 * bk
	for i in 6:
		var w := vs.x * (0.03 + 0.025 * i)
		_screen.draw_rect(Rect2(0, 0, w, vs.y), Color(0, 0, 0, vg * 0.12))
		_screen.draw_rect(Rect2(vs.x - w, 0, w, vs.y), Color(0, 0, 0, vg * 0.12))
	# Impact frame on each blow: a white flash and radial speed lines.
	var ik := 1.0 - clampf(_impact_t / float(row.get("impact_time", 0.22)), 0.0, 1.0)
	if ik > 0.0:
		var hit_c := get_viewport().get_canvas_transform() * _body_c()
		_screen.draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 1, 1, 0.45 * ik * ik))
		for i in 28:
			var a := TAU * i / 28.0 + float(i % 3) * 0.05
			var r0 := 160.0 + 60.0 * float(i % 4)
			_screen.draw_line(hit_c + Vector2.from_angle(a) * r0, hit_c + Vector2.from_angle(a) * maxf(vs.x, vs.y), Color(1, 1, 1, 0.55 * ik), 3.0 + 3.0 * float(i % 2))
	_screen.draw_rect(Rect2(0, 0, vs.x, bh), Color.BLACK)
	_screen.draw_rect(Rect2(0, vs.y - bh, vs.x, bh), Color.BLACK)
	var font: Font = ThemeDB.fallback_font
	var tin := float(row.get("title_in", 0.25))
	var hold := float(row.get("title_hold", 2.4))
	var t0 := float(beats.get("prop", 0.4))
	var ta := clampf((t - t0) / tin, 0.0, 1.0) * clampf((t0 + tin + hold - t) / tin, 0.0, 1.0)
	if ta > 0.0:
		var title := String(row.get("title", ""))
		var y := bh + vs.y * 0.12
		_screen.draw_string_outline(font, Vector2(0, y), title, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 54, 10, Color(0, 0, 0, ta))
		_screen.draw_string(font, Vector2(0, y), title, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 54, Color(Color("#f2d27a"), ta))
		var sub := String(row.get("sub", ""))
		_screen.draw_string_outline(font, Vector2(0, y + 40), sub, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 24, 6, Color(0, 0, 0, ta))
		_screen.draw_string(font, Vector2(0, y + 40), sub, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 24, Color(0.9, 0.88, 0.8, ta))
	var la := clampf((t - (end - 1.6)) / 0.3, 0.0, 1.0) * bk
	if la > 0.0 and defeat_line != "":
		var ly := vs.y - bh - vs.y * 0.06
		_screen.draw_string_outline(font, Vector2(0, ly), "«%s»" % defeat_line, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 28, 7, Color(0, 0, 0, la))
		_screen.draw_string(font, Vector2(0, ly), "«%s»" % defeat_line, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 28, Color(0.85, 1.0, 0.75, la))
	if not bool(_saved.get("scripted", false)) and t >= float(row.get("skip_after", 1.0)) and t < end:
		_screen.draw_string(font, Vector2(vs.x - 260, vs.y - bh * 0.35), "[E] пропустить", HORIZONTAL_ALIGNMENT_RIGHT, 240, 18, Color(0.8, 0.8, 0.8, 0.6 * bk))


## A line over the hero for a few seconds (the boss's weakness at its last phase).
class FinisherHint extends Node2D:
	var text: String = ""
	var life: float = 4.0
	var world: World
	var _t: float = 0.0

	func _ready() -> void:
		z_index = Darkness.Z + 2

	func _process(dt: float) -> void:
		_t += dt
		if _t >= life:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var p := world.player if world and is_instance_valid(world.player) else null
		if p == null:
			return
		var a := clampf(_t / 0.3, 0.0, 1.0) * clampf((life - _t) / 0.6, 0.0, 1.0)
		var at := p.position + Vector2(-300, -Player.H - 70)
		var font: Font = ThemeDB.fallback_font
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 600, 22, 6, Color(0, 0, 0, a))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 600, 22, Color(1.0, 0.92, 0.7, a))
