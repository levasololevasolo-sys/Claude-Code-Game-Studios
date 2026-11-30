## Sound of «Явь и Навь» (redesign-plan СВ-1, З-6, З-4, З-7, З-11; audio-director
## plan §4, §6, §7, §12). One per combat room, a child of the room's Darkness, so
## it lives and dies with the room.
##
## - Filter of darkness (З-6): a low-pass on the Music bus and on the Amb bus (the
##   ambient beds, rerouted here from Music; Amb sends into Music, so the music
##   slider still governs them). Cutoff follows the amulet charge from 900 Hz to
##   20 kHz; the Flare opens it fully with a reverb tail, the «звуковой рассвет».
##   SFX and UI are never filtered: telegraphs stay readable. Off by the setting
##   «Фильтр тьмы» (GameSettings.dark_filter_on).
## - Presence (З-6): up to 2 enemies outside every light and near the hero give
##   themselves away by a looping breath / growl / rustle / drip, panned.
## - God motifs (З-4): taking a rune plays its god's motif (a duo: both at once);
##   the Flare plays the Flare motif of the god in the flare slot, quantized to
##   the beat of the music. Opening a one-god rune offer plays that motif softly.
## - Charge ladder (З-7): each charge step is the next degree of the mode of the
##   music; the full charge is a chord with a tremolo that dies out (no hum).
## - Rarity (З-11): the pickup sting of the rune's rarity.
##
## The generic Audio rows it replaces (dark_audio.json take_over, and the
## amulet_tick of Audio) are muted at run time while a room is live and restored
## after; src/core/audio.gd and audio.json are not changed. Data:
## assets/data/dark_audio.json; clips: tools/asset-pipeline/audio/build_gods.py.
class_name DarkAudio
extends Node

## Presence voices fade to and from this level (dB) instead of starting or stopping hard.
const SILENT_DB := -60.0
const CONFIG_PATH: String = "res://assets/data/dark_audio.json"
const SFX_DIR: String = "res://assets/audio/sfx/"
const AMB_BUS: StringName = &"Amb"
const MUSIC_BUS: StringName = &"Music"
const OPEN_HZ: float = 20000.0

## Rooms alive now; the take-over is undone when the last one leaves.
static var _live: int = 0
## Audio rows and values stashed by the take-over.
static var _stash: Dictionary = {}

var world: World
var cfg: Dictionary = {}
## Cutoff now, Hz (read by checks).
var cutoff: float = OPEN_HZ
## Seconds of the Flare's dawn left.
var dawn_t: float = 0.0
## Enemies whose presence is heard now (read by checks).
var heard: Array[Node2D] = []
var _charge: float = -1.0
var _poll_t: float = 0.0
var _motif: Array[AudioStreamPlayer] = []
var _next_motif: int = 0
var _presence: Array[AudioStreamPlayer2D] = []
## Enemy each presence voice is bound to (null = free) and the one it should follow next.
var _slot_on: Array[Node2D] = []
var _slot_want: Array[Node2D] = []
var _streams: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	cfg = load_config(CONFIG_PATH)
	ensure_buses()
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_motif.append(p)
	for i in int(_sec("presence").get("voices", 2)):
		var p2 := AudioStreamPlayer2D.new()
		p2.bus = &"SFX"
		p2.max_distance = float(_sec("presence").get("radius", 500.0)) * 1.6
		add_child(p2)
		_presence.append(p2)
		_slot_on.append(null)
		_slot_want.append(null)
	_take_over()
	Events.flare_fired.connect(_on_flare)
	Events.rune_taken.connect(_on_rune_taken)
	get_tree().node_added.connect(_on_node_added)

func _exit_tree() -> void:
	if Events.flare_fired.is_connected(_on_flare):
		Events.flare_fired.disconnect(_on_flare)
	if Events.rune_taken.is_connected(_on_rune_taken):
		Events.rune_taken.disconnect(_on_rune_taken)
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	for p: Node in _motif + _presence:
		p.call("stop")
		p.set("stream", null)
	_streams.clear()
	_set_filter(OPEN_HZ, 0.0)
	_release()

# ---------------- pure helpers (unit-tested) ----------------

## Reads and parses dark_audio.json; {} on failure.
static func load_config(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}

## Cutoff (Hz) for amulet `charge`: lo at 0, hi at `full` and above. curve "log"
## steps evenly in pitch (the ear's scale), "linear" is a plain lerp. With
## `plateau` > 0 (audio-director A-07) the top share `plateau` of the charge
## maps to plateau_hz..hi and the rest to lo..plateau_hz, so the first quarter
## of the charge lost never takes the music below plateau_hz.
static func cutoff_for(charge: float, f: Dictionary) -> float:
	var lo := float(f.get("lo", 900.0))
	var hi := float(f.get("hi", OPEN_HZ))
	var k := clampf(charge / maxf(1.0, float(f.get("full", 100.0))), 0.0, 1.0)
	var pl := clampf(float(f.get("plateau", 0.0)), 0.0, 0.99)
	if pl > 0.0:
		var ph := clampf(float(f.get("plateau_hz", hi)), lo, hi)
		if k >= 1.0 - pl:
			return _span(ph, hi, (k - (1.0 - pl)) / pl, f)
		return _span(lo, ph, k / (1.0 - pl), f)
	return _span(lo, hi, k, f)

static func _span(lo: float, hi: float, k: float, f: Dictionary) -> float:
	if String(f.get("curve", "log")) == "linear":
		return lerpf(lo, hi, k)
	return lo * pow(hi / maxf(lo, 1.0), k)

## One smoothing tick toward `target` with time constant `tau` s (in pitch space).
static func smooth(cur: float, target: float, dt: float, tau: float) -> float:
	if tau <= 0.0 or cur <= 0.0:
		return target
	var a := 1.0 - exp(-dt / tau)
	return exp(lerpf(log(cur), log(maxf(1.0, target)), a))

## Ladder step index of `charge` (0 below the first step).
static func ladder_step(charge: float, step: float) -> int:
	return int(floor(maxf(0.0, charge) / maxf(1.0, step)))

## Semitones above the tonic of ladder step `i` in `degrees` (octave up after the list).
static func ladder_semis(i: int, degrees: Array) -> int:
	if degrees.is_empty():
		return 0
	var n := degrees.size()
	return int(degrees[i % n]) + 12 * (i / n)

## pitch_scale for `semis` semitones.
static func pitch_of(semis: float) -> float:
	return pow(2.0, semis / 12.0)

## Key of music track `track` ({root, mode, bpm}); C minor 60 bpm when unknown.
static func key_for(c: Dictionary, track: String) -> Dictionary:
	var k: Variant = (c.get("keys", {}) as Dictionary).get(track, {})
	var d := { "root": 0, "mode": "minor", "bpm": 60.0 }
	if k is Dictionary:
		d.merge(k, true)
	return d

## Seconds to wait so a stinger lands on the beat: the time to the next beat if
## it is at most `window` away, else 0 (play at once). `pos` = track position s.
static func quantize_delay(pos: float, bpm: float, window: float) -> float:
	if bpm <= 0.0 or pos < 0.0:
		return 0.0
	var beat := 60.0 / bpm
	var to_next := beat - fmod(pos, beat)
	if to_next >= beat - 0.0005:
		return 0.0  # on the beat now
	return to_next if to_next <= window else 0.0

## Gods whose motif a rune row plays: its god, or the two of a duo.
static func motif_gods(row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if String(row.get("god", "")) != "":
		out.append(String(row.god))
	for g: Variant in row.get("gods", []):
		if not out.has(String(g)):
			out.append(String(g))
	return out

## Rarity sting row for a rune: `rar` ("" = simple); duos and the legend map by slot.
static func rarity_row(c: Dictionary, rar: String, slot: String) -> Dictionary:
	var r: Dictionary = c.get("rarity", {})
	var key := rar if rar != "" else "simple"
	if slot == "duo" or slot == "legend":
		key = String(r.get(slot, "epic"))
	var v: Variant = r.get(key, r.get("simple", {}))
	return v if v is Dictionary else {}

## Picks up to `limit` heard enemies from `cands` = [{d: float, lit: bool}]:
## outside the light, nearer than `radius`, nearest first. Returns indices.
static func pick_presence(cands: Array, radius: float, limit: int) -> Array[int]:
	var idx: Array[int] = []
	for i in cands.size():
		var c: Dictionary = cands[i]
		if not bool(c.get("lit", false)) and float(c.get("d", INF)) <= radius:
			idx.append(i)
	idx.sort_custom(func(a: int, b: int) -> bool: return float(cands[a].d) < float(cands[b].d))
	if idx.size() > limit:
		idx.resize(limit)
	return idx

## Keeps each presence voice on the enemy it already follows while that enemy is
## still heard, and gives only the free voices to newly heard ones (in `want`
## order). `prev` / `want` hold instance ids, -1 = none; returns one id per voice.
## A voice that jumped between two enemies at every poll restarted its loop
## mid-wave five times a second: that hard cut was the constant crackle in dark rooms.
static func assign_slots(prev: Array, want: Array) -> Array:
	var out: Array = []
	var left: Array = want.duplicate()
	for id: Variant in prev:
		if int(id) >= 0 and left.has(id):
			out.append(id)
			left.erase(id)
		else:
			out.append(-1)
	for i in out.size():
		if int(out[i]) < 0 and not left.is_empty():
			out[i] = left.pop_front()
	return out

## One step of a presence voice's fade, linear in amplitude over `time` s:
## from `db` towards `target` (dB, SILENT_DB = off).
static func fade_db(db: float, target: float, dt: float, time: float) -> float:
	var a := db_to_linear(db) if db > SILENT_DB else 0.0
	var b := db_to_linear(target) if target > SILENT_DB else 0.0
	var step := dt / maxf(0.001, time) * maxf(db_to_linear(target), db_to_linear(db))
	var v := move_toward(a, b, step)
	return linear_to_db(v) if v > 0.000001 else SILENT_DB

## Presence loop of enemy kind `kind`.
static func presence_kind(c: Dictionary, kind: String) -> String:
	var p: Dictionary = c.get("presence", {})
	return String((p.get("kinds", {}) as Dictionary).get(kind, p.get("default", "breath")))

# ---------------- buses ----------------

## Adds the Amb bus (sends into Music) and the low-pass filters (and the dawn
## reverb on Music) if the layout lacks them. Safe to call again.
static func ensure_buses() -> void:
	if AudioServer.get_bus_index(MUSIC_BUS) < 0:
		return
	if AudioServer.get_bus_index(AMB_BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, AMB_BUS)
		AudioServer.set_bus_send(i, MUSIC_BUS)
	for b: StringName in [MUSIC_BUS, AMB_BUS]:
		var bi := AudioServer.get_bus_index(b)
		if _effect(bi, "AudioEffectLowPassFilter") < 0:
			var lpf := AudioEffectLowPassFilter.new()
			lpf.cutoff_hz = OPEN_HZ
			AudioServer.add_bus_effect(bi, lpf, 0)
			AudioServer.set_bus_effect_enabled(bi, 0, false)
	var mi := AudioServer.get_bus_index(MUSIC_BUS)
	if _effect(mi, "AudioEffectReverb") < 0:
		var rv := AudioEffectReverb.new()
		rv.wet = 0.0
		AudioServer.add_bus_effect(mi, rv)
		AudioServer.set_bus_effect_enabled(mi, AudioServer.get_bus_effect_count(mi) - 1, false)
	# A-07: the Music compressor stays last, the Master compressor + limiter too
	MusicPlayer.ensure_theme_bus()
	MusicPlayer.ensure_mix({})

## Index of the first effect of class `cls` on bus `bi`, -1 if none.
static func _effect(bi: int, cls: String) -> int:
	if bi < 0:
		return -1
	for k in AudioServer.get_bus_effect_count(bi):
		if AudioServer.get_bus_effect(bi, k).is_class(cls):
			return k
	return -1

## Cutoff `hz` on Music (Amb gets hz × amb_ratio) and the dawn reverb `wet`;
## a fully open filter and a dry reverb are switched off (no colouring, no cost).
func _set_filter(hz: float, wet: float) -> void:
	var f := _sec("filter")
	var open := hz >= OPEN_HZ - float(f.get("open_eps", 300.0))
	for b: StringName in [MUSIC_BUS, AMB_BUS]:
		var bi := AudioServer.get_bus_index(b)
		var k := _effect(bi, "AudioEffectLowPassFilter")
		if k < 0:
			continue
		var lpf := AudioServer.get_bus_effect(bi, k) as AudioEffectLowPassFilter
		lpf.cutoff_hz = hz if b == MUSIC_BUS else maxf(200.0, hz * float(f.get("amb_ratio", 0.85)))
		AudioServer.set_bus_effect_enabled(bi, k, not open)
	var mi := AudioServer.get_bus_index(MUSIC_BUS)
	var r := _effect(mi, "AudioEffectReverb")
	if r >= 0:
		var rv := AudioServer.get_bus_effect(mi, r) as AudioEffectReverb
		rv.wet = wet
		rv.room_size = float(_sec("dawn").get("room", 0.85))
		AudioServer.set_bus_effect_enabled(mi, r, wet > 0.005)

# ---------------- take-over of the generic Audio rows ----------------

func _take_over() -> void:
	_live += 1
	if _live > 1 or not _has_audio():
		return
	var sounds: Dictionary = Audio.config.get("sounds", {})
	_stash = { "rows": {}, "tick": Audio.config.get("charge_tick_step", 10.0) }
	for id: Variant in cfg.get("take_over", []):
		if sounds.has(String(id)):
			_stash.rows[String(id)] = sounds[String(id)]
			sounds.erase(String(id))
	Audio.config["charge_tick_step"] = 1.0e9  # this node plays the ladder instead

func _release() -> void:
	_live = maxi(0, _live - 1)
	if _live > 0 or not _has_audio() or _stash.is_empty():
		return
	var sounds: Dictionary = Audio.config.get("sounds", {})
	for id: String in _stash.rows:
		sounds[id] = _stash.rows[id]
	Audio.config["charge_tick_step"] = _stash.tick
	_stash = {}

func _has_audio() -> bool:
	return is_inside_tree() and get_tree().root.has_node(^"Audio")

# ---------------- frame ----------------

func _sec(key: String) -> Dictionary:
	var v: Variant = cfg.get(key, {})
	return v if v is Dictionary else {}

func _process(dt: float) -> void:
	var hero: Player = world.player if world and is_instance_valid(world.player) else null
	var dk := world.darkness if world else null
	var active := GameSettings.dark_filter_on and hero != null and hero.amulet != null and dk != null and not dk.calm \
		and not _in_scene()
	dawn_t = maxf(0.0, dawn_t - dt)
	var target := OPEN_HZ
	if active and dawn_t <= 0.0:
		target = cutoff_for(hero.amulet.charge, _sec("filter"))
	cutoff = OPEN_HZ if dawn_t > 0.0 else smooth(cutoff, target, dt, float(_sec("filter").get("tau", 0.3)))
	var dawn := _sec("dawn")
	_set_filter(cutoff, float(dawn.get("wet", 0.45)) * dawn_t / maxf(0.01, float(dawn.get("time", 1.5))))
	_route_ambient()
	if hero and hero.amulet:
		_ladder(hero.amulet.charge)
	_poll_t -= dt
	if _poll_t <= 0.0:
		_poll_t = float(_sec("presence").get("poll", 0.2))
		_pick_presence(hero)
	_follow_presence(dt)

## True while a story scene with music runs (AU-01 edge case 8: the filter
## stays open, the finale must not sound «from under a blanket»).
func _in_scene() -> bool:
	if not _has_audio() or not ("music" in Audio):
		return false
	var m: Variant = Audio.get("music")
	return m is MusicPlayer and (m as MusicPlayer).scene != ""

## The ambient beds of Audio play on Music; while a room is live they go to Amb.
func _route_ambient() -> void:
	if not _has_audio() or not ("_amb" in Audio):
		return
	for p: AudioStreamPlayer in Audio.get("_amb"):
		if p.bus == MUSIC_BUS:
			p.bus = AMB_BUS

func _key() -> Dictionary:
	var track := ""
	if _has_audio() and Audio.music != null:
		track = Audio.music.current
	return key_for(cfg, track)

func _ladder(c: float) -> void:
	var lad := _sec("ladder")
	if _charge < 0.0:
		_charge = c
		return
	var step := float(lad.get("step", 20.0))
	var a := ladder_step(_charge, step)
	var b := ladder_step(c, step)
	var full := float(lad.get("full", 100.0))
	var was_full := _charge >= full
	_charge = c
	if b <= a:
		return
	var key := _key()
	var mode := String(key.mode)
	var files: Dictionary = _sec("files")
	if c >= full and not was_full:
		_play(String(files.get("full_" + mode, "")), float(cfg.get("full_db", -16.0)), &"SFX", pitch_of(float(key.root)))
		return
	var semis := ladder_semis(b - 1, lad.get(mode, lad.get("minor", [0, 2, 3, 5, 7])) as Array)
	_play(String(files.get("ladder", "")), float(lad.get("db", -14.0)), &"SFX", pitch_of(float(key.root) + semis))

func _pick_presence(hero: Player) -> void:
	heard.clear()
	if hero == null or world.nav_light == null or world.nav_light.reveal_t > 0.0:
		for i in _slot_want.size():
			_slot_want[i] = null
		return
	var hc := hero.position - Vector2(0, Player.H / 2.0)
	var r := world.darkness.light_r if world.darkness else 0.0
	var extra := world.nav_light.circles()
	var enemies: Array[Node2D] = []
	var cands: Array = []
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.dead:
			continue
		enemies.append(e)
		cands.append({ "d": e.global_position.distance_to(hero.global_position), "lit": NavLight.in_light(e.position, hc, r, extra) })
	var pr := _sec("presence")
	for i in pick_presence(cands, float(pr.get("radius", 500.0)), _presence.size()):
		heard.append(enemies[i])
	var prev: Array = []
	for e: Node2D in _slot_want:
		prev.append(e.get_instance_id() if is_instance_valid(e) else -1)
	var want: Array = []
	for e: Node2D in heard:
		want.append(e.get_instance_id())
	var slots := assign_slots(prev, want)
	for i in _slot_want.size():
		_slot_want[i] = instance_from_id(int(slots[i])) as Node2D if int(slots[i]) >= 0 else null

func _follow_presence(dt: float) -> void:
	var pr := _sec("presence")
	var level := float(pr.get("db", -24.0))
	var fade := float(pr.get("fade", 0.35))
	for i in _presence.size():
		var p := _presence[i]
		var want: Node2D = _slot_want[i] if is_instance_valid(_slot_want[i]) else null
		var on: Node2D = _slot_on[i] if is_instance_valid(_slot_on[i]) else null
		if on != null:
			p.global_position = on.global_position
		if on != want or not p.playing:
			# fade the old loop out before the voice moves on: never a hard cut
			if p.playing and p.volume_db > SILENT_DB + 1.0:
				p.volume_db = fade_db(p.volume_db, SILENT_DB, dt, fade)
				continue
			p.stop()
			_slot_on[i] = want
			if want == null:
				continue
			p.global_position = want.global_position
			var file := String(_sec("files").get("presence", "dark/presence_%s")) % presence_kind(cfg, String(want.get("kind_id")))
			if p.get_meta(&"file", "") != file:
				p.set_meta(&"file", file)
				p.stream = _stream(file, true)
			p.volume_db = SILENT_DB
			p.play()
		p.volume_db = fade_db(p.volume_db, level, dt, fade)

# ---------------- events ----------------

func _on_flare(_shape: String, _power: float) -> void:
	dawn_t = float(_sec("dawn").get("time", 1.5))
	var hero: Player = world.player if world and is_instance_valid(world.player) else null
	var god := hero.build.slot_god("flare") if hero and hero.build else ""
	var key := _key()
	var fm := _sec("flare_motif")
	var bus := StringName(String(fm.get("bus", "SFX")))
	var file := String(_sec("files").get("flare", "motifs/flare_%s")) % god if god != "" else ""
	if file == "" or not ResourceLoader.exists(SFX_DIR + file + ".wav"):
		file = _stashed_file("flare")
	var delay := quantize_delay(_music_pos(), float(key.bpm), float(_sec("flare").get("window", 0.12)))
	var pitch := pitch_of(float(key.root)) if god != "" else 1.0
	if delay > 0.0:
		get_tree().create_timer(delay, true, false, true).timeout.connect(_play.bind(file, float(fm.get("db", -2.0)), bus, pitch))
	else:
		_play(file, float(fm.get("db", -2.0)), bus, pitch)

func _on_rune_taken(id: String, slot: String, _replaced: String) -> void:
	var hero: Player = world.player if world and is_instance_valid(world.player) else null
	if hero == null or hero.build == null:
		return
	var gods := motif_gods(hero.build.row(id))
	var m := _sec("motif")
	var pitch := pitch_of(float(_key().root))
	if gods.is_empty():
		_play(_stashed_file("rune_chime"), -4.0, &"UI", 1.0)
		return
	for g in gods:
		_play(String(_sec("files").get("god", "motifs/god_%s")) % g, float(m.get("db", -5.0)), StringName(String(m.get("bus", "UI"))), pitch)
	var rr := rarity_row(cfg, hero.build.rarity_of(id), slot)
	if not rr.is_empty():
		_play(String(rr.get("file", "")), float(rr.get("db", -10.0)), &"UI", 1.0)

func _on_node_added(n: Node) -> void:
	if n is RuneOfferScreen:
		n.ready.connect(_on_offer.bind(n), CONNECT_ONE_SHOT)

## A rune offer of one god (its door) is heard before it is read.
func _on_offer(scr: RuneOfferScreen) -> void:
	if scr.mode != "take" or scr.build == null:
		return
	var gods: Array[String] = []
	for id in scr.ids:
		for g in motif_gods(scr.build.row(id)):
			if not gods.has(g):
				gods.append(g)
	if gods.size() == 1:
		_play(String(_sec("files").get("god", "motifs/god_%s")) % gods[0], float(_sec("motif").get("offer_db", -10.0)), &"UI", pitch_of(float(_key().root)))

# ---------------- playback ----------------

func _music_pos() -> float:
	if not _has_audio() or Audio.music == null or Audio.music.current == "":
		return -1.0
	var ps: Array = Audio.music.get("_players")
	var cur := int(Audio.music.get("_cur"))
	if cur < 0 or cur >= ps.size() or not (ps[cur] as AudioStreamPlayer).playing:
		return -1.0
	return (ps[cur] as AudioStreamPlayer).get_playback_position()

func _stashed_file(id: String) -> String:
	var row: Dictionary = (_stash.get("rows", {}) as Dictionary).get(id, {})
	var files: Array = row.get("files", [])
	return String(files[0]) if not files.is_empty() else ""

func _play(file: String, db: float, bus: StringName, pitch: float) -> void:
	if file == "" or not is_inside_tree():
		return
	var s := _stream(file, false)
	if s == null:
		return
	var p := _motif[_next_motif]
	_next_motif = (_next_motif + 1) % _motif.size()
	p.stream = s
	p.bus = bus
	p.volume_db = db
	p.pitch_scale = clampf(pitch, 0.25, 4.0)
	p.play()

func _stream(file: String, loop: bool) -> AudioStream:
	var key := file + ("#loop" if loop else "")
	if not _streams.has(key):
		var path := SFX_DIR + file + ".wav"
		var s: AudioStream = load(path) as AudioStream if ResourceLoader.exists(path) else null
		var wav := s as AudioStreamWAV
		if loop and wav and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav = wav.duplicate() as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
			s = wav
		_streams[key] = s
	return _streams[key]
