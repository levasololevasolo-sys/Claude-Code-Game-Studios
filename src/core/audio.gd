## Sound playback (first pass production/qa/evidence/audio-pass.md, second pass
## design/audio/sfx-coverage.md). Autoload name: Audio. Volumes, pitch spread,
## cooldowns, voice limits, pool sizes and every hook -> id map come from
## assets/data/audio.json; clips are assets/audio/sfx/<file>.wav.
##
## Hooks without touching gameplay logic: it listens to the Events bus and, as
## nodes enter the tree, connects to the signals they already have (hero, enemy,
## chest, breakable wall, run director, base, screens, buttons). Duck-typed by
## signal / property name or by the script's class_name string, so the core layer
## does not reference the player, enemy or UI classes. A few values are polled
## (amulet charge, enemy and trap states, door / station / weapon-drop `near`,
## the hero's run phase for footsteps, screen selection for hover ticks).
##
## Unknown ids are ignored silently: Audio.play with any id is always safe to call.
## Everything goes through the SFX / Music / UI buses, so the settings sliders
## (GameSettings.apply_volumes) govern all of it; ambient beds use Music.
extends Node

const CONFIG_PATH: String = "res://assets/data/audio.json"
const SFX_DIR: String = "res://assets/audio/sfx/"
const BUSES: Array[String] = ["SFX", "Music", "UI"]

## Parsed audio.json.
var config: Dictionary = {}
## id -> last play time, ms (cooldown book-keeping).
var _last_ms: Dictionary = {}
## file -> AudioStream (loaded on first use).
var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_2d: Array[AudioStreamPlayer2D] = []
var _next: int = 0
var _next_2d: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Two ambient players, cross-faded on location change.
var _amb: Array[AudioStreamPlayer] = []
var _amb_id: String = ""
var _amb_cur: int = 0
## Background music (src/core/music.gd), fed by the same hooks as the beds.
var music: MusicPlayer
## Polled nodes (weak, so freed nodes drop out).
var _hero: WeakRef = null
var _amulet: Object = null
var _step_ph: int = 0
var _director: WeakRef = null
var _enemies: Array[WeakRef] = []
var _enemy_st: Dictionary = {}
## instance id -> [kind_id seen, sound key, skin pitch] (reskins sound like their base, SN-01)
var _kind_snd: Dictionary = {}
var _steal_prios: Array = []  # reused by _free_player, no per-call allocation
var _steal_ages: Array = []
var _charge: float = 0.0
var _embers: int = -1
## Ticks (ms) of the last LootFx ember burst: its motes ring ember_pickup on
## arrival, so the embers poll keeps quiet for a moment (loot-and-chests §3.1).
var fx_embers_ms: int = -100000
## {ref: WeakRef, prop: String, last: Variant, kind: String} for polled `near` / phase props.
var _watch: Array[Dictionary] = []
## {ref: WeakRef, cfg: Dictionary, hover: Variant, tab: int} for open screens.
var _screens: Array[Dictionary] = []
## Current location key of the ambient / footsteps ("base", "swamp"...).
var surface: String = "base"
## True once the game is closing (CheckExit): no new sound starts, so a delayed
## cue (a timer that fires on the way out) cannot leave a playback at exit.
var closed: bool = false

func _init() -> void:
	config = load_config(CONFIG_PATH)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	ensure_buses(config.get("buses", {}) as Dictionary)
	MusicPlayer.ensure_theme_bus()
	MusicPlayer.ensure_mix(config.get("mix", {}) as Dictionary)
	for i in int(config.get("pool", 16)):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in int(config.get("pool_2d", 16)):
		var p2 := AudioStreamPlayer2D.new()
		p2.max_distance = float(config.get("max_distance", 4000.0))
		p2.attenuation = float(config.get("attenuation", 0.5))
		p2.panning_strength = float(config.get("panning", 0.6))
		add_child(p2)
		_pool_2d.append(p2)
	for i in 2:
		var a := AudioStreamPlayer.new()
		a.bus = &"Music"
		add_child(a)
		_amb.append(a)
	music = MusicPlayer.new()
	music.cfg = config.get("music", {})
	add_child(music)
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.player_hurt.connect(func(_a: float, _h: RefCounted) -> void: play(&"hero_hurt"))
	Events.flare_fired.connect(func(_s: String, _p: float) -> void: play(&"flare"))
	Events.rune_taken.connect(func(_i: String, _s: String, _r: String) -> void: play(&"rune_chime"))
	Events.rune_taken.connect(_on_rune_music)
	Events.hero_acted.connect(_on_hero_acted)
	get_tree().node_added.connect(_on_node_added)
	get_viewport().gui_focus_changed.connect(func(_c: Control) -> void: play(&"ui_move"))

## Releases the cached streams on quit (no resources left in use at exit).
func _exit_tree() -> void:
	for p: Node in _pool + _pool_2d + _amb:
		p.call("stop")
		p.set("stream", null)
	_streams.clear()

# ---------------- pure helpers (unit-tested) ----------------

## Reads and parses an audio config; {} on failure.
static func load_config(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("Audio: could not read %s" % path)
		return {}
	return parsed

## True if a sound last played at `last_ms` may play again at `now_ms` with a
## cooldown of `cd` s. `last_ms` < 0 = never played.
static func cooldown_ok(last_ms: int, now_ms: int, cd: float) -> bool:
	return last_ms < 0 or float(now_ms - last_ms) >= cd * 1000.0

## How many charge-tick steps of size `step` the amulet charge crossed going up
## from `before` to `after` (0 when it fell or stayed).
static func ticks_crossed(before: float, after: float, step: float) -> int:
	if step <= 0.0 or after <= before:
		return 0
	return maxi(0, int(floor(after / step)) - int(floor(before / step)))

## Res path of a sound file id.
static func file_path(file: String) -> String:
	return SFX_DIR + file + ".wav"

## Sound id mapped for `key` in the config table `table` ("" = none).
static func lookup(cfg: Dictionary, table: String, key: String) -> String:
	return String((cfg.get(table, {}) as Dictionary).get(key, ""))

## Enemy state -> sound id: the `states` row of `kind`, "" when the state is silent.
static func state_sound(cfg: Dictionary, kind: String, st: String) -> String:
	return String(((cfg.get("states", {}) as Dictionary).get(kind, {}) as Dictionary).get(st, ""))

## Sound key of an enemy for config table `table` ("states" / "deaths"): its own
## id when the table has a row for it, else its enemies.json `base` (a reskin
## plays the sounds of its base enemy, ТЗ-SN-01), else the id itself.
## Example: sound_kind(cfg, "states", "polkan", "crawler") -> "crawler".
static func sound_kind(cfg: Dictionary, table: String, kind_id: String, base: String) -> String:
	if base == "" or (cfg.get(table, {}) as Dictionary).has(kind_id):
		return kind_id
	return base

## Pitch multiplier of a reskin over its base's sounds (audio.json skin_pitch, 1.0 by default).
static func skin_pitch(cfg: Dictionary, kind_id: String) -> float:
	return float((cfg.get("skin_pitch", {}) as Dictionary).get(kind_id, 1.0))

## Priority of a sound row (audio.json `prio` 0..3, else `default_prio`), ТЗ-SN-04.
## 3 = telegraphs and hits on the hero, 2 = hero hits and deaths, 1 = the rest, 0 = steps and ticks.
static func prio_of(cfg: Dictionary, id: String) -> int:
	var row: Dictionary = (cfg.get("sounds", {}) as Dictionary).get(id, {})
	return clampi(int(row.get("prio", cfg.get("default_prio", 1))), 0, 3)

## Which busy player a new sound of priority `new_prio` may take over, ТЗ-SN-04:
## the lowest priority one, the one playing longest among equals; -1 when every
## busy player plays something more important (the new sound is dropped).
## Example: steal_index([3, 0, 0], [1.0, 0.2, 0.5], 2) -> 2.
static func steal_index(prios: Array, ages: Array, new_prio: int) -> int:
	var best := -1
	for i in prios.size():
		var p := int(prios[i])
		if p > new_prio:
			continue
		if best < 0 or p < int(prios[best]) or (p == int(prios[best]) and float(ages[i]) > float(ages[best])):
			best = i
	return best

## Death sound of an enemy kind: per-kind override, then the boss one, then enemy_death.
static func death_sound(cfg: Dictionary, kind: String, is_boss: bool) -> String:
	var d: Dictionary = cfg.get("deaths", {})
	if d.has(kind):
		return String(d[kind])
	return String(d.get("boss", "enemy_death")) if is_boss else "enemy_death"

## Footstep phase index: one step per half cycle of the run animation phase.
static func step_index(run_ph: float) -> int:
	return int(floor(run_ph / PI))

## True when `count` voices of an id are playing and the id's limit is reached.
static func voices_full(count: int, row: Dictionary, default_limit: int) -> bool:
	return count >= int(row.get("max", default_limit))

## Adds any missing bus (SFX/Music/UI) and applies the configured volumes.
static func ensure_buses(volumes: Dictionary) -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, &"Master")
	for b: String in volumes:
		var i := AudioServer.get_bus_index(b)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, float(volumes[b]))

## True if `id` has a row in the config.
func has_sound(id: StringName) -> bool:
	return (config.get("sounds", {}) as Dictionary).has(String(id))

## Cooldown gate for `id` at `now_ms`; records the play when it passes.
func gate(id: StringName, now_ms: int) -> bool:
	var row: Dictionary = (config.get("sounds", {}) as Dictionary).get(String(id), {})
	if row.is_empty():
		return false
	if not cooldown_ok(int(_last_ms.get(id, -1)), now_ms, float(row.get("cd", 0.0))):
		return false
	_last_ms[id] = now_ms
	return true

# ---------------- playback ----------------

## Plays sound `id` non-positionally. `variant` picks a file (-1 = random);
## `pitch_mul` scales the pitch on top of the random spread. Unknown ids: no-op.
func play(id: StringName, variant: int = -1, pitch_mul: float = 1.0) -> void:
	_play(id, variant, pitch_mul, false, Vector2.ZERO)

## Plays sound `id` at a world position (pooled AudioStreamPlayer2D).
func play_at(id: StringName, at: Vector2, variant: int = -1, pitch_mul: float = 1.0) -> void:
	_play(id, variant, pitch_mul, true, at)

## Plays `id` at `at` only if the hero is within audio.json `hear_radius` (or absent).
func play_near(id: StringName, at: Vector2, pitch_mul: float = 1.0) -> void:
	var h: Node2D = _hero.get_ref() as Node2D if _hero else null
	if h and h.global_position.distance_to(at) > float(config.get("hear_radius", 1400.0)):
		return
	play_at(id, at, -1, pitch_mul)

func _play(id: StringName, variant: int, pitch_mul: float, positional: bool, at: Vector2) -> void:
	if id == &"" or not is_inside_tree() or not has_sound(id):
		return
	var row: Dictionary = config.sounds[String(id)]
	var pool: Array = _pool_2d if positional and not _pool_2d.is_empty() else _pool
	if pool.is_empty() or voices_full(_voices(pool, id), row, int(config.get("voice_limit", 3))):
		return
	if not gate(id, Time.get_ticks_msec()):
		return
	var files: Array = row.get("files", [])
	if files.is_empty():
		return
	var file := String(files[clampi(variant, 0, files.size() - 1) if variant >= 0 else _rng.randi() % files.size()])
	var stream := _stream(file, false)
	if stream == null:
		return
	var spread := float(row.get("pitch", 0.0))
	var pitch := maxf(0.05, (1.0 + _rng.randf_range(-spread, spread)) * pitch_mul)
	var prio := prio_of(config, String(id))
	var p: Node = _free_player(pool, positional, prio)
	if p == null:
		return
	if positional:
		(p as Node2D).global_position = at
	p.set_meta(&"id", id)
	p.set_meta(&"prio", prio)
	_start(p, stream, row, pitch)

func _voices(pool: Array, id: StringName) -> int:
	var n := 0
	for p: Node in pool:
		if bool(p.get("playing")) and p.get_meta(&"id", &"") == id:
			n += 1
	return n

## Next idle player of the pool (round robin). When all are busy: the one
## `steal_index` picks for a sound of priority `prio`, or null (drop the sound),
## so a telegraph is never cut for a footstep (ТЗ-SN-04).
func _free_player(pool: Array, positional: bool, prio: int = 1) -> Node:
	var start := _next_2d if positional else _next
	var pick := -1
	for k in pool.size():
		var i := (start + k) % pool.size()
		if not bool(pool[i].get("playing")):
			pick = i
			break
	if pick < 0:
		_steal_prios.clear()
		_steal_ages.clear()
		for q: Node in pool:
			_steal_prios.append(int(q.get_meta(&"prio", 1)))
			_steal_ages.append(float(q.call("get_playback_position")))
		pick = steal_index(_steal_prios, _steal_ages, prio)
		if pick < 0:
			return null
	if positional:
		_next_2d = (pick + 1) % pool.size()
	else:
		_next = (pick + 1) % pool.size()
	return pool[pick]

func _start(p: Node, stream: AudioStream, row: Dictionary, pitch: float) -> void:
	if closed:
		return
	p.set("stream", stream)
	p.set("bus", StringName(String(row.get("bus", "SFX"))))
	p.set("volume_db", float(row.get("db", 0.0)))
	p.set("pitch_scale", pitch)
	p.call("play")

func _stream(file: String, loop: bool) -> AudioStream:
	if not _streams.has(file):
		var path := file_path(file)
		var s: AudioStream = load(path) as AudioStream if ResourceLoader.exists(path) else null
		var wav := s as AudioStreamWAV
		if loop and wav and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav = wav.duplicate() as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
			s = wav
		_streams[file] = s
	return _streams[file]

## Cross-fades the ambient bed to location `key` (audio.json `ambient`; "" = silence).
func set_ambient(key: String) -> void:
	surface = key
	if closed:
		return
	var id := lookup(config, "ambient", key)
	if id == _amb_id or _amb.is_empty():
		return
	_amb_id = id
	var fade := float(config.get("ambient_fade", 1.5))
	var old := _amb[_amb_cur]
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, fade)
		tw.tween_callback(old.stop)
	if id == "" or not has_sound(StringName(id)):
		return
	var row: Dictionary = config.sounds[id]
	var files: Array = row.get("files", [])
	var stream := _stream(String(files[0]), true) if not files.is_empty() else null
	if stream == null:
		return
	_amb_cur = 1 - _amb_cur
	var p := _amb[_amb_cur]
	p.stream = stream
	p.bus = StringName(String(row.get("bus", "Music")))
	p.volume_db = -60.0
	p.play()
	create_tween().tween_property(p, "volume_db", float(row.get("db", -14.0)), fade)

# ---------------- hooks ----------------

func _on_hero_acted(action: StringName, power: float) -> void:
	var hero: Node = _hero.get_ref() if _hero else null
	var airborne := hero != null and "on_floor" in hero and not bool(hero.get("on_floor"))
	var family := ""
	if hero != null and "weapon" in hero:
		family = RunBuild.family_of(hero.get("weapon") as Weapon)
	var id := hero_sound_id(action, power, airborne, family, config)
	if id == &"":
		return
	match action:
		&"swing":
			play(id, clampi(int(power) - 1, 0, 2))
		&"land":
			play(id, -1, 1.1 - power * 0.2)
		_:
			play(id)

## The sound row for a hero move, or &"" for silence. Every weapon family has its
## own swing (`swing_<family>`, falling back to `swing`); a dash in the air is
## `dash_air`, a double jump (power < 1) `jump_air`; a landing below `land_min` is
## silent, below `land_light_max` it is `land_light`. Rows absent from `cfg`
## fall back to the plain action, so an old audio.json still plays.
static func hero_sound_id(action: StringName, power: float, airborne: bool, family: String, cfg: Dictionary) -> StringName:
	var rows: Dictionary = cfg.get("sounds", {})
	var pick := func(want: String, plain: StringName) -> StringName:
		return StringName(want) if rows.has(want) else plain
	match action:
		&"swing":
			return pick.call("swing_" + family, &"swing") if family != "" else &"swing"
		&"dash":
			return pick.call("dash_air", &"dash") if airborne else &"dash"
		&"jump":
			return pick.call("jump_air", &"jump") if power < 1.0 else &"jump"
		&"land":
			if power < float(cfg.get("land_min", 0.35)):
				return &""
			return pick.call("land_light", &"land") if power < float(cfg.get("land_light_max", 0.5)) else &"land"
	return action

func _on_enemy_killed(e: Node2D, _h: RefCounted) -> void:
	# a хозяин места (MiniBoss) has boss = true too: only a lair boss ends the battle theme
	if bool(e.get("boss")) and music != null and _is_lair_boss(e):
		music.on_boss_killed(String(e.get("boss_id")) if "boss_id" in e else "")
	var kid := String(e.get("kind_id"))
	var dk := sound_kind(config, "deaths", kid, _base_of(kid))
	play_at(StringName(death_sound(config, dk, bool(e.get("boss")))), e.global_position, -1, skin_pitch(config, kid))
	_kind_snd.erase(e.get_instance_id())
	_enemy_st.erase(e.get_instance_id())

func _on_node_added(n: Node) -> void:
	var cls := _class_of(n)
	var screens: Dictionary = config.get("screens", {})
	if screens.has(cls):
		_add_screen.call_deferred(n, screens[cls])
		return
	if n is BaseButton:
		_hook_button(n as BaseButton)
		return
	if n is Slider:
		(n as Slider).value_changed.connect(func(_v: float) -> void: play(&"ui_hover_wood"))
		return
	match cls:
		"Trap":
			_watch.append({ "ref": weakref(n), "prop": "phase", "last": "idle", "kind": "trap" })
			return
		"Door", "Station", "WeaponDrop":
			_watch.append({ "ref": weakref(n), "prop": "near", "last": false, "kind": cls })
			if n.has_signal("taken"):
				n.connect("taken", func(_a: Variant, _b: Variant) -> void: play(&"weapon_pickup"))
			return
		"EnemyShot":
			_at_node.call_deferred(&"shot_fire", n)
			return
		"FireTrail":
			_at_node.call_deferred(&"fire_whoosh", n)
			return
		"Base":
			n.connect("gate_used", func() -> void: play(&"gate_whoosh"))
			set_ambient("base")
			if music != null:
				music.on_base()
			return
		"MainMenu":
			if music != null:
				music.on_title()
			return
		"Prologue", "Finale", "StoryScene":
			_hook_scene(n, cls)
			return
		"SoulKnot":  # Узел гибели taken back: the reward pick-up
			n.connect("picked", func(k: Node) -> void: play_at(&"reward_take", (k as Node2D).global_position))
			return
		"NaviRun":
			n.connect("omen_raised", func(t: float) -> void:
				if music != null:
					music.on_omen(t))
			return
	# A-04 §4: any node with music_hush(on) (the room of Горыныч's shield) hushes the music.
	if n.has_signal("music_hush"):
		n.connect("music_hush", func(on: bool) -> void:
			if music != null:
				music.hush(on))
	if n.has_signal("hit_landed") and n.has_signal("hurt_taken"):
		_hook_hero(n)
	elif n.has_signal("damaged") and n.has_signal("woke"):
		n.connect("damaged", _on_enemy_damaged)
		n.connect("woke", _on_enemy_woke)
		# music (audio-director A-04, A-05): the boss phase, the хозяин места's death
		if n.has_signal("phase_changed"):
			n.connect("phase_changed", _on_boss_phase.bind(n))
		if cls == "MiniBoss" and n.has_signal("died"):
			n.connect("died", func(_e: Node, _h: Variant) -> void:
				if music != null:
					music.on_miniboss_died())
		# limb_severed: no hook here, the limb code calls Audio by limb_sever / limb_head_pop itself.
		if n.has_signal("broke"):
			n.connect("broke", func(w: Node) -> void: play_at(&"wall_slam", (w as Node2D).global_position))
		# `boss` / states change after the node enters the tree: track every enemy, filter when polling.
		if _enemies.size() > 64:
			_enemies = _enemies.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
			if _kind_snd.size() > 256:  # freed without dying: rebuilt lazily
				_kind_snd.clear()
				_enemy_st.clear()
		_enemies.append(weakref(n))
	elif n.has_signal("opened"):
		n.connect("opened", func(c: Node) -> void: play_at(&"chest_open", (c as Node2D).global_position if c is Node2D else Vector2.ZERO))
	elif n.has_signal("doors_opened"):
		_director = weakref(n)
		_embers = -1
		n.connect("doors_opened", func(_d: Array) -> void:
			play(&"door_open")
			if music != null:
				music.on_doors_opened())
		if n.has_signal("room_started"):
			n.connect("room_started", _on_room_started.bind(n))

static func _class_of(n: Node) -> String:
	var s: Script = n.get_script() as Script
	while s != null:
		var g := String(s.get_global_name())
		if g != "":
			return g
		s = s.get_base_script()
	return ""

func _at_node(id: StringName, n: Node) -> void:
	if is_instance_valid(n) and n is Node2D:
		play_near(id, (n as Node2D).global_position)

func _hook_button(b: BaseButton) -> void:
	b.mouse_entered.connect(func() -> void: play(&"ui_hover_wood"))
	b.pressed.connect(func() -> void:
		var txt := String(b.get("text")) if "text" in b else ""
		play(&"ui_cancel_wood" if (config.get("cancel_words", []) as Array).has(txt.strip_edges()) else &"ui_confirm_gold"))

func _hook_hero(n: Node) -> void:
	_hero = weakref(n)
	_amulet = null
	_charge = _amulet_charge(n)
	n.connect("hit_landed", _on_hero_hit.bind(n))
	if n.has_signal("died"):
		n.connect("died", func(_h: Variant) -> void:
			play(&"hero_death")
			if music != null:
				music.on_hero_death())
	if n.has_signal("revived"):
		n.connect("revived", func() -> void: play(&"hero_revive"))
	if n.has_signal("weapon_changed"):
		n.connect("weapon_changed", func(_s: String) -> void: play(&"weapon_swap"))
	if n.has_signal("sub_landed"):
		n.connect("sub_landed", func(e: Node, _d: float) -> void: play_at(&"hit", (e as Node2D).global_position, -1, 1.15))

func _hook_amulet(a: Object) -> void:
	_amulet = a
	if a == null or a.has_meta(&"audio_hooked"):
		return
	a.set_meta(&"audio_hooked", true)
	var sigs := { "became_ready": &"amulet_ready", "capped": &"amulet_overcharge", "spilled": &"amulet_crack", "fizzled": &"flare_fizzle" }
	for s: String in sigs:
		if a.has_signal(s):
			var cb := _play_ui.bind(sigs[s])
			a.connect(s, cb.unbind(2) if s == "spilled" else cb)

func _play_ui(id: StringName) -> void:
	play(id)

func _on_room_started(stage: String, _k: int, dir: Node) -> void:
	if music != null:
		music.on_room(stage, dir)
	if stage == "base":
		set_ambient("base")
		return
	var run: Object = dir.get("run")
	var tier := RunRoute.key(int(run.get("tier"))) if run != null else "1"  # the route's location (LD-4)
	set_ambient(String((Tune.table("locations").get(tier, {}) as Dictionary).get("lib", "swamp")))

## Story scenes (audio-director AU-01): their beats drive the music
## (scenes.json <id>.music). Prologue = "prologue" (a skip ends on "after"),
## Finale = "bridge_whole", a StoryScene its story_id ("" = a spoken part of the
## two above or a navi scene: nothing).
func _hook_scene(n: Node, cls: String) -> void:
	var id := "prologue" if cls == "Prologue" else "bridge_whole" if cls == "Finale" else String(n.get("story_id"))
	if id == "":
		return
	n.connect("beat", func(b: String) -> void:
		if music != null:
			music.on_beat(id, b))
	n.connect("finished", func() -> void:
		if music == null:
			return
		if cls == "Prologue":
			music.on_beat(id, "after")
		music.on_scene_end())
	if cls == "Finale" and music != null:
		music.on_scene(id)

func _add_screen(n: Node, cfg: Dictionary) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree():
		return
	if n is RunSummaryScreen and music != null:
		var sm: Variant = n.get("summary")
		music.on_summary(String((sm as Dictionary).get("outcome", "dead")) if sm is Dictionary else "dead")
	var open := String(cfg.get("open", ""))
	if cfg.has("open_outcome"):
		var summary: Variant = n.get("summary")
		var oc := String((summary as Dictionary).get("outcome", "dead")) if summary is Dictionary else "dead"
		open = String((cfg.open_outcome as Dictionary).get(oc, ""))
		_repeat(StringName(String(cfg.get("count", ""))), int(config.get("count_ticks", 8)), 0.35, 0.06)
	play(StringName(open))
	_repeat(StringName(String(cfg.get("deal", ""))), _card_count(n), 0.08, 0.07)
	var vg := String(n.get("voice_god")) if "voice_god" in n else ""
	if vg != "" and String(n.get("voice_text")) != "":
		play(&"god_voice", -1, float((config.get("god_pitch", {}) as Dictionary).get(vg, 1.0)))
	for s: Dictionary in n.get_signal_list():
		var sname := String(s.name)
		if cfg.has(sname) and cfg[sname] is String:
			var cb := _play_ui.bind(StringName(String(cfg[sname])))
			var argc := (s.args as Array).size()
			n.connect(sname, cb.unbind(argc) if argc > 0 else cb)
	var hp := String(cfg.get("hover", ""))
	var tabs: Variant = n.get("tabs") if "tabs" in n else null
	_screens.append({ "ref": weakref(n), "cfg": cfg, "hover": n.get(hp) if hp != "" and hp in n else null,
		"tab": (tabs as TabContainer).current_tab if tabs is TabContainer else -1 })

func _card_count(n: Node) -> int:
	for p: String in ["ids", "gods"]:
		if p in n and n.get(p) is Array:
			return (n.get(p) as Array).size()
	return 0

## Plays `id` `count` times, `gap` s apart after `delay` s (cards dealt, embers counted).
func _repeat(id: StringName, count: int, delay: float, gap: float) -> void:
	if id == &"" or count <= 0 or not is_inside_tree():
		return
	for i in count:
		get_tree().create_timer(delay + gap * i, true).timeout.connect(_play_ui.bind(id))

func _on_hero_hit(e: Node, _dmg: float, hero: Node) -> void:
	var at: Vector2 = (e as Node2D).global_position if e is Node2D else Vector2.ZERO
	var fin := _is_finisher(hero)
	var family := ""
	if hero.get("weapon") is Weapon:
		family = RunBuild.family_of(hero.get("weapon") as Weapon)
	var ids := hit_ids(config, _material_of(e), weight_of(config, family), fin)
	play_at(ids[0], at, -1, 0.9 if fin else 1.0)
	if ids.size() > 1:
		play_at(ids[1], at)

## Hit layers, ТЗ-SN-03: [body by the target's material, weight by the weapon].
## Unknown material -> `hit`; a light weapon has no weight layer; a combo
## finisher's weight layer is `hit_heavy`.
## Example: hit_ids(cfg, "metal", "heavy", false) -> [&"hit_metal", &"hit_weight_heavy"].
static func hit_ids(cfg: Dictionary, material: String, weight: String, finisher: bool) -> Array[StringName]:
	var body := lookup(cfg, "hit_material", material)
	var out: Array[StringName] = [StringName(body if body != "" else "hit")]
	if finisher:
		out.append(&"hit_heavy")
	else:
		var w := lookup(cfg, "hit_weight", weight)
		if w != "":
			out.append(StringName(w))
	return out

## Weight class of a weapon family (audio.json weight_class, "mid" when unset).
static func weight_of(cfg: Dictionary, family: String) -> String:
	var w := lookup(cfg, "weight_class", family)
	return w if w != "" else "mid"

## enemies.json material of a target ("" for bosses and walls without a row).
func _material_of(e: Node) -> String:
	var st: Variant = e.get("stats")
	if st is Dictionary and (st as Dictionary).has("material"):
		return String(st.material)
	var row: Variant = Tune.table("enemies").get(String(e.get("kind_id")), {})
	return String((row as Dictionary).get("material", "")) if row is Dictionary else ""

## Last swing of the side combo = finisher (DamageRules.is_finisher: combo == length).
func _is_finisher(hero: Node) -> bool:
	var w: Object = hero.get("weapon")
	if w == null or not w.has_method("times"):
		return false
	return String(hero.get("atk_dir")) == "side" and int(hero.get("combo")) >= (w.call("times") as Array).size()

func _on_enemy_woke(e: Node) -> void:
	if bool(e.get("boss")):
		play(&"boss_roar")
	else:
		play_near(&"enemy_wake", (e as Node2D).global_position)
	if music == null:
		return
	if _class_of(e) == "MiniBoss":
		music.on_miniboss_woke()
	elif not bool(e.get("boss")):
		music.on_fight_start()

## True for a lair boss (Enemy.is_lair_boss), false for a хозяин места.
static func _is_lair_boss(e: Node) -> bool:
	return bool(e.call("is_lair_boss")) if e.has_method("is_lair_boss") else _class_of(e) != "MiniBoss"

func _on_boss_phase(p: int, e: Node) -> void:
	if music != null and _is_lair_boss(e):
		music.on_boss_phase(p)

## A legendary / epic rune taken (A-06): stg_rune_legend.
func _on_rune_music(id: String, slot: String, _r: String) -> void:
	var hero: Node = _hero.get_ref() if _hero else null
	var build: Object = hero.get("build") if hero != null else null
	var rar := String(build.call("rarity_of", id)) if build != null and build.has_method("rarity_of") else ""
	if music != null and MusicPlayer.rune_is_legend(music.cfg, rar, slot):
		music.on_rune_legend()

func _on_enemy_damaged(e: Node, amount: float, hit: RefCounted) -> void:
	var at: Vector2 = (e as Node2D).global_position if e is Node2D else Vector2.ZERO
	var kind := int(hit.get("kind")) if hit != null else -1
	if kind == 5:  # Hit.Kind.WALL
		play_at(&"wall_slam", at)
	elif String(e.get("kind_id")) == "wall":
		if not bool(e.get("dead")):
			play_at(&"wall_crack", at)
	elif amount <= 0.0 and kind == 0 and bool(e.get("front_shield")):  # Hit.Kind.STRIKE fully blocked
		play_at(&"shield_block", at)

func _amulet_charge(hero: Node) -> float:
	var a: Object = hero.get("amulet")
	return float(a.get("charge")) if a != null else 0.0

func _process(_dt: float) -> void:
	var hero: Node = _hero.get_ref() if _hero else null
	if hero:
		_poll_hero(hero)
	var dir: Node = _director.get_ref() if _director else null
	if dir:
		var run: Object = dir.get("run")
		if run != null:
			var em := int(run.get("embers"))
			if _embers >= 0 and em > _embers and Time.get_ticks_msec() - fx_embers_ms > 600:
				play(&"ember_pickup")
			_embers = em
	_poll_enemies()
	_poll_watch()
	_poll_screens()

func _poll_hero(hero: Node) -> void:
	var a: Object = hero.get("amulet")
	if a != _amulet:
		_hook_amulet(a)
	var c := _amulet_charge(hero)
	var step := float(config.get("charge_tick_step", 10.0))
	if ticks_crossed(_charge, c, step) > 0:
		play(&"amulet_tick", -1, 1.0 + float(config.get("charge_tick_pitch_per_100", 0.35)) * minf(c, 150.0) / 100.0)
	_charge = c
	var si := step_index(float(hero.get("run_ph")))
	if si != _step_ph:
		_step_ph = si
		var body := hero as CharacterBody2D
		if body and body.is_on_floor() and absf(body.velocity.x) > 40.0 and not bool(hero.get("dead")):
			play(StringName(lookup(config, "surfaces", surface)))

func _poll_enemies() -> void:
	for w: WeakRef in _enemies:
		var b: Node = w.get_ref()
		if b == null or bool(b.get("dead")):
			continue
		var st := String(b.get("st"))
		var key := b.get_instance_id()
		if _enemy_st.get(key, "") != st:
			_enemy_st[key] = st
			var ks: Array = _enemy_kind(b)
			var id := state_sound(config, String(ks[1]), st)
			if id == "":
				continue
			if bool(b.get("boss")):  # ТЗ-SN-02: a boss telegraph always plays, at the boss
				play_at(StringName(id), (b as Node2D).global_position, -1, float(ks[2]))
			else:
				play_near(StringName(id), (b as Node2D).global_position, float(ks[2]))

## [kind_id, states key, pitch] of an enemy, cached per instance (kind_id is set
## by the row setup after the node enters the tree, so re-read when it changes).
func _enemy_kind(b: Node) -> Array:
	var key := b.get_instance_id()
	var kid := String(b.get("kind_id"))
	var c: Array = _kind_snd.get(key, [])
	if c.is_empty() or String(c[0]) != kid:
		c = [kid, sound_kind(config, "states", kid, _base_of(kid)), skin_pitch(config, kid)]
		_kind_snd[key] = c
	return c

## enemies.json `base` of a kind ("" for bosses and kinds without a row).
static func _base_of(kind_id: String) -> String:
	var row: Variant = Tune.table("enemies").get(kind_id, {})
	return String((row as Dictionary).get("base", "")) if row is Dictionary else ""

func _poll_watch() -> void:
	for i in range(_watch.size() - 1, -1, -1):  # in place: no per-frame allocation
		if (_watch[i].ref as WeakRef).get_ref() == null:
			_watch.remove_at(i)
	for d: Dictionary in _watch:
		var n: Node2D = (d.ref as WeakRef).get_ref() as Node2D
		var v: Variant = n.get(String(d.prop))
		if v == d.last:
			continue
		d.last = v
		match String(d.kind):
			"trap":
				var id := lookup(config, "traps", "warn" if v == "warn" else String(n.get("kind"))) if v != "idle" else ""
				play_near(StringName(id), n.global_position)
			"Door":
				if v:
					play(&"ui_door_near", -1, 0.9 + float(hash(String((n.get("info") as Dictionary).get("type", ""))) % 5) * 0.05)
			"Station":
				if v:
					play(&"ui_door_near", -1, 0.8)
			"WeaponDrop":
				if v:
					play(&"ui_card_deal")

func _poll_screens() -> void:
	for i in range(_screens.size() - 1, -1, -1):
		if (_screens[i].ref as WeakRef).get_ref() == null:
			_screens.remove_at(i)
	for d: Dictionary in _screens:
		var n: Node = (d.ref as WeakRef).get_ref()
		var cfg: Dictionary = d.cfg
		var hp := String(cfg.get("hover", ""))
		if hp != "" and hp in n:
			var v: Variant = n.get(hp)
			if v != d.hover:
				d.hover = v
				if not (v is bool) or v:
					play(StringName(String(cfg.get("hover_id", "ui_hover_wood"))))
		var tabs: Variant = n.get("tabs") if "tabs" in n else null
		if tabs is TabContainer and (tabs as TabContainer).current_tab != int(d.tab):
			d.tab = (tabs as TabContainer).current_tab
			play(StringName(String(cfg.get("tab", ""))))
		if cfg.has("wait") and "capture" in n and not (n.get("capture") as Dictionary).is_empty():
			play(StringName(String(cfg.wait)))
