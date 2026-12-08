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
## Px the finisher mark keeps from the arena walls (stand_x).
const STAND_MARGIN: float = 40.0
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
## World point of the last blow (the impact frame's lines).
var _impact_at: Vector2 = Vector2.ZERO
## Additive layer over the room layer (only what gives light), the prompt layer,
## and the layer behind the hero (Горыныч's torch).
var _glow: Node2D
var _ui: Node2D
var _back: Node2D
## Seconds «Нужно …» still shows after a press without the weapon.
var _need_t: float = 0.0
## Key of the prop in the hero's hand ("" = none).
var _held: String = ""
## Лихо: the stake left in her eye {tex, at, angle, s, tip_u, face}.
var _stuck: Dictionary = {}
## Морена: when the effigy was planted and set alight (-1 = not yet).
var _effigy_t: float = -1.0
var _burn_t: float = -1.0
## Кощей: when the needle comes out of the cracked egg.
var _needle_t: float = -1.0
## Водяной (style spring): scene time of the burst into water, -1 before it.
var _spring_t: float = -1.0
## Mini-boss styles (blizzard, lids, splinter, feather): scene time of the burst, -1 before it.
var _mb_t: float = -1.0
## Вий (style lids): scene time the lids slam shut, -1 before it.
var _lid_t: float = -1.0
## Горыныч: necks cut and seared {n, t}.
var _seared: Array[Dictionary] = []
## The hero's floor at the start of the scene (the hop lands back on it).
var _floor_y: float = 0.0
## Plan З-8: bus index -> its volume (dB) before the silence; empty = not ducked.
var _bus_db: Dictionary = {}
## БС-3: real seconds left of the lubok freeze-frame on the first blow (the
## scene clock and the world stand still), and whether it was shown.
var _freeze_t: float = 0.0
var _duck_tw: Tween
var _froze: bool = false
## FinisherCine: the boss's dissolve material (on from the first blow), real
## seconds since the last blow (99 = none yet), the scene clock speed of this
## tick, bits still owed by the dissolve, and the wind-ups already whooshed.
var _cine_mat: ShaderMaterial
var _since_blow: float = 99.0
## Real seconds since the last blow outside the freeze-frame (the recoil).
var _since_move: float = 99.0
var _warp: float = 1.0
var _emit_acc: float = 0.0
var _whooshed: Dictionary = {}
var _dissolve_said: bool = false
## The boss's own-material drawings (its rim light): faded out with the dissolve.
var _own_mat: Array[CanvasItem] = []

# ---------------- pure rules (tests/unit/enemies/boss_finisher_test.gd) ----------------

## The finisher row of boss `id`: "defaults" with the boss's own row over it.
## A boss without a row gets the defaults and style "generic". Pure on `tbl`.
static func row_for(tbl: Dictionary, id: String) -> Dictionary:
	var out: Dictionary = (tbl.get("defaults", {}) as Dictionary).duplicate(true)
	# FinisherCine reads the boss's "cine" over these (FinisherCine.val).
	out["cine_defaults"] = out.get("cine", {})
	out.erase("cine")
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

## Plan З-8 (redesign): which buses fall silent when the scene starts and
## which come back at once for the one blow. `names` = every bus, "Master"
## never changes; the music stays silent after the blow (hush_hold). Pure.
static func silence_plan(names: Array) -> Dictionary:
	var duck: Array = []
	var back: Array = []
	for n: Variant in names:
		var s := String(n)
		if s == "Master":
			continue
		duck.append(s)
		if s != "Music":
			back.append(s)
	return { "duck": duck, "back_on_hit": back }

## Every audio bus name, in index order.
static func bus_names() -> Array:
	var out: Array = []
	for i in AudioServer.bus_count:
		out.append(String(AudioServer.get_bus_name(i)))
	return out

## З-8: every bus but Master fades to silence over `fade` s; their volumes
## are kept to come back (unsilence_hit / restore_buses).
func silence_all(fade: float) -> void:
	if not _bus_db.is_empty():
		return
	var plan := silence_plan(bus_names())
	var tw: Tween = null
	for n: Variant in plan.duck:
		var bus := AudioServer.get_bus_index(StringName(String(n)))
		if bus < 0:
			continue
		if tw == null:
			tw = Audio.create_tween()
			_duck_tw = tw
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.set_parallel(true)
		_bus_db[bus] = AudioServer.get_bus_volume_db(bus)
		var set_db := func(v: float) -> void: AudioServer.set_bus_volume_db(bus, v)
		tw.tween_method(set_db, float(_bus_db[bus]), -60.0, maxf(fade, 0.01))

## З-8: the blow. Every bus but the music snaps back at once (the hit is the
## loudest moment after the silence); the music stays silent `hold` s and
## returns over `out` s.
func unsilence_hit(hold: float, out: float) -> void:
	var plan := silence_plan(bus_names())
	if _duck_tw and _duck_tw.is_valid():
		_duck_tw.kill()
	for n: Variant in plan.back_on_hit:
		var bus := AudioServer.get_bus_index(StringName(String(n)))
		if bus >= 0 and _bus_db.has(bus):
			AudioServer.set_bus_volume_db(bus, float(_bus_db[bus]))
			_bus_db.erase(bus)
	var mb := AudioServer.get_bus_index(&"Music")
	if mb >= 0 and _bus_db.has(mb):
		var db0 := float(_bus_db[mb])
		_bus_db.erase(mb)
		var set_db := func(v: float) -> void: AudioServer.set_bus_volume_db(mb, v)
		var tw := Audio.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_method(set_db, -60.0, -60.0, maxf(hold, 0.01))
		tw.tween_method(set_db, -60.0, db0, maxf(out, 0.01))
		tw.finished.connect(_reapply_volumes)

## Puts every still-silenced bus back (a skipped scene, a freed node).
func restore_buses() -> void:
	if _duck_tw and _duck_tw.is_valid():
		_duck_tw.kill()
	for bus: Variant in _bus_db:
		AudioServer.set_bus_volume_db(int(bus), float(_bus_db[bus]))
	_bus_db.clear()
	_reapply_volumes()

## The player's bus volumes again (Settings.apply_audio): a slider moved while
## the buses were silenced must not be undone by the remembered values.
func _reapply_volumes() -> void:
	var tl := Engine.get_main_loop() as SceneTree
	var st := tl.root.get_node_or_null("Settings") if tl else null
	if st and st.has_method("apply_audio"):
		st.call("apply_audio")

func _exit_tree() -> void:
	restore_buses()
	# a scene cut short (room change, boss freed) must not leave the hero posed
	var p := _hero()
	if p and state == "play":
		p.pose_anim = ""
		p.held_prop = {}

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
	# One hint at a time (visual audit 2026-12-02: Горыныч's heads each asked
	# for it, two copies were printed over each other).
	for old: Node in b.world.get_tree().get_nodes_in_group(FinisherHint.GROUP):
		old.queue_free()
	var h := FinisherHint.new()
	h.text = Loc.t(text)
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
	# Props live in the world: under the overlays and the colour grade, like
	# the hero and the boss. Only light (fire, ember, glint) goes over it.
	z_index = Ward.Z - 1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	process_mode = Node.PROCESS_MODE_ALWAYS
	_glow = Node2D.new()
	_glow.z_as_relative = false
	_glow.z_index = Ward.Z + 6
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = m
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_ui = Node2D.new()
	_ui.z_as_relative = false
	_ui.z_index = Ward.Z + 2
	_ui.draw.connect(_draw_ui)
	add_child(_ui)
	_back = Node2D.new()
	_back.z_as_relative = false
	_back.z_index = -1
	_back.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_back.draw.connect(_draw_back)
	add_child(_back)
	_rng.seed = hash(String(row.get("id", "boss")))
	_boss_pos = boss.position if boss else Vector2.ZERO
	if boss:
		defeat_line = boss.story_line("defeat")
		# r4 ТЗ-WR-01: the finisher screen shows a chorus line whole, head by head
		if not boss.line_queue.is_empty():
			defeat_line = "  ".join(PackedStringArray([defeat_line] + Array(boss.line_queue)))
			boss.line_queue.clear()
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
	# The hero died while the boss knelt: the lair and the boss are gone, so
	# the waiting finisher (a child of the World) must not wait into the next
	# run with its prompt at the old spot (balance pass 6 bot run).
	if state == "wait" and (boss == null or not is_instance_valid(boss) or not boss.is_inside_tree()):
		queue_free()
		return
	_anim += dt
	if boss and is_instance_valid(boss):
		_boss_pos = boss.position
	match state:
		"wait":
			_tick_wait(dt)
		"play":
			_tick_play(dt)
	_tick_parts(dt * (_warp if state == "play" else 1.0))
	queue_redraw()
	_glow.queue_redraw()
	_ui.queue_redraw()
	_back.queue_redraw()
	_screen.queue_redraw()

func _tick_wait(dt: float) -> void:
	wait_t += dt
	var p := _hero()
	if p == null or p.dead:
		near = false
		return
	near = absf(p.position.x - _boss_pos.x) <= float(row.get("reach", 190.0)) \
		and absf(p.position.y - (boss.ground() if boss else p.position.y)) <= 260.0
	_need_t = maxf(0.0, _need_t - dt)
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
			# «Нужно …» shows for a moment and the cache's marker pulses.
			_need_t = float(row.get("need_time", 1.6))
			if boss.cache and is_instance_valid(boss.cache):
				boss.cache.ping()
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
		# The fight is over: frost and an ice block from her last blows thaw
		# (Морена froze the hero into the whole scene, film 2026-12-01).
		p.frost = 0
		p.frozen_t = 0.0
		_hero_from = p.position.x
		_floor_y = p.position.y
	if _world:
		if _world.cam:
			_zoom0 = _world.cam.zoom
			_world.cam_zoom_hold = true
		# The HUD hides while a scene node is in the tree (World._physics_process).
		_scene_prev = _world.scene_node
		_world.scene_node = self
	# Lines floating over the hero (the hint, the cache's take line) leave the scene.
	for c in get_tree().get_nodes_in_group(FinisherHint.GROUP):
		c.queue_free()
	if boss:
		boss.line_t = 0.0
	Audio.play(&"ui_confirm_gold")
	silence_all(float(row.get("silence_in", 0.35)))

func _tick_play(dt: float) -> void:
	_since_blow += dt
	if _freeze_t > 0.0:
		# БС-3: the lubok freeze-frame — the scene clock and the world wait
		# (the flash of the blow plays out over it; the recoil waits).
		_freeze_t -= dt
		if _cine_mat:
			_cine_mat.set_shader_parameter("flash", FinisherCine.recoil(_since_blow, float(FinisherCine.val(row, "recoil_time", 0.55))).z * float(FinisherCine.val(row, "white", 0.85)))
		if _world:
			_world.request_hitstop(maxf(_freeze_t, 0.0) + 0.02)
		return
	_since_move += dt
	var beats: Dictionary = row.get("beats", {})
	var strikes := FinisherCine.strike_times(beats)
	var pre := float(FinisherCine.val(row, "pre", 0.45))
	# FinisherCine: the wind-up runs slow, the rest at speed.
	_warp = FinisherCine.warp(t, strikes, pre, float(FinisherCine.val(row, "slow", 0.3)))
	if _warp < 1.0 and _world:
		_world.request_slow(_warp, 0.05)
	dt *= _warp
	for s in strikes:
		if t >= s - pre and not _whooshed.has(s):
			_whooshed[s] = true
			var ws := String(FinisherCine.val(row, "windup_sfx", ""))
			if ws != "" and t < s:
				Audio.play(StringName(ws))
	var before := t
	t += dt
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
	death_k = death_progress(t, burst, float(row.get("fade", 0.9)), float(row.get("kneel_k", 0.5)))
	boss_alpha = body_alpha(t, burst, float(row.get("fade", 0.9)))
	_tick_cine(dt, burst)
	_tick_style(dt)
	_impact_t += dt
	if _world and _world.cam:
		var z := zoom_at(t, float(row.get("zoom", 1.4)), float(row.get("zoom_in", 0.6)), end, bars)
		# FinisherCine: pushed in over the wind-up, a punch on each blow.
		var first := strikes[0] if not strikes.is_empty() else end
		var push := FinisherCine.push_k(t, first, pre, burst, float(FinisherCine.val(row, "push_hold", 0.5)), float(FinisherCine.val(row, "push_back", 1.0)))
		z = FinisherCine.zoom(z, float(row.get("zoom", 1.4)), float(FinisherCine.val(row, "zoom_strike", 1.85)), push, _since_blow, float(FinisherCine.val(row, "punch", 0.1)))
		_world.cam.zoom = _zoom0 * z
	if t >= end + bars:
		_finish()

## Keeps the hero on his mark (stand_k hero heights from the boss's edge),
## facing it; the lunge and the hop of a blow; swings on a strike.
func _hold_hero(_dt: float) -> void:
	var p := _hero()
	if p == null:
		return
	var side := _side()
	var want := stand_x(_boss_pos.x, side, _bw(), _hh(), float(row.get("stand_k", 0.6)), boss.room_w if boss else 0.0)
	if boss and boss.room_w > 0.0 and absf(want - (_boss_pos.x + side * (_bw() * 0.5 + _hh() * float(row.get("stand_k", 0.6))))) > 0.5:
		side = signf(want - _boss_pos.x) if want != _boss_pos.x else side
	var k := clampf(t / maxf(float(row.get("bars_in", 0.35)), 0.01), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	# Lunge toward the boss around each blow: in fast, back slowly.
	var lunge := 0.0
	var hop := 0.0
	var beats: Dictionary = row.get("beats", {})
	for b: String in beats:
		if not b.begins_with("strike"):
			continue
		var d := t - float(beats[b])
		if d > -0.1 and d < 0.6:
			var lk := clampf((d + 0.1) / 0.1, 0.0, 1.0) if d < 0.0 else clampf(1.0 - d / 0.6, 0.0, 1.0)
			lunge = maxf(lunge, lk)
			if d > -0.18 and d < 0.3:
				hop = maxf(hop, sin(clampf((d + 0.18) / 0.48, 0.0, 1.0) * PI))
	p.position.x = lerpf(_hero_from, want, k) - side * float(row.get("lunge", 26.0)) * lunge
	p.position.y = _floor_y - float(row.get("hop", 0.0)) * hop
	p.velocity = Vector2.ZERO
	p.face = 1 if _boss_pos.x > p.position.x else -1
	if _swing > 0:
		p.fake = { "strike": _swing % 2 == 0 }
		_swing -= 1
	else:
		p.fake = {}
	var pose := finisher_pose(_held != "" and not p.held_prop.is_empty() and not bool(p.held_prop.get("swing", false)), t, beats)
	p.pose_anim = String(pose.anim)
	p.pose_k = float(pose.k)

## The hero's whole-body pose while a folk prop is held (the redrawn hero's
## fin_raise / fin_thrust sheets, design/art/hero-v2-order.md): around a
## strike beat (0.25 s before to 0.45 s after) the two-handed thrust, else the
## prop raised high, eased in over 0.6 s from the prop beat. {anim: "", k: 0}
## when no prop is held. Pure.
static func finisher_pose(holding: bool, at: float, beats: Dictionary) -> Dictionary:
	if not holding:
		return { "anim": "", "k": 0.0 }
	for b: String in beats:
		if b.begins_with("strike"):
			var d := at - float(beats[b])
			if d >= -0.25 and d <= 0.45:
				return { "anim": "fin_thrust", "k": clampf((d + 0.25) / 0.7, 0.0, 1.0) }
	return { "anim": "fin_raise", "k": clampf((at - float(beats.get("prop", 0.0))) / 0.6, 0.0, 1.0) }

func _finish() -> void:
	state = "done"
	restore_buses()
	if _world:
		if _world.cam:
			_world.cam.zoom = _zoom0
			_world.cam_zoom_hold = false
		if _world.scene_node == self:
			_world.scene_node = _scene_prev if is_instance_valid(_scene_prev) else null
	var p := _hero()
	if p:
		p.scripted = bool(_saved.get("scripted", false))
		p.fake = _saved.get("fake", {})
		p.inv = 0.6
		p.held_prop = {}
		p.pose_anim = ""
		p.position.y = _floor_y
	finished.emit(boss)
	# The finisher is the boss's Добивание (plan Б-1): the hero gets its reward.
	if boss and is_instance_valid(boss) and p:
		Events.break_finished.emit(boss)
	if boss and is_instance_valid(boss):
		boss.on_finisher_done()
	queue_free()

# ---------------- film direction (FinisherCine) ----------------

## Render-rate camera: after World._process placed the follow camera, lean it
## from the hero toward the blow (`focus` of the way), eased in with the
## scene's zoom and back out after the end.
func _process(_dt: float) -> void:
	if state != "play" or _world == null or _world.cam == null:
		return
	var p := _hero()
	if p == null:
		return
	var beats: Dictionary = row.get("beats", {})
	var end := float(beats.get("end", 4.0))
	var bars := float(row.get("bars_in", 0.35))
	var k := clampf(t / maxf(float(row.get("zoom_in", 0.6)), 0.01), 0.0, 1.0)
	if t > end:
		k = minf(k, 1.0 - clampf((t - end) / maxf(bars, 0.01), 0.0, 1.0))
	k = k * k * (3.0 - 2.0 * k)
	var focus := p.global_position.lerp(_world.to_global(_target()), float(FinisherCine.val(row, "focus", 0.55)))
	focus.y -= _hh() * float(FinisherCine.val(row, "lift_k", 0.1))
	var cam := _world.cam
	var at := cam.global_position.lerp(focus, k)
	# RB-05 / RB-18 / RB-21 (visual-audit 2026-12-02): the lean stays inside
	# the room's camera bounds like the follow camera, so the zoomed view never
	# shows the black past the room's top.
	if _world.cam_follow:
		at = CameraFollow.clamp_to_bounds(at, _world.cam_follow.live, get_viewport().get_visible_rect().size / cam.zoom)
	cam.global_position = at

## The blow: the dissolve material goes on (the boss flashes and recoils
## through it), the low boom under the blow's own sound.
func _on_blow() -> void:
	_since_blow = 0.0
	_since_move = 0.0
	if boss and is_instance_valid(boss) and _cine_mat == null:
		_cine_mat = FinisherCine.dissolve_material(row, _world.to_global(_body_c()) if _world else _body_c(), _bh())
		_own_mat = FinisherCine.wear(boss, _cine_mat)
	var bs := String(FinisherCine.val(row, "boom_sfx", ""))
	if bs != "":
		Audio.play(StringName(bs))

## Per tick: the boss's recoil and white flash after a blow, the dissolve
## after the burst and the bits leaving the dissolving body.
func _tick_cine(dt: float, burst: float) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	var recoil_t := float(FinisherCine.val(row, "recoil_time", 0.55))
	var rc := FinisherCine.recoil(_since_move, recoil_t)
	rc.z = FinisherCine.recoil(_since_blow, recoil_t).z
	var lean := deg_to_rad(float(FinisherCine.val(row, "recoil_deg", 8.0)))
	boss.rotation = -_side() * (lean * rc.x + lean * 0.25 * rc.y)
	if _cine_mat == null:
		return
	_cine_mat.set_shader_parameter("flash", rc.z * float(FinisherCine.val(row, "white", 0.85)))
	var dtime := float(FinisherCine.val(row, "dissolve", 1.3))
	var dk := FinisherCine.dissolve_k(t, burst, dtime)
	_cine_mat.set_shader_parameter("progress", dk)
	for ci in _own_mat:
		if is_instance_valid(ci):
			ci.modulate.a = 1.0 - clampf(dk * 2.5, 0.0, 1.0)
	if dk > 0.0:
		# The body is gone when the dissolve is done (not faded under it).
		boss_alpha = 1.0 if dk < 0.999 else 0.0
		if not _dissolve_said:
			_dissolve_said = true
			var ds := String(FinisherCine.val(row, "dissolve_sfx", ""))
			if ds != "":
				Audio.play(StringName(ds))
		if dk < 1.0:
			_emit_acc += dt * float(FinisherCine.val(row, "emit", 70.0)) / maxf(dtime, 0.1)
			_emit_bits(dk)

## Bits of the boss's own matter leave the dissolving edge: spread over the
## body box, biased to where the sweep (`dir`) is.
func _emit_bits(dk: float) -> void:
	var kind := String(FinisherCine.val(row, "emit_kind", "ember"))
	var d: Array = FinisherCine.val(row, "dir", [0, -1])
	var dv := Vector2(float(d[0]), float(d[1])).normalized()
	var cols: Array = FinisherCine.val(row, "emit_cols", [0, 1])
	var c := _body_c()
	while _emit_acc >= 1.0:
		_emit_acc -= 1.0
		# the sweep front: -0.5 .. 0.5 of the body along dir
		var front := (dk - 0.5) * float(FinisherCine.val(row, "dir_mix", 0.45))
		var at := c + dv * front * _bh() + Vector2(_rng.randf_range(-0.42, 0.42) * _bw(), _rng.randf_range(-0.45, 0.45) * _bh() * (1.0 - absf(dv.y) * 0.6))
		var col := _col(int(cols[_rng.randi() % cols.size()]))
		match kind:
			"ember":
				_spawn(at, Vector2(_rng.randf_range(-40, 40), -_rng.randf_range(60, 200)), _rng.randf_range(0.6, 1.3), col, _rng.randf_range(1.5, 3.0), -40.0, "ember")
			"drop":
				_spawn(at, Vector2(_rng.randf_range(-60, 60), _rng.randf_range(-80, 40)), _rng.randf_range(0.6, 1.1), col, _rng.randf_range(2.0, 3.5), 900.0, "drop")
			"dust":
				_spawn(at, Vector2(_side() * -_rng.randf_range(10, 70), -_rng.randf_range(10, 60)), _rng.randf_range(0.9, 1.8), col, _rng.randf_range(1.5, 3.0), 60.0, "dust")
			"flake":
				_spawn(at, Vector2(_side() * -_rng.randf_range(60, 200), -_rng.randf_range(20, 90)), _rng.randf_range(0.8, 1.6), Color(col, 0.9), _rng.randf_range(1.5, 2.8), 20.0, "flake")
			"chip":
				_spawn(at, Vector2(_rng.randf_range(-90, 90), -_rng.randf_range(40, 200)), _rng.randf_range(0.7, 1.2), col, _rng.randf_range(2.0, 4.0), 900.0, "chip")
			"leaf":
				var pt := { "p": at, "v": Vector2(_side() * -_rng.randf_range(20, 120), -_rng.randf_range(20, 120)), "life": _rng.randf_range(1.2, 2.2), "max": 2.2, "col": col,
					"r": _rng.randf_range(5.0, 9.0), "g": 240.0, "kind": "leaf", "rot": _rng.randf() * TAU }
				if parts.size() < 320:
					parts.append(pt)
			_:
				_spawn(at, Vector2(_rng.randf_range(-40, 40), -_rng.randf_range(40, 120)), 1.0, col, 2.0, 0.0, kind)

# ---------------- holding ----------------

## Puts finisher prop `key` into the hero's weapon hand (Player.held_prop), sized
## by the row's `hold.<key>`: h_k = height (or w_k = width) in hero heights,
## grip = [u, v] of the texture, rest_deg = angle (0 = forward). "" lets go.
func _hold(key: String) -> void:
	var p := _hero()
	if p == null:
		return
	_held = key
	if key == "":
		p.held_prop = {}
		p.pose_anim = ""
		return
	var tx := _texture(key)
	var h: Dictionary = (row.get("hold", {}) as Dictionary).get(key, {})
	if tx == null or h.is_empty():
		p.held_prop = {}
		return
	var tw := float(tx.get_width())
	var th := float(tx.get_height())
	var s := (_hh() * float(h.w_k)) / tw if h.has("w_k") else (_hh() * float(h.get("h_k", 0.2))) / th
	var g: Array = h.get("grip", [0.5, 0.5])
	p.held_prop = { "tex": tx, "grip": Vector2(float(g[0]) * tw, float(g[1]) * th), "tip": tw, "len": tw * s,
		"rest": deg_to_rad(float(h.get("rest_deg", 0.0))), "swing": bool(h.get("swing", false)) }

## Sets the held prop's angle (radians, 0 = forward, + down).
func _aim(a: float) -> void:
	var p := _hero()
	if p and not p.held_prop.is_empty():
		p.held_prop["rest"] = a

## World point of the held prop at texture uv `uv` (the tip of a stake, the hole of a stone).
func _held_point(uv: Vector2) -> Vector2:
	var p := _hero()
	if p == null or p.held_prop.is_empty():
		return _hand()
	var hp: Dictionary = p.held_prop
	var tx: Texture2D = hp.tex
	var s := float(hp.len) / maxf(float(hp.tip), 1.0)
	var a := float(hp.rest)
	var local := (Vector2(uv.x * tx.get_width(), uv.y * tx.get_height()) - (hp.grip as Vector2)) * s
	local = Vector2(local.x, local.y * float(p.face)).rotated(Vector2(cos(a) * p.face, sin(a)).angle())
	return _hand() + local

# ---------------- beats ----------------

func _fire(beat: String, skipping: bool) -> void:
	if beat.begins_with("strike") and not skipping and not fired.has("hush"):
		# З-8: the silence breaks with the one blow; the music stays out.
		fired["hush"] = true
		unsilence_hit(float(row.get("hush_hold", 2.0)) + float(row.get("beats", {}).get("end", 5.0)) - t, float(row.get("hush_out", 1.5)))
		if not _froze:
			_froze = true
			_freeze_t = Tune.f("boss_freeze_time")
	var sfx: Dictionary = row.get("sfx", {})
	var id := String(sfx.get(beat, sfx.get("strike", "") if beat.begins_with("strike") else ""))
	if id != "" and not (skipping and beat != "end"):
		Audio.play(StringName(id))
	if skipping and beat != "end":
		if beat == "burst":
			_burst_style()
		return
	match beat:
		"prop":
			_prop_style()
		"crack":
			_crack_style()
		"burst":
			if _world:
				_world.add_flash(float(row.get("flash", 0.3)) * 0.6)
				_world.add_shake(float(row.get("shake", 10.0)) * 0.5)
			_burst_style()
	if beat.begins_with("strike"):
		# A blow with the hero's own weapon swings it (Горыныч's torch, Водяной,
		# a mini-boss without a row); a held folk prop does its own motion.
		_swing = 4 if String(row.get("style", "generic")) in ["heads", "spring", "generic", "blizzard", "lids", "splinter", "feather"] else 0
		_impact_t = 0.0
		_impact_at = _target()
		_on_blow()
		if _world:
			_world.request_hitstop(float(row.get("hitstop", 0.15)))
			_world.add_shake(float(row.get("shake", 10.0)))
			_world.add_flash(float(row.get("flash", 0.3)))
		_strike_style(beat)

# ---------------- style effects ----------------

func _prop_style() -> void:
	match String(row.get("style", "generic")):
		"moonstone":
			_hold("prop")
		"stake":
			_hold("prop")
		"effigy":
			_hold("torch")
			_effigy_t = t
		"heads":
			pass
		"needle":
			_hold("prop")
		"oven":
			_hold("prop")

func _crack_style() -> void:
	if String(row.get("style", "")) != "needle":
		return
	_hold("egg_cracked")
	# Shell flakes fall to the floor; a thin line of light shows in the crack.
	for i in 10:
		_spawn(_hand() + Vector2(_rng.randf_range(-5, 5), _rng.randf_range(-4, 4)), Vector2(_rng.randf_range(-50, 50), -_rng.randf_range(10, 70)),
			0.9, Color("#b9b0a0"), 2.0, 600.0, "chip")
	_needle_t = t + 0.25

func _strike_style(beat: String) -> void:
	var tg := _target()
	match String(row.get("style", "generic")):
		"moonstone":
			_glow_ring(tg, 14, 140.0, _col(3))
		"stake":
			# The stake stays in the eye, at the angle it went in.
			var p := _hero()
			if p and not p.held_prop.is_empty():
				_stuck = { "tex": p.held_prop.tex, "at": tg, "angle": Vector2(cos(float(p.held_prop.rest)) * p.face, sin(float(p.held_prop.rest))).angle(),
					"s": float(p.held_prop.len) / maxf(float(p.held_prop.tip), 1.0), "tip_u": float((row.get("hold", {}) as Dictionary).get("prop", {}).get("tip_u", 0.97)), "face": p.face }
			_hold("")
			_glow_ring(tg, 22, 220.0, _col(0))
		"effigy":
			_burn_t = t
			_glow_ring(_effigy_pos() + Vector2(0, -_effigy_h() * 0.2), 12, 120.0, _col(0))
		"heads":
			var n := 0 if beat == "strike" else (1 if beat == "strike2" else 2)
			var neck := _neck(n)
			_heads.append({ "p": neck, "v": Vector2(_side() * -_rng.randf_range(90, 150), -_rng.randf_range(260, 360)), "rot": 0.0,
				"spin": _rng.randf_range(-5, 5) * -_side(), "t": 0.0, "n": n, "rest": false })
			_seared.append({ "n": n, "t": t })
			_glow_ring(neck, 14, 160.0, _col(0))
		"oven":
			# The brand goes into her: fire takes her rags, sparks off the blow.
			_glow_ring(tg, 22, 240.0, _col(0))
			for i in 24:
				_spawn(tg + Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-30, 30)), Vector2(_rng.randf_range(-80, 80), -_rng.randf_range(60, 220)), _rng.randf_range(0.6, 1.2), _col(i % 2), 2.0, -40.0, "ember")
		"needle":
			_hold("needle_broken")
			_glow_ring(_hand(), 16, 160.0, _col(1))
			if _world:
				_world.add_ring(_hand(), 120.0)
		"blizzard", "lids", "splinter", "feather":
			_mb_strike(beat, tg)
		"spring":
			# The blade goes through water: a splash off the far side, more on the second blow.
			var n := int(_spring().get("splash_n", 18)) * (2 if beat == "strike2" else 1)
			for i in n:
				var a := -PI * 0.5 - _side() * _rng.randf_range(0.1, 1.2)
				_spawn(tg + Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-10, 10)), Vector2.from_angle(a) * _rng.randf_range(120, 360),
					_rng.randf_range(0.6, 1.1), _col(i % 2), _rng.randf_range(2.0, 4.0), 1100.0, "drop")
			_glow_ring(tg, 10, 140.0, _col(3))
		_:
			_glow_ring(tg, 16, 200.0, _col(0))

func _burst_style() -> void:
	match String(row.get("style", "generic")):
		"moonstone":
			_hold("")
			# Bog drops fall back into the pool.
			for i in 26:
				_spawn(_body_c() + Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-50, 30)),
					Vector2(_rng.randf_range(-160, 160), -_rng.randf_range(80, 300)), 1.2, _col(2 if i % 3 else 1), _rng.randf_range(2, 4), 900.0, "drop")
		"stake":
			for i in 30:
				_spawn(_target(), Vector2.from_angle(_rng.randf_range(-PI, 0)) * _rng.randf_range(40, 180), 1.6, _col(i % 2), 2.0, 120.0, "ember")
		"effigy":
			# Snow turns to rain; snowdrops come up around the burnt effigy.
			for i in 40:
				_spawn(_boss_pos + Vector2(_rng.randf_range(-360, 360), -_rng.randf_range(260, 520)), Vector2(_rng.randf_range(-10, 10), _rng.randf_range(260, 420)),
					1.6, Color(_col(2), 0.6), 1.5, 300.0, "rain")
			_sprouts.clear()
			var gy := boss.ground() if boss else _boss_pos.y
			var c := _effigy_pos().x
			var n := int(row.get("sprouts_n", 8))
			for i in n:
				var off := (float(i) - (n - 1) / 2.0) / maxf((n - 1) / 2.0, 1.0)
				_sprouts.append({ "x": c + off * _hh() * 2.4 + _rng.randf_range(-10, 10), "y": gy, "k": -0.15 * absf(off) * 4.0 - 0.2,
					"s": lerpf(1.0, 0.6, absf(off)) * _rng.randf_range(0.85, 1.1) })
		"heads":
			_hold("")
			for i in 24:
				_spawn(_body_c() + Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-60, 40)), Vector2.from_angle(_rng.randf_range(-PI, 0)) * _rng.randf_range(30, 140),
					1.4, _col(i % 2), 2.0, -30.0, "ember")
		"oven":
			_hold("")
			# Soot and smoke go up the chimney of the sky; her crows scatter.
			for i in 40:
				_spawn(_body_c() + Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-60, 40)), Vector2(_rng.randf_range(-40, 40), -_rng.randf_range(40, 140)),
					_rng.randf_range(1.2, 2.2), Color(_col(2), 0.8), _rng.randf_range(3.0, 6.0), -20.0, "dust")
			for i in 12:
				var pt := { "p": _body_c() + Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-50, 10)), "v": Vector2(_rng.randf_range(-260, 260), -_rng.randf_range(120, 300)),
					"life": _rng.randf_range(1.4, 2.2), "max": 2.2, "col": _col(3), "r": _rng.randf_range(7.0, 11.0), "g": 200.0, "kind": "leaf", "rot": _rng.randf() * TAU }
				parts.append(pt)
		"blizzard", "lids", "splinter", "feather":
			_mb_burst()
		"spring":
			# He is water: the body bursts upward and falls back as rain.
			_spring_t = t
			for i in int(_spring().get("burst_n", 60)):
				var at := _boss_pos + Vector2(_rng.randf_range(-_bw() * 0.4, _bw() * 0.4), -_rng.randf_range(0.0, _bh() * 0.8))
				_spawn(at, Vector2(_rng.randf_range(-220, 220), -_rng.randf_range(200, 620)), _rng.randf_range(0.9, 1.6),
					_col(1 if i % 3 == 0 else 0), _rng.randf_range(2.0, 4.5), 1200.0, "drop")
			if _world:
				_world.add_ring(_boss_pos + Vector2(0, -_bh() * 0.3), 160.0)
		"needle":
			# The broken needle stays in the fist to the end (_finish lets go).
			for i in 90:
				var at := _boss_pos + Vector2(_rng.randf_range(-40, 40), -_rng.randf_range(0, _bh() * 0.7))
				_spawn(at, Vector2(_side() * -_rng.randf_range(20, 90), -_rng.randf_range(0, 40)), _rng.randf_range(1.0, 2.2), _col(2 if i % 3 else 3), _rng.randf_range(1.5, 3.0), 160.0, "dust")

func _tick_style(dt: float) -> void:
	var style := String(row.get("style", "generic"))
	var beats: Dictionary = row.get("beats", {})
	var prop_t := float(beats.get("prop", 0.5))
	var strike := float(beats.get("strike", 2.0))
	var p := _hero()
	match style:
		"moonstone":
			# Hold the stone up to the eye and look at her through the hole.
			if t >= prop_t and t < float(beats.get("burst", strike + 0.2)):
				_aim(lerpf(0.0, -0.25, clampf((t - prop_t) / 0.6, 0.0, 1.0)))
		"oven":
			if t >= prop_t and t < strike:
				# The brand high over the shoulder, brought down onto her before the blow.
				var k := clampf((t - (strike - 0.5)) / 0.45, 0.0, 1.0)
				var to := _target() - _hand()
				# The brand lies flame forward (+x) like the stake: up over the
				# shoulder, then the flame turns onto her.
				_aim(lerpf(deg_to_rad(-30.0), atan2(to.y, absf(to.x)), k * k))
				if _rng.randf() < dt * 10.0:
					_spawn(_held_point(Vector2(0.95, 0.5)), Vector2(_rng.randf_range(-10, 10), -_rng.randf_range(30, 60)), 0.8, _col(_rng.randi() % 2), 1.6, -20.0, "ember")
		"stake":
			if t >= prop_t and t < strike:
				# Low at the hip, tip up; turns toward the eye before the blow.
				var k := clampf((t - (strike - 0.6)) / 0.5, 0.0, 1.0)
				var to := _target() - _hand()
				var aim := atan2(to.y, absf(to.x))
				_aim(lerpf(deg_to_rad(-20.0), aim, k * k))
				if _rng.randf() < dt * 5.0:
					_spawn(_held_point(Vector2(0.97, 0.5)), Vector2(_rng.randf_range(-10, 10), -_rng.randf_range(20, 50)), 1.0, _col(0), 1.5, -20.0, "ember")
		"effigy":
			if t >= strike and t < float(beats.get("end", 5.0)) - 1.0 and _rng.randf() < dt * 14.0:
				var e := _effigy_pos()
				_spawn(e + Vector2(_rng.randf_range(-16, 16), -_rng.randf_range(10, _effigy_h() * _burn_k())), Vector2(_rng.randf_range(-12, 12), -_rng.randf_range(40, 90)),
					0.8, _col(_rng.randi() % 2), 2.0, -30.0, "ember")
			if t < float(beats.get("burst", 2.2)) and _rng.randf() < dt * 18.0:
				_spawn(_boss_pos + Vector2(_rng.randf_range(-380, 380), -_rng.randf_range(240, 460)), Vector2(_rng.randf_range(-20, 20), _rng.randf_range(50, 90)), 3.0, Color(_col(2), 0.7), 1.6, 0.0, "flake")
		"heads":
			if p and _rng.randf() < dt * 6.0:
				_spawn(_torch_flame(), Vector2(_rng.randf_range(-8, 8), -_rng.randf_range(30, 60)), 0.6, _col(_rng.randi() % 2), 1.5, -20.0, "ember")
		"needle":
			if _needle_t > 0.0 and t >= _needle_t and _held == "egg_cracked":
				_hold("needle")
		"blizzard", "lids", "splinter", "feather":
			_mb_tick(dt, prop_t)
		"spring":
			# Water runs off him from the first beat until he bursts.
			if t >= prop_t and _spring_t < 0.0 and _rng.randf() < dt * float(_spring().get("drip_rate", 14)):
				var at := _boss_pos + Vector2(_rng.randf_range(-_bw() * 0.35, _bw() * 0.35), -_rng.randf_range(_bh() * 0.15, _bh() * 0.7))
				_spawn(at, Vector2(_rng.randf_range(-15, 15), _rng.randf_range(0, 40)), 0.9, _col(_rng.randi() % 2), _rng.randf_range(1.5, 2.5), 900.0, "drop")
	for hd: Dictionary in _heads:
		hd.t = float(hd.t) + dt
		if bool(hd.rest):
			continue
		var v: Vector2 = hd.v
		v.y += 1500.0 * dt
		var np: Vector2 = hd.p + v * dt
		var gy := boss.ground() if boss else _boss_pos.y
		if np.y >= gy:
			# Lands on its side and stays.
			np.y = gy
			hd.rest = true
			hd.rot = 0.0
		else:
			hd.rot = float(hd.rot) + float(hd.spin) * dt
		hd.v = v
		hd.p = np
	for s: Dictionary in _sprouts:
		s.k = minf(1.0, float(s.k) + dt * 0.8)

func _tick_parts(dt: float) -> void:
	var gy := boss.ground() if boss and is_instance_valid(boss) else _floor_y
	for pt: Dictionary in parts:
		pt.life = float(pt.life) - dt
		var v: Vector2 = pt.v
		v.y += float(pt.g) * dt
		if String(pt.kind) in ["dust", "chip"]:
			v.x *= pow(0.4, dt)
		elif String(pt.kind) == "leaf" and np_rest(pt, gy):
			pass
		elif String(pt.kind) == "leaf":
			# Leaves and feathers sway and fall slowly (air drag, a side drift).
			v.x = v.x * pow(0.5, dt) + sin(float(pt.life) * 5.0 + float(pt.r) * 3.0) * 90.0 * dt
			v.y = minf(v.y, 110.0)
			pt.rot = float(pt.get("rot", 0.0)) + v.x * 0.01 * dt * 6.0
		var np: Vector2 = (pt.p as Vector2) + v * dt
		# Dust, chips, drops, leaves and feathers settle on the floor instead of falling through.
		if String(pt.kind) in ["dust", "chip", "drop", "leaf"] and np.y > gy:
			np.y = gy
			v = Vector2.ZERO
		pt.v = v
		pt.p = np
	parts.assign(parts.filter(func(pt: Dictionary) -> bool: return float(pt.life) > 0.0))

func _spawn(at: Vector2, v: Vector2, life: float, c: Color, r: float, g: float, kind: String) -> void:
	if parts.size() >= 320:
		return
	parts.append({ "p": at, "v": v, "life": life, "max": life, "col": c, "r": r, "g": g, "kind": kind })

## A small burst of glowing sparks at `at` (the contact point of a blow).
func _glow_ring(at: Vector2, n: int, speed: float, c: Color) -> void:
	for i in n:
		var a := TAU * float(i) / float(n) + _rng.randf_range(-0.2, 0.2)
		_spawn(at, Vector2.from_angle(a) * speed * _rng.randf_range(0.4, 1.0), _rng.randf_range(0.3, 0.6), c, _rng.randf_range(1.5, 2.5), 220.0, "spark")

# ---------------- geometry ----------------

func _col(i: int) -> Color:
	var cs: Array = row.get("colors", ["#ffffff"])
	return Color(String(cs[clampi(i, 0, cs.size() - 1)]))

## -1 when the hero stands left of the boss, +1 right.
## Pure: where the hero stands for the finisher, `side` (-1 / +1) of a boss
## at `boss_x` that is `bw` wide, stand_k hero heights `hh` from its edge.
## With a room width (> 0) the mark stays STAND_MARGIN inside it: the other
## side when that one has room, else clamped (Горыныч, a giant wider than half
## his 1280 px arena, put the hero at x 1494 under the floor; balance pass 6).
static func stand_x(boss_x: float, side: float, bw: float, hh: float, stand_k: float, room_w: float) -> float:
	var off := bw * 0.5 + hh * stand_k
	var x := boss_x + side * off
	if room_w <= 0.0:
		return x
	var lo := STAND_MARGIN
	var hi := room_w - STAND_MARGIN
	if x < lo or x > hi:
		var other := boss_x - side * off
		if other >= lo and other <= hi:
			return other
	return clampf(x, lo, hi)

func _side() -> float:
	return -1.0 if _hero_from < _boss_pos.x else 1.0

## Drawn height of the hero, world px (the measure of every prop).
func _hh() -> float:
	var p := _hero()
	return p.drawn_height() if p else 107.0

func _bh() -> float:
	return boss.h * _vk() if boss else 220.0

func _bw() -> float:
	return boss.w if boss else 120.0

func _body_c() -> Vector2:
	return _boss_pos + Vector2(0, -_bh() * 0.35)

## The point a blow lands on (the kneeling boss's face, eye or chest): the
## row's `target` [x, y] in world px from the boss's feet, x toward the hero.
func _target() -> Vector2:
	var tg: Array = row.get("target", [0, -_bh() * 0.5])
	return _boss_pos + Vector2(float(tg[0]) * _side(), float(tg[1])) * _vk()

## БС-2: the boss's drawn scale (targets in finishers.json are for scale 1).
func _vk() -> float:
	return boss.vis_scale if boss and is_instance_valid(boss) else 1.0

## Neck of head n (Горыныч), from the row's `necks` like `target`.
func _neck(n: int) -> Vector2:
	var ns: Array = row.get("necks", [[0, -170], [-30, -180], [30, -165]])
	var a: Array = ns[clampi(n, 0, ns.size() - 1)]
	return _boss_pos + Vector2(float(a[0]) * _side(), float(a[1]))

## The hero's real weapon fist in world space.
func _hand() -> Vector2:
	var p := _hero()
	if p == null:
		return _boss_pos
	return p.position + p.weapon_hand()

## Горыныч: the torch in the hero's far hand (behind the body).
func _torch_base() -> Vector2:
	var p := _hero()
	if p == null:
		return _boss_pos
	return p.position + Vector2(-float(p.face) * _hh() * 0.14, -_hh() * 0.4)

## The torch in the far hand leans back over the shoulder, so it shows past the body.
func _torch_tilt() -> float:
	return -float(_hero().face if _hero() else 1) * 0.42

func _torch_flame() -> Vector2:
	var h := _hh() * float((row.get("hold", {}) as Dictionary).get("torch", {}).get("h_k", 0.5))
	return _torch_base() + Vector2(0, -h * 0.66).rotated(_torch_tilt())

## Морена: where the effigy stands (planted between the hero and her).
func _effigy_pos() -> Vector2:
	var gy := boss.ground() if boss else _boss_pos.y
	return Vector2(_boss_pos.x + _side() * (_bw() * 0.5 + _hh() * 0.15), gy)

func _effigy_h() -> float:
	return _hh() * float((row.get("hold", {}) as Dictionary).get("effigy", {}).get("h_k", 0.95))

## Share of the effigy on fire (0 before the strike, 1 when it burns whole).
func _burn_k() -> float:
	return clampf((t - _burn_t) / 0.7, 0.0, 1.0) if _burn_t >= 0.0 else 0.0

# ---------------- mini-boss finishers (Метелица, Вий, Леший, Соловей) ----------------
# design/narrative/boss-finishers.md: each Хозяин места leaves the way he is made
# of — snow, stone and a shut eye, wood and leaves, feathers and a broken whistle.

func _fx() -> Dictionary:
	return row.get("fx", {})

## True for a leaf already lying on the floor (it stays put).
func np_rest(pt: Dictionary, gy: float) -> bool:
	return (pt.p as Vector2).y >= gy - 0.5 and (pt.v as Vector2) == Vector2.ZERO

## A spray of `n` bits of `kind` from `at`, thrown away from the hero.
func _spray(at: Vector2, n: int, speed: Vector2, cols: Array[int], r: Vector2, g: float, kind: String, life: Vector2 = Vector2(0.7, 1.3)) -> void:
	for i in n:
		var a := -PI * 0.5 - _side() * _rng.randf_range(0.0, 1.3)
		var pt_v := Vector2.from_angle(a) * _rng.randf_range(speed.x, speed.y)
		_spawn(at + Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-8, 8)), pt_v, _rng.randf_range(life.x, life.y),
			_col(cols[i % cols.size()]), _rng.randf_range(r.x, r.y), g, kind)
		if kind == "leaf":
			parts[parts.size() - 1]["rot"] = _rng.randf_range(0.0, TAU)

func _mb_strike(beat: String, tg: Vector2) -> void:
	var n := int(_fx().get("chips_n", 14)) * (2 if beat == "strike2" else 1)
	match String(row.get("style", "")):
		"blizzard":
			_spray(tg, n, Vector2(140, 380), [3, 0], Vector2(2.0, 3.5), 900.0, "chip")
			_glow_ring(tg, 12, 160.0, _col(3))
		"lids":
			_spray(tg, n, Vector2(120, 320), [1, 2], Vector2(2.0, 3.5), 1000.0, "chip")
			_glow_ring(tg, 12, 180.0, _col(0))
			if beat == "strike2":
				# His own lids (the slabs the imps hold up) drop: dust off the floor
				# where they land, and the slit of light between them shuts.
				_lid_t = t
				var gy := boss.ground() if boss else _boss_pos.y
				for i in 26:
					_spawn(Vector2(_boss_pos.x + _side() * _bw() * _rng.randf_range(0.0, 0.5), gy - 4.0),
						Vector2(_side() * _rng.randf_range(40, 220), -_rng.randf_range(20, 120)), _rng.randf_range(0.8, 1.5), _col(1 if i % 2 else 2), _rng.randf_range(2.0, 3.5), 200.0, "dust")
		"splinter":
			_spray(tg, n, Vector2(140, 360), [1, 2], Vector2(2.0, 3.5), 1000.0, "chip")
			_spray(tg, n / 2, Vector2(60, 200), [0, 1], Vector2(5.0, 8.0), 140.0, "leaf", Vector2(1.6, 2.6))
			_glow_ring(tg, 8, 120.0, _col(3))
		"feather":
			_spray(tg, n, Vector2(80, 260), [0, 1], Vector2(6.0, 10.0), 120.0, "leaf", Vector2(1.8, 2.8))
			_glow_ring(tg, 8, 120.0, _col(3))

func _mb_burst() -> void:
	_mb_t = t
	var n := int(_fx().get("burst_n", 70))
	var c := _body_c()
	match String(row.get("style", "")):
		"blizzard":
			# She comes apart into a whirl: snow spins out and up, then drifts down.
			for i in n:
				var a := TAU * float(i) / float(n) + _rng.randf_range(-0.2, 0.2)
				var rad := _rng.randf_range(0.1, 0.5) * _bw()
				var at := c + Vector2(cos(a) * rad, sin(a) * rad * 1.6)
				var tang := Vector2(-sin(a), cos(a)) * _rng.randf_range(160, 320)
				_spawn(at, tang + Vector2(cos(a), -0.6) * _rng.randf_range(60, 200), _rng.randf_range(1.4, 2.4),
					Color(_col(0 if i % 3 else 3), 0.9), _rng.randf_range(1.5, 3.0), 70.0, "flake")
		"lids":
			# The light goes out; he crumbles to dust and stones.
			for i in n:
				var at := _boss_pos + Vector2(_rng.randf_range(-_bw() * 0.45, _bw() * 0.45), -_rng.randf_range(0.0, _bh() * 0.8))
				_spawn(at, Vector2(_rng.randf_range(-60, 60), -_rng.randf_range(0, 50)), _rng.randf_range(1.0, 2.2),
					_col(2 if i % 3 else 1), _rng.randf_range(1.5, 3.0), 260.0, "dust")
			_spray(c, 18, Vector2(80, 260), [1, 2], Vector2(3.0, 5.0), 1100.0, "chip")
		"splinter":
			# A gust of leaves where he knelt, chips falling under it.
			for i in n:
				var a := _rng.randf_range(-PI, 0.0)
				_spawn(c + Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-50, 40)), Vector2.from_angle(a) * _rng.randf_range(80, 320),
					_rng.randf_range(1.8, 3.0), _col(0 if i % 3 else 3), _rng.randf_range(5.0, 9.0), 120.0, "leaf")
				parts[parts.size() - 1]["rot"] = _rng.randf_range(0.0, TAU)
			_spray(c, 20, Vector2(100, 280), [1, 2], Vector2(2.0, 4.0), 1000.0, "chip")
		"feather":
			for i in n:
				var a := _rng.randf_range(-PI, 0.0)
				_spawn(c + Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-50, 40)), Vector2.from_angle(a) * _rng.randf_range(60, 280),
					_rng.randf_range(2.2, 3.2), _col(i % 2), _rng.randf_range(6.0, 11.0), 100.0, "leaf")
				parts[parts.size() - 1]["rot"] = _rng.randf_range(0.0, TAU)
	if _world:
		_world.add_ring(c, 150.0)

func _mb_tick(dt: float, prop_t: float) -> void:
	if t < prop_t or _mb_t >= 0.0:
		return
	var c := _body_c()
	match String(row.get("style", "")):
		"blizzard":
			# Snow circles her ever faster until she bursts.
			if _rng.randf() < dt * float(_fx().get("whirl_rate", 40)):
				var a := _rng.randf_range(0.0, TAU)
				var rad := _bw() * _rng.randf_range(0.45, 0.75)
				var at := c + Vector2(cos(a) * rad, sin(a) * rad * 0.9)
				_spawn(at, Vector2(-sin(a), cos(a) * 0.6) * _rng.randf_range(160, 260) * -_side(), 0.8, Color(_col(0), 0.8), _rng.randf_range(1.2, 2.2), 0.0, "flake")
		"splinter":
			if _rng.randf() < dt * 5.0:
				_spawn(c + Vector2(_rng.randf_range(-_bw() * 0.4, _bw() * 0.4), -_bh() * 0.3), Vector2(_rng.randf_range(-20, 20), 10.0), 2.4, _col(0), _rng.randf_range(5.0, 7.0), 80.0, "leaf")
		"feather":
			if _rng.randf() < dt * 4.0:
				_spawn(c + Vector2(_rng.randf_range(-_bw() * 0.4, _bw() * 0.4), -_bh() * 0.2), Vector2(_rng.randf_range(-20, 20), 10.0), 2.4, _col(1), _rng.randf_range(6.0, 9.0), 70.0, "leaf")

## How open Вий's eye is: half open while he kneels, shut fast on strike2, 0 after.
func _eye_open() -> float:
	if _lid_t < 0.0:
		return 0.45 + 0.08 * sin(_anim * 3.0)
	return clampf(1.0 - (t - _lid_t) / 0.12, 0.0, 1.0) * 0.45

func _mb_draw(gy: float, end: float) -> void:
	var fade := clampf((end + 0.2 - t) / 1.0, 0.0, 1.0)
	var since := t - _mb_t if _mb_t >= 0.0 else -1.0
	match String(row.get("style", "")):
		"blizzard":
			if since > 0.3:
				# The drift she leaves, growing as the snow settles.
				var k := clampf((since - 0.3) / 1.2, 0.0, 1.0)
				var w := _bw() * float(_fx().get("drift_w_k", 1.5)) * (1.0 - pow(1.0 - k, 2.0))
				_ellipse(Vector2(_boss_pos.x, gy + 2.0), w * 0.5, w * 0.12, Color(_col(0), 0.85 * fade))
				_ellipse(Vector2(_boss_pos.x - w * 0.12, gy - w * 0.03), w * 0.26, w * 0.07, Color(_col(1), 0.45 * fade))
		"lids":
			if since > 0.2:
				var k2 := clampf((since - 0.2) / 1.2, 0.0, 1.0)
				_ellipse(Vector2(_boss_pos.x, gy + 2.0), _bw() * 0.6 * k2, _bw() * 0.08 * k2, Color(_col(2), 0.9 * fade))
		"splinter":
			if since > 0.1:
				# A stump stays where he knelt, and a sprout comes up from it.
				var k3 := clampf((since - 0.1) / 0.5, 0.0, 1.0)
				var sw := _bw() * float(_fx().get("stump_w_k", 0.5))
				var sh := _hh() * 0.32 * k3
				var bark := Color(_col(2), fade)
				if sh >= 1.0:  # a flat stump has no area to fill
					PaintFx.colored_polygon(self, PackedVector2Array([Vector2(_boss_pos.x - sw * 0.62, gy), Vector2(_boss_pos.x - sw * 0.5, gy - sh),
					Vector2(_boss_pos.x + sw * 0.5, gy - sh), Vector2(_boss_pos.x + sw * 0.62, gy)]), bark)
				_ellipse(Vector2(_boss_pos.x, gy - sh), sw * 0.5, sw * 0.14, Color(_col(1).lightened(0.25), fade))
				_ellipse_ring(Vector2(_boss_pos.x, gy - sh), sw * 0.3, sw * 0.08, Color(_col(2), 0.8 * fade), 1.5)
				var k4 := clampf((since - 0.9) / 1.0, 0.0, 1.0)
				if k4 > 0.0:
					var base := Vector2(_boss_pos.x + sw * 0.15, gy - sh)
					var tip := base + Vector2(sin(_anim * 2.0) * 3.0, -_hh() * 0.22 * k4)
					PaintFx.line(self, base, tip, Color(_col(0).darkened(0.3), fade), 3.0, true)
					for sgn in [-1.0, 1.0]:
						var lb := base.lerp(tip, 0.7)
						var lt := lb + Vector2(sgn * _hh() * 0.09 * k4, -_hh() * 0.04 * k4)
						var nn := (lt - lb).orthogonal() * 0.35
						if lb.distance_to(lt) < 4.0:
							continue  # a leaf of a pixel or two is not drawn: it cannot be triangulated
						PaintFx.colored_polygon(self, PackedVector2Array([lb, lb.lerp(lt, 0.5) + nn, lt, lb.lerp(lt, 0.5) - nn]), Color(_col(0), fade))
		"feather":
			pass

func _mb_glow(burst: float, end: float) -> void:
	var hh := _hh()
	var hit := clampf(1.0 - _impact_t / 0.35, 0.0, 1.0)
	if hit > 0.0 and t < burst:
		_dot(_impact_at, hh * (0.1 + 0.22 * hit), Color(_col(3), 0.3 * hit))
	var since := t - _mb_t if _mb_t >= 0.0 else -1.0
	match String(row.get("style", "")):
		"blizzard":
			var k := clampf(1.0 - since / 1.2, 0.0, 1.0) if since >= 0.0 else 0.4
			_dot(_body_c(), hh * (0.6 + 0.6 * (1.0 - k)), Color(_col(3), 0.12 * k + (0.08 if since < 0.0 else 0.0)))
		"lids":
			# The eye under the lids: a red slit that narrows to nothing.
			var o := _eye_open() * boss_alpha
			if o > 0.01:
				var e := _target()
				var ew := _bw() * float(_fx().get("eye_w_k", 0.42))
				var d := Atmosphere.dot()
				_glow.draw_texture_rect(d, Rect2(e - Vector2(ew * 0.55, ew * o * 0.6), Vector2(ew * 1.1, ew * o * 1.2)), false, Color(_col(0), 0.9))
				_dot(e, hh * 0.5 * o / 0.45, Color(_col(0), 0.18))
			elif _lid_t >= 0.0 and t - _lid_t < 0.5:
				# The last of the light squeezed out at the seam.
				var k5 := 1.0 - (t - _lid_t) / 0.5
				_dot(_target(), hh * 0.3 * k5, Color(_col(3), 0.5 * k5))
		"feather":
			# The whistle shakes the air in rings from his beak; at the burst it breaks.
			var beak := _target()
			if since < 0.0 and t > float(row.get("beats", {}).get("prop", 0.35)):
				# Arcs open toward the hero (he whistles at him).
				var a0 := -PI * 0.4 if _side() > 0.0 else PI * 0.6
				for i in 3:
					var rk := fmod(_anim * 1.4 + i / 3.0, 1.0)
					PaintFx.arc(_glow, beak, hh * (0.1 + 0.6 * rk), a0, a0 + PI * 0.8, 16, Color(_col(3), 0.35 * (1.0 - rk)), 2.0, true)
			elif since >= 0.0 and since < 1.2:
				for i in 3:
					var rk2 := clampf(since / 1.2 + i * 0.12, 0.0, 1.0)
					PaintFx.arc(_glow, beak, hh * (0.3 + 2.2 * rk2), 0.0, TAU, 40, Color(_col(3), 0.4 * (1.0 - rk2)), 3.0 - i, true)

func _mb_light(out: Array[Vector4], end: float) -> void:
	var hh := _hh()
	match String(row.get("style", "")):
		"lids":
			var o := _eye_open() * boss_alpha
			if o > 0.01:
				out.append(Vector4(_target().x, _target().y, hh * 1.2, 0.5 * o / 0.45))
		"blizzard":
			out.append(Vector4(_body_c().x, _body_c().y, hh * 1.2, 0.25 * clampf((end - t) / 1.5, 0.0, 1.0)))

# ---------------- Водяной: the spring (style spring) ----------------

func _spring() -> Dictionary:
	return row.get("spring", {})

## The water column's height share: up fast, then it falls back (0..1..0).
func _column_k() -> float:
	if _spring_t < 0.0:
		return 0.0
	var u := clampf((t - _spring_t) / maxf(float(_spring().get("column_time", 0.9)), 0.05), 0.0, 1.0)
	return sin(u * PI) * (1.0 - u * 0.3)

## The puddle's spread (0..1) from the burst.
func _puddle_k() -> float:
	if _spring_t < 0.0:
		return 0.0
	var u := clampf((t - _spring_t - 0.15) / 0.8, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, 3.0)

## The puddle fades out over the last second of the scene.
func _puddle_a(end: float) -> float:
	return clampf((end + 0.2 - t) / 1.0, 0.0, 1.0)

## The column of water where he knelt and the puddle he leaves, on the world layer.
func _draw_spring(gy: float, end: float) -> void:
	var sp := _spring()
	var ck := _column_k()
	var x := _boss_pos.x
	if ck > 0.01:
		var h := _bh() * float(sp.get("column_h_k", 1.25)) * ck
		var w := _bw() * (0.55 - 0.2 * ck)
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		# A wobbling column, wide at the foot, a rounded crown on top.
		var n := 10
		for i in n + 1:
			var v := float(i) / n
			var wob := sin(_anim * 22.0 + v * 7.0) * w * 0.08
			pts.append(Vector2(x - w * (1.0 - 0.45 * v) * 0.5 + wob, gy - h * v))
			cols.append(Color(_col(1), 0.75))
		for i in range(n, -1, -1):
			var v := float(i) / n
			var wob := sin(_anim * 19.0 + v * 6.0 + 1.3) * w * 0.08
			pts.append(Vector2(x + w * (1.0 - 0.45 * v) * 0.5 + wob, gy - h * v))
			cols.append(Color(_col(0), 0.55))
		draw_polygon(pts, cols)
		PaintFx.circle(self, Vector2(x, gy - h), w * 0.32, Color(_col(0), 0.6))
		# Light running down the middle of the water.
		PaintFx.line(self, Vector2(x - w * 0.08, gy - h * 0.95), Vector2(x - w * 0.12, gy - 4.0), Color(_col(3), 0.45), maxf(2.0, w * 0.06))
	var pk := _puddle_k()
	var pa := _puddle_a(end)
	if pk > 0.0 and pa > 0.0:
		var pw := _bw() * float(sp.get("puddle_w_k", 1.7)) * pk
		var ph := pw * 0.09
		_ellipse(Vector2(x, gy - 2.0), pw * 0.5, ph, Color(_col(2), 0.85 * pa))
		_ellipse(Vector2(x - pw * 0.08, gy - 3.0), pw * 0.36, ph * 0.55, Color(_col(1), 0.55 * pa))
		# Rings spread over the water.
		for i in 3:
			var rk := fmod((t - _spring_t) * 0.9 + i / 3.0, 1.0)
			_ellipse_ring(Vector2(x, gy - 2.0), pw * 0.5 * rk, ph * rk, Color(_col(3), 0.5 * (1.0 - rk) * pa), 2.0)

func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	if rx < 2.0 or ry < 2.0:
		return  # a shape a pixel or two across: nothing to fill (it cannot be triangulated)
	var pts := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	PaintFx.colored_polygon(self, pts, col)

func _ellipse_ring(c: Vector2, rx: float, ry: float, col: Color, wdt: float) -> void:
	if rx < 2.0:
		return
	var pts := PackedVector2Array()
	for i in 29:
		var a := TAU * i / 28.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	PaintFx.polyline(self, pts, col, wdt, true)

# ---------------- drawing ----------------

func _texture(key: String) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	var path := String(row.get(key, ""))
	var tx: Texture2D = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null
	_tex[key] = tx
	return tx

## Draws texture `key` on `ci` with its bottom centre at `at`, `hgt` px tall, or false.
func _sprite_on(ci: CanvasItem, key: String, at: Vector2, hgt: float, rot: float = 0.0, a: float = 1.0, flip: bool = false, tint: Color = Color.WHITE) -> bool:
	var tx := _texture(key)
	if tx == null or hgt <= 0.0:
		return false
	var s := hgt / maxf(float(tx.get_height()), 1.0)
	var sz := Vector2(tx.get_width(), tx.get_height()) * s
	ci.draw_set_transform(at, rot, Vector2(-1.0 if flip else 1.0, 1.0))
	ci.draw_texture_rect(tx, Rect2(Vector2(-sz.x / 2.0, -sz.y), sz), false, Color(tint, a * tint.a))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

## Soft glow dot on the additive layer.
func _dot(at: Vector2, r: float, c: Color) -> void:
	var d := Atmosphere.dot()
	_glow.draw_texture_rect(d, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, c)

## World layer (under the overlays, lit like the hero and the boss): props on
## the ground, the stuck stake, the effigy, heads, slime, dust, sprouts, drops.
func _draw() -> void:
	if state != "play":
		_draw_parts(false)
		return
	var beats: Dictionary = row.get("beats", {})
	var strike := float(beats.get("strike", 2.0))
	var burst := float(beats.get("burst", strike + 0.2))
	var end := float(beats.get("end", 5.0))
	var flip := _side() > 0.0
	var gy := boss.ground() if boss else _boss_pos.y
	var hh := _hh()
	match String(row.get("style", "generic")):
		"moonstone":
			if t >= burst:
				# Her bog takes her: the slime pool, her own width, sinking.
				var k2 := clampf((t - burst) / 0.35, 0.0, 1.0)
				var sink := clampf((t - burst - 0.6) / 1.6, 0.0, 1.0)
				var fade := clampf((end - t) / 0.8, 0.0, 1.0)
				_sprite_on(self, "slime", Vector2(_boss_pos.x, gy + 4.0), hh * 0.45 * k2 * (1.0 - 0.8 * sink), 0.0, fade, flip)
		"stake":
			if not _stuck.is_empty():
				# The stake in the eye; it falls with her.
				var tx: Texture2D = _stuck.tex
				var s := float(_stuck.s)
				var fall := clampf((t - burst) / 0.8, 0.0, 1.0)
				var at: Vector2 = (_stuck.at as Vector2).lerp(Vector2(_boss_pos.x, gy - 6.0), fall * fall)
				var ang := float(_stuck.angle) + fall * 0.9 * _side()
				draw_set_transform(at, ang, Vector2(s, s * float(_stuck.face)))
				draw_texture(tx, -Vector2(float(_stuck.tip_u) * tx.get_width(), tx.get_height() * 0.5))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"effigy":
			if _effigy_t >= 0.0 and t < end:
				# Planted between them: it drops from the hero's shoulder into the snow.
				var pk := clampf((t - _effigy_t) / 0.35, 0.0, 1.0)
				var e := _effigy_pos()
				var from := (_hero().position if _hero() else e) + Vector2(0, -hh * 0.2)
				var at := from.lerp(e, pk * pk)
				var a := clampf((end - 0.2 - t) / 1.0, 0.0, 1.0)
				_sprite_on(self, "effigy", at, _effigy_h(), 0.0, a, flip)
				if _burn_t >= 0.0:
					# Fire climbs the straw from the hem: the burnt art shown from the bottom up.
					var tx := _texture("effigy_burn")
					if tx:
						var bk := _burn_k()
						var sc := _effigy_h() / float(tx.get_height())
						var sz := Vector2(tx.get_width(), tx.get_height()) * sc
						var src := Rect2(0, tx.get_height() * (1.0 - bk), tx.get_width(), tx.get_height() * bk)
						draw_set_transform(at, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
						draw_texture_rect_region(tx, Rect2(-sz.x / 2.0, -sz.y * bk, sz.x, sz.y * bk), src, Color(1, 1, 1, a))
						draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			for s: Dictionary in _sprouts:
				var k4 := clampf(float(s.k), 0.0, 1.0)
				if k4 > 0.0:
					_sprite_on(self, "sprouts", Vector2(float(s.x), float(s.y) + 3.0), hh * 0.24 * float(s.s) * k4)
		"heads":
			for hd: Dictionary in _heads:
				var ha := clampf((end - t) / 0.8, 0.0, 1.0)
				var key := "head%d" % (int(hd.n) + 1)
				if _texture(key) == null:
					key = "head"
				# Same size as a head on the boss's sprite; lies on its side once landed.
				_sprite_on(self, key, (hd.p as Vector2) + Vector2(0, 2), hh * float(row.get("head_h_k", 0.22)), float(hd.rot), ha, flip)
		"blizzard", "lids", "splinter", "feather":
			_mb_draw(gy, end)
		"spring":
			if _spring_t >= 0.0:
				_draw_spring(gy, end)
		"needle":
			if t >= burst:
				var k9 := clampf((t - burst) / 1.4, 0.0, 1.0)
				var da := clampf((end + 0.4 - t) / 0.8, 0.0, 1.0)
				_sprite_on(self, "dust", Vector2(_boss_pos.x, gy + 4.0), hh * 0.32 * k9, 0.0, da, flip)
	_draw_parts(false)

## Glow layer (additive, over the room layer): only what gives light.
func _draw_glow() -> void:
	if state != "play":
		return
	var beats: Dictionary = row.get("beats", {})
	var strike := float(beats.get("strike", 2.0))
	var burst := float(beats.get("burst", strike + 0.2))
	var end := float(beats.get("end", 5.0))
	var hh := _hh()
	var fl := 0.85 + 0.15 * sin(_anim * 17.0)
	match String(row.get("style", "generic")):
		"moonstone":
			if _held == "prop":
				var hole := _held_point(Vector2(0.5, 0.62))
				_dot(hole, hh * 0.04, Color(_col(3), 0.5))
				if t >= strike - 0.8 and t < burst + 0.5:
					# A thin cold ray from the hole to her face, widening on the blow.
					var k := clampf((t - (strike - 0.8)) / 0.6, 0.0, 1.0) * clampf((burst + 0.5 - t) / 0.5, 0.0, 1.0)
					var wide := 1.0 + 2.5 * clampf(1.0 - absf(t - strike) / 0.3, 0.0, 1.0)
					var tg := _target()
					var n := (tg - hole).orthogonal().normalized()
					var w0 := 1.5
					var w1 := hh * 0.05 * wide
					PaintFx.colored_polygon(_glow, PackedVector2Array([hole + n * w0, hole - n * w0, tg - n * w1, tg + n * w1]), Color(_col(3), 0.16 * k))
					_dot(tg, hh * 0.18 * wide, Color(_col(3), 0.18 * k))
		"stake":
			if _held == "prop":
				var tip := _held_point(Vector2(0.97, 0.5))
				_dot(tip, hh * 0.05 * fl, Color(_col(0), 0.7))
				_dot(tip, hh * 0.12, Color(_col(2), 0.18))
			elif not _stuck.is_empty() and t < burst + 0.4:
				var k := clampf(1.0 - (t - strike) / 1.2, 0.0, 1.0)
				_dot(_target(), hh * (0.06 + 0.12 * k), Color(_col(0), 0.25 + 0.5 * k))
		"effigy":
			if _held == "torch":
				var f := _held_point(Vector2(0.5, 0.15))
				_dot(f, hh * 0.07 * fl, Color(_col(0), 0.55))
				_dot(f, hh * 0.16, Color(_col(1), 0.12))
			if _burn_t >= 0.0 and t < end - 0.3:
				var e := _effigy_pos()
				var bk := _burn_k()
				var a := clampf((end - 0.3 - t) / 1.2, 0.0, 1.0)
				for i in 4:
					_dot(e + Vector2((i - 1.5) * hh * 0.05, -_effigy_h() * bk * (0.2 + 0.2 * i)), hh * 0.14 * fl * bk, Color(_col(i % 2), 0.3 * a))
				# Flame tongues up the straw: thin flickering leaves, base wide, tip
				# swaying, the height following the burn line.
				for i in 5:
					var ph := _anim * (9.0 + i * 1.7) + i * 1.3
					var bx := e.x + (float(i) - 2.0) * hh * 0.045
					var base_y := e.y - _effigy_h() * bk * (0.15 + 0.12 * absf(float(i) - 2.0))
					var tall := _effigy_h() * (0.22 + 0.1 * sin(ph)) * bk
					var tip := Vector2(bx + sin(ph * 0.7) * hh * 0.03, base_y - tall)
					var wv := hh * 0.035 * (1.0 - 0.25 * absf(float(i) - 2.0))
					PaintFx.colored_polygon(_glow, PackedVector2Array([Vector2(bx - wv, base_y), Vector2(bx, base_y - tall * 0.45) + Vector2(-wv * 0.6, 0), tip,
						Vector2(bx, base_y - tall * 0.45) + Vector2(wv * 0.6, 0), Vector2(bx + wv, base_y)]), Color(_col(i % 2), 0.38 * a))
		"heads":
			var tf := _torch_flame()
			_dot(tf, hh * 0.06 * fl, Color(_col(0), 0.6))
			_dot(tf, hh * 0.14, Color(_col(1), 0.12))
			for s: Dictionary in _seared:
				var k6 := clampf(1.0 - (t - float(s.t)) / 2.0, 0.15, 1.0) * clampf((end - t) / 0.8, 0.0, 1.0) * boss_alpha
				_dot(_neck(int(s.n)), hh * 0.05 * k6 * fl, Color(_col(0), 0.7 * k6))
			for hd: Dictionary in _heads:
				_dot((hd.p as Vector2), hh * 0.03, Color(_col(0), 0.5 * clampf((end - t) / 0.8, 0.0, 1.0)))
		"needle":
			if _held == "egg_cracked":
				_dot(_held_point(Vector2(0.5, 0.45)), hh * 0.04, Color(_col(0), 0.5))
			elif _held == "needle":
				_dot(_held_point(Vector2(0.06, 0.5)), hh * 0.025 * fl, Color(_col(0), 0.6))
			elif _held == "needle_broken" and t < strike + 0.4:
				var k := 1.0 - clampf((t - strike) / 0.4, 0.0, 1.0)
				_dot(_hand(), hh * (0.05 + 0.2 * k), Color(_col(1), 0.7 * k))
		"blizzard", "lids", "splinter", "feather":
			_mb_glow(burst, end)
		"spring":
			# A cold gleam on each blow, then the column and the puddle's sheen.
			var hit := clampf(1.0 - _impact_t / 0.35, 0.0, 1.0)
			if hit > 0.0 and t < burst:
				_dot(_impact_at, hh * (0.1 + 0.25 * hit), Color(_col(3), 0.35 * hit))
			if _spring_t >= 0.0:
				var ck := _column_k()
				var top := _boss_pos + Vector2(0, -_bh() * float(_spring().get("column_h_k", 1.25)) * ck)
				_dot(top, hh * 0.35 * ck, Color(_col(0), 0.22 * ck))
				var pa := _puddle_a(end)
				_dot(Vector2(_boss_pos.x, (boss.ground() if boss else _boss_pos.y) - 6.0), hh * 0.5 * _puddle_k(), Color(_col(1), 0.12 * pa))
	_draw_parts(true)

## Particles: glowing kinds on the glow layer, matter (drops, dust, chips, flakes,
## rain) on the world layer.
func _draw_parts(glow: bool) -> void:
	var ci: CanvasItem = _glow if glow else self
	var d := Atmosphere.dot()
	for pt: Dictionary in parts:
		var kind := String(pt.kind)
		var lit := kind in ["spark", "ember"]
		if lit != glow:
			continue
		var k := clampf(float(pt.life) / maxf(float(pt.max), 0.01), 0.0, 1.0)
		var c: Color = pt.col
		var p: Vector2 = pt.p
		var r := float(pt.r)
		match kind:
			"spark":
				var v: Vector2 = pt.v
				PaintFx.line(ci, p, p - v.normalized() * r * 3.0, Color(c, 0.8 * k), r * 0.7)
			"ember":
				ci.draw_texture_rect(d, Rect2(p - Vector2(r, r) * 1.5, Vector2(r, r) * 3.0), false, Color(c, 0.8 * k))
			"rain":
				PaintFx.line(ci, p, p - (pt.v as Vector2).normalized() * 10.0, Color(c, c.a * k), 1.0)
			"drop", "chip":
				PaintFx.circle(ci, p, r * (0.6 + 0.4 * k), Color(c, minf(1.0, k * 2.0)))
			"flake":
				PaintFx.circle(ci, p, r, Color(c, c.a * minf(1.0, k * 2.0)))
			"leaf":
				# A leaf or a feather: a thin ellipse r long, turning as it falls.
				var a := float(pt.get("rot", 0.0))
				var ax := Vector2.from_angle(a) * r
				var ay := Vector2.from_angle(a + PI * 0.5) * r * 0.32
				PaintFx.colored_polygon(ci, PackedVector2Array([p - ax, p - ay * 0.8, p + ax, p + ay]), Color(c, c.a * minf(1.0, k * 3.0)))
			_:
				PaintFx.circle(ci, p, r * (0.6 + 0.4 * k), Color(c, 0.85 * minf(1.0, k * 2.0)))

## Back layer (behind the hero): Горыныч's torch in the far hand.
func _draw_back() -> void:
	if state != "play" or String(row.get("style", "")) != "heads":
		return
	var p := _hero()
	if p == null:
		return
	var tx := _texture("torch")
	if tx == null:
		return
	var h := _hh() * float((row.get("hold", {}) as Dictionary).get("torch", {}).get("h_k", 0.5))
	var s := h / float(tx.get_height())
	var b := _torch_base()
	_back.draw_set_transform(b, _torch_tilt(), Vector2(s * float(p.face), s))
	_back.draw_texture(tx, -Vector2(tx.get_width() * 0.5, tx.get_height() * 0.72), Color(0.8, 0.8, 0.85))
	_back.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Prompts over the kneeling boss (over the room layer, readable).
func _draw_ui() -> void:
	if state != "wait":
		return
	var font: Font = UiFont.get_font()
	# Visual audit 2026-12-02: under the kneeling boss, on the floor; over its
	# head the prompt ran into the boss's speech bubble.
	var top := _boss_pos + Vector2(0, 64.0)
	if near:
		var ok := has_item()
		if ok:
			var txt := String(row.get("prompt", "[E] Добить"))
			_ui.draw_string_outline(font, top + Vector2(-260, -26), Loc.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 520, UiFont.px(28), 7, Color(0, 0, 0, 0.95))
			_ui.draw_string(font, top + Vector2(-260, -26), Loc.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 520, UiFont.px(28), Color(1.0, 0.9, 0.6))
		else:
			# Always says what is missing; brighter for a moment after a press.
			var a := 0.75 + 0.25 * clampf(_need_t / 0.3, 0.0, 1.0)
			var txt := String((row.get("cache", {}) as Dictionary).get("need", "Нужно оружие"))
			_ui.draw_string_outline(font, top + Vector2(-300, -26), Loc.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 600, UiFont.px(24), 6, Color(0, 0, 0, 0.95 * a))
			_ui.draw_string(font, top + Vector2(-300, -26), Loc.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 600, UiFont.px(24), Color(0.8, 0.85, 1.0, a))

## Letterbox, the title and the defeat line, in screen space.
func _draw_screen() -> void:
	if state != "play":
		return
	var vs := get_viewport().get_visible_rect().size
	var beats: Dictionary = row.get("beats", {})
	var end := float(beats.get("end", 4.0))
	var bk := bar_k(t, float(row.get("bars_in", 0.35)), end)
	var bh := vs.y * float(row.get("bar_h", 0.11)) * bk
	# A light colour grade of the scene.
	var grade := Color(String(row.get("grade", "#000000")))
	PaintFx.rect(_screen, Rect2(Vector2.ZERO, vs), Color(grade, float(row.get("grade_a", 0.1)) * bk))
	# Impact frame: a short warm flash and a few thin lines around the contact only.
	var ik := 1.0 - clampf(_impact_t / float(row.get("impact_time", 0.12)), 0.0, 1.0)
	if ik > 0.0:
		var hit_c := get_viewport().get_canvas_transform() * _impact_at
		PaintFx.rect(_screen, Rect2(Vector2.ZERO, vs), Color(_col(1), 0.12 * ik))
		for i in 8:
			var a := TAU * i / 8.0 + 0.2
			var r0 := 40.0 + 10.0 * float(i % 2)
			PaintFx.line(_screen, hit_c + Vector2.from_angle(a) * r0, hit_c + Vector2.from_angle(a) * (r0 + 70.0 * ik), Color(_col(1), 0.35 * ik), 2.0)
	_draw_cine(vs, beats)
	PaintFx.rect(_screen, Rect2(0, 0, vs.x, bh), Color.BLACK)
	PaintFx.rect(_screen, Rect2(0, vs.y - bh, vs.x, bh), Color.BLACK)
	if _freeze_t > 0.0:
		_draw_freeze(vs)
	var font: Font = UiFont.get_font()
	# The title comes after the blow: the act first, then its name.
	var tin := float(row.get("title_in", 0.25))
	var hold := float(row.get("title_hold", 2.4))
	var t0 := float(beats.get("burst", 2.2))
	var ta := clampf((t - t0) / tin, 0.0, 1.0) * clampf((t0 + tin + hold - t) / tin, 0.0, 1.0)
	if ta > 0.0:
		var title := String(row.get("title", ""))
		var y := bh + vs.y * 0.1
		_screen.draw_string_outline(UiFont.title(), Vector2(0, y), Loc.t(title), HORIZONTAL_ALIGNMENT_CENTER, vs.x, UiFont.px(40), 8, Color(0, 0, 0, ta))
		_screen.draw_string(UiFont.title(), Vector2(0, y), Loc.t(title), HORIZONTAL_ALIGNMENT_CENTER, vs.x, UiFont.px(40), Color(Color("#d9bf78"), ta))
	var la := clampf((t - (end - 1.4)) / 0.3, 0.0, 1.0) * bk
	if la > 0.0 and defeat_line != "":
		var ly := vs.y - bh - vs.y * 0.05
		_screen.draw_string_outline(font, Vector2(0, ly), Loc.t("«%s»" % defeat_line), HORIZONTAL_ALIGNMENT_CENTER, vs.x, UiFont.px(26), 6, Color(0, 0, 0, la))
		_screen.draw_string(font, Vector2(0, ly), Loc.t("«%s»" % defeat_line), HORIZONTAL_ALIGNMENT_CENTER, vs.x, UiFont.px(26), Color(0.86, 0.9, 0.8, la))
	if not bool(_saved.get("scripted", false)) and t >= float(row.get("skip_after", 1.0)) and t < end:
		_screen.draw_string(font, Vector2(vs.x - 260, vs.y - bh * 0.35), Loc.t("[E] пропустить"), HORIZONTAL_ALIGNMENT_RIGHT, 240, UiFont.px(16), Color(0.8, 0.8, 0.8, 0.45 * bk))


## FinisherCine on screen: the vignette that closes in over the wind-up,
## speed lines rushing into the point of the blow while the clock is slow,
## and the blow's flash (a white core, then the boss's colour), scaled by the
## player's flash setting.
func _draw_cine(vs: Vector2, beats: Dictionary) -> void:
	var strikes := FinisherCine.strike_times(beats)
	if strikes.is_empty():
		return
	var pre := float(FinisherCine.val(row, "pre", 0.45))
	var burst := float(beats.get("burst", strikes[-1]))
	var push := FinisherCine.push_k(t, strikes[0], pre, burst, float(FinisherCine.val(row, "push_hold", 0.5)), float(FinisherCine.val(row, "push_back", 1.0)))
	var hit_c := get_viewport().get_canvas_transform() * _target()
	# Vignette: dark corners closing in with the push.
	var va := float(FinisherCine.val(row, "vignette", 0.5)) * push
	if va > 0.01:
		var ring := 18
		for i in ring:
			var a0 := TAU * float(i) / ring
			var a1 := TAU * float(i + 1) / ring
			var r_in := vs.length() * 0.36
			var r_out := vs.length() * 0.75
			var cc := vs * 0.5
			_screen.draw_polygon(PackedVector2Array([cc + Vector2.from_angle(a0) * r_in, cc + Vector2.from_angle(a1) * r_in, cc + Vector2.from_angle(a1) * r_out, cc + Vector2.from_angle(a0) * r_out]),
				PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, va), Color(0, 0, 0, va)]))
	# Speed lines into the blow while the wind-up runs slow.
	if _warp < 1.0:
		var n := int(FinisherCine.val(row, "lines", 22))
		var lc := _col(int(FinisherCine.val(row, "line_col", 3)))
		var seed_t := int(t * 30.0)
		var lr := RandomNumberGenerator.new()
		lr.seed = seed_t
		for i in n:
			var a := TAU * float(i) / n + lr.randf_range(-0.12, 0.12)
			var r0 := vs.y * lr.randf_range(0.3, 0.42)
			var r1 := r0 + vs.y * lr.randf_range(0.25, 0.6)
			PaintFx.line(_screen, hit_c + Vector2.from_angle(a) * r0, hit_c + Vector2.from_angle(a) * r1, Color(lc, 0.22), lr.randf_range(1.5, 4.0))
	# The blow's flash.
	var fl := FinisherCine.flash_at(_since_blow, float(FinisherCine.val(row, "core_time", 0.05)), float(FinisherCine.val(row, "flash_time", 0.28)),
		float(FinisherCine.val(row, "flash_a", 0.6)) * GameSettings.flash_k)
	if fl.y > 0.001:
		PaintFx.rect(_screen, Rect2(Vector2.ZERO, vs), Color(_col(int(FinisherCine.val(row, "flash_col", 0))), fl.y * 0.6))
	if fl.x > 0.001:
		PaintFx.rect(_screen, Rect2(Vector2.ZERO, vs), Color(1, 1, 1, fl.x))
	# A bright ring at the point of the blow.
	var rk := clampf(_since_blow / 0.3, 0.0, 1.0)
	if rk < 1.0:
		PaintFx.arc(_screen, hit_c, 30.0 + 260.0 * rk, 0.0, TAU, 48, Color(Color("#fff4d8"), 0.8 * (1.0 - rk)), 10.0 * (1.0 - rk) + 1.0)

## БС-3: the lubok freeze-frame over the frozen game image: a warm paper
## grade, a halftone screen and the ink-and-ochre frame, the title in a plaque.
func _draw_freeze(vs: Vector2) -> void:
	var r := Rect2(Vector2.ZERO, vs)
	PaintFx.rect(_screen, r, Color(LubokInk.PAPER, 0.16))
	LubokInk.halftone(_screen, r, 22.0, 0.6)
	LubokInk.border(_screen, r.grow(-10.0), 22.0, 1.0)
	var title := String(row.get("title", ""))
	if title != "":
		var font: Font = UiFont.get_font()
		var pr := Rect2(vs.x * 0.5 - 300.0, vs.y - 170.0, 600.0, 70.0)
		LubokInk.plaque(_screen, pr, 1.0)
		_screen.draw_string(UiFont.title(), pr.position + Vector2(0, 48), Loc.t(title), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, UiFont.px(36), Color("#7a1e16"))

## A line over the hero for a few seconds (the boss's weakness at its last phase).
class FinisherHint extends Node2D:
	const GROUP: StringName = &"finisher_hint"
	var text: String = ""
	var life: float = 4.0
	var world: World
	var _t: float = 0.0

	func _ready() -> void:
		add_to_group(GROUP)
		z_index = Ward.Z + 2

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
		var font: Font = UiFont.get_font()
		var s := Loc.t(text)
		# Wrapped, never clipped: the block grows upward from above the head.
		var tall := font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, 560, UiFont.px(22), 3).y
		var at := p.position + Vector2(-280, -Player.H - 70 - maxf(tall - 26.0, 0.0))
		# UX-5: kept inside BossBar's hint band, off the HUD, the banner and the bar.
		var ct := get_canvas_transform()
		var band: Rect2 = BossBar.layout(get_viewport_rect().size).hint
		var top := (ct * at).y - 26.0
		var lo := band.position.y
		var hi := maxf(band.end.y - tall, lo)
		at.y += (clampf(top, lo, hi) - top) / maxf(ct.get_scale().y, 0.01)
		# Visual audit 2026-12-02: kept inside the view left and right (it was
		# cut by the screen edge next to a wall), on a painted ink stroke so it
		# reads over the boss and the rings.
		var view := ct.affine_inverse() * get_viewport_rect()
		at.x = clampf(at.x, view.position.x + 12.0, maxf(view.end.x - 572.0, view.position.x + 12.0))
		var plate := Rect2(at + Vector2(-24.0, -UiFont.px(22) - 10.0), Vector2(608.0, tall + 30.0))
		var brush := PaintFx.tex("fx_stroke")
		if brush:
			draw_texture_rect(brush, plate, false, Color(0.02, 0.01, 0.0, 0.6 * a))
		draw_multiline_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, 560, UiFont.px(22), 3, 6, Color(0, 0, 0, a))
		draw_multiline_string(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, 560, UiFont.px(22), 3, Color(1.0, 0.92, 0.7, a))
