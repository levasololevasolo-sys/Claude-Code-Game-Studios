## Background music (design/audio/music.md): one looping theme per location, an
## underground stem per location played in sync with it, a battle theme per boss
## and a title theme. Built by tools/asset-pipeline/audio/build_music.py, the
## layers by build_music_layers.py; files in assets/audio/music/<file>.ogg, every
## value in assets/data/audio.json `music` (and `mix`).
##
## Created by the Audio autoload as its child, which tells it what is on screen:
## the main menu (title), the base / haven, the run director's rooms (location
## theme by `music`, else `lib`, the boss theme in the lair until the boss falls). While a level
## is played it polls which room the hero stands in; a room with depth band != 0
## is underground and the cave stem fades in over the surface one. All stems of a
## theme sit in one AudioStreamSynchronized, so a swap never loses the beat:
##   location theme: 0 = surface, 1 = cave, 2 = fight (status/tz/audio-director A-03)
##   boss theme:     0 = theme,   1 = p2 (phase 2 and later, A-04)
## Stems whose file is missing are left out (silent fallback), the slot map of
## each stream says which index a stem got.
## Stingers (A-05, A-06) play on their own player on the Music bus, quantized to
## the beat / bar of the theme, and duck the themes (the Theme bus, which sends
## into Music) by the stinger's duck_db while they sound.
## Two players cross-fade between themes. Everything ends on the Music bus.
## Story scenes (audio-director AU-01): scenes.json <scene>.music maps the
## scene's beats to themes (on_scene / on_beat, the bridge motif of the prologue
## and the finale); while one runs the cave stem is not polled.
## The Навь layer (AU-02): a third player, mus_navi_layer on the MusicNavi bus
## (sends into Music; chorus + distortion), under the location and boss themes
## once Navi.level > 0, its level and colour from navi.json audio.bands.
class_name MusicPlayer
extends Node

const DIR: String = "res://assets/audio/music/"
const SILENT_DB: float = -60.0
## Sub-bus of Music the themes play on (ducked under the stingers).
const THEME_BUS: StringName = &"Theme"
const MUSIC_BUS: StringName = &"Music"
## Sub-bus of Music the Навь layer plays on (AU-02).
const NAVI_BUS: StringName = &"MusicNavi"
## Stems of a theme row in AudioStreamSynchronized order (absent ones skipped).
const STEMS: Array[String] = ["file", "cave", "fight", "p2"]
## Events that play a stinger (audio.json music.events maps them to ids); each
## has an `on_<event>` method here and a hook in src/core/audio.gd.
const EVENTS: Array[String] = ["room_clear", "boss_down", "hero_death", "rune_legend", "run_win", "miniboss_in", "miniboss_down", "boss_phase"]

## Last `mix` block applied by ensure_mix (DarkAudio.ensure_buses re-applies it).
static var mix_cfg: Dictionary = {}

## audio.json `music` block.
var cfg: Dictionary = {}
## dark_audio.json `keys` (root / mode / bpm of every theme; beat grid, transposing).
var keys: Dictionary = {}
## Key of the theme playing now ("swamp", "boss_likho", "title"...), "" = none.
var current: String = ""
## True while the underground stem is the one heard.
var under: bool = false
## True while the fight stem is up (A-03).
var fight: bool = false
## Boss phase the music follows (1 = the theme alone).
var boss_phase: int = 1
## True while a хозяин места fight is on (A-05): +mb_boost dB on the theme.
var miniboss: bool = false
## True while the music is hushed (A-04 §4, the room of Горыныч's shield).
var hushed: bool = false
## Every stinger started, in order (checks and the A-05 acceptance log).
var stinger_log: Array[String] = []
var _players: Array[AudioStreamPlayer] = []
var _stg: AudioStreamPlayer
var _cur: int = 0
var _streams: Dictionary = {}
## cache key -> {stem field: sync index}
var _slots: Dictionary = {}
var _director: WeakRef = null
var _poll_t: float = 0.0
var _boss_down: bool = false
var _cave_tw: Tween
var _fight_tw: Tween
var _p2_tw: Tween
var _boost_tw: Tween
var _duck_tw: Tween
var _hush_from: String = ""
## One fade tween per player: a player reused before its fade-out ended must not
## be stopped by that old tween.
var _fades: Array[Tween] = [null, null]
## scenes.json id of the story scene the music follows, "" = none (AU-01).
var scene: String = ""
## navi.json `audio` (AU-02 bands, fades, omen boost).
var navi_cfg: Dictionary = {}
## Виток the layer follows; -1 = Navi.level (checks and tests set it).
var navi_level: int = -1
## True while the Навь layer is up.
var navi_on: bool = false
## Band row of the layer now ({} = off).
var navi_row: Dictionary = {}
var _navi: AudioStreamPlayer
## True once the game is closing (CheckExit): no theme, layer or stinger starts.
var closed: bool = false
var _navi_tw: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_theme_bus()
	if keys.is_empty():
		keys = (DarkAudio.load_config(DarkAudio.CONFIG_PATH).get("keys", {}) as Dictionary)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = THEME_BUS if AudioServer.get_bus_index(THEME_BUS) >= 0 else MUSIC_BUS
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)
	_stg = AudioStreamPlayer.new()
	_stg.bus = MUSIC_BUS
	add_child(_stg)
	if navi_cfg.is_empty():
		navi_cfg = (Navi.table().get("audio", {}) as Dictionary)
	ensure_navi_bus()
	_navi = AudioStreamPlayer.new()
	_navi.bus = NAVI_BUS if AudioServer.get_bus_index(NAVI_BUS) >= 0 else MUSIC_BUS
	_navi.volume_db = SILENT_DB
	add_child(_navi)

func _exit_tree() -> void:
	for p: AudioStreamPlayer in _players + ([_stg] if _stg else []) + ([_navi] if _navi else []):
		p.stop()
		p.stream = null
	_streams.clear()
	_slots.clear()

# ---------------- pure helpers (unit-tested) ----------------

## Theme key for a room: lair = the location boss (until it falls), haven = the
## rest-stop theme (music.haven), anything else = the location theme (see loc_theme).
static func theme_for(stage: String, lib: String, boss: String, boss_down: bool, c: Dictionary) -> String:
	match stage:
		"base":
			return "base"
		"haven":
			return String(c.get("haven", "base"))
		"lair":
			if not boss_down and (c.get("tracks", {}) as Dictionary).has("boss_" + boss):
				return "boss_" + boss
	return lib

## The location theme of a locations.json row: its `music` key when set (tiers
## 4-5 have their own themes while their `lib` still drives ambience and
## footsteps, audio-director TZ A-01), else its `lib`.
static func loc_theme(loc: Dictionary) -> String:
	return String(loc.get("music", loc.get("lib", "swamp")))

## The boss whose battle theme the lair plays: the boss holding the lair this run
## (`row` = RunDirector.loc_row(), where the alt boss, Баба Яга, takes turns with
## the location boss), falling back to the location boss when the one in the lair
## has no `boss_<id>` theme in `tracks` (audio-director TZ A-02).
static func lair_boss(loc: Dictionary, row: Dictionary, c: Dictionary) -> String:
	var boss := String(loc.get("boss", ""))
	var here := String(row.get("boss", boss))
	if (c.get("tracks", {}) as Dictionary).has("boss_" + here):
		return here
	return boss

## Theme of beat `beat` of a scenes.json row (AU-01): its music[beat], "keep"
## when the row has no music for it (the music goes on), "" = silence.
static func scene_theme(row: Dictionary, beat: String) -> String:
	var m: Variant = row.get("music", {})
	if not m is Dictionary:
		return "keep"
	return String((m as Dictionary).get(beat, "keep"))

## Cross-fade (s) into beat `beat` of a scenes.json row: music_fade[beat], else
## `fallback` (music.scene_fade).
static func scene_fade_of(row: Dictionary, beat: String, fallback: float) -> float:
	var f: Variant = row.get("music_fade", {})
	return float((f as Dictionary).get(beat, fallback)) if f is Dictionary else fallback

## Band row of the Навь layer at виток `level` (AU-02): the last of `bands`
## (ascending `from`) with from <= level; {} below the first (виток 0: no layer).
static func navi_band(level: int, bands: Array) -> Dictionary:
	var out: Dictionary = {}
	for b: Variant in bands:
		if b is Dictionary and int((b as Dictionary).get("from", 1)) <= level:
			out = b
	return out

## Pitch of the Навь layer (written on C) for a theme root of `root` semitones
## from C, brought to the nearest octave (-6..+5): 2^(r/12).
static func navi_pitch(root: float) -> float:
	var r := fposmod(root + 6.0, 12.0) - 6.0
	return pow(2.0, r / 12.0)

## True when the room holding the hero is underground (LevelGen depth band != 0).
static func is_under(level: Dictionary, room_i: int) -> bool:
	var rooms: Array = level.get("rooms", [])
	if room_i < 0 or room_i >= rooms.size():
		return false
	return int((rooms[room_i] as Dictionary).get("band", 0)) != 0

## Every file named by the `tracks` table (all stems).
static func files_of(c: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k: String in c.get("tracks", {}):
		var row: Dictionary = c.tracks[k]
		for f: String in STEMS:
			if row.has(f) and not out.has(String(row[f])):
				out.append(String(row[f]))
	return out

static func file_path(file: String) -> String:
	return DIR + file + ".ogg"

## Stem fields of a theme row in sync order, keeping only those `have` lists
## (the files that loaded). Index in the result = AudioStreamSynchronized index.
static func stem_slots(row: Dictionary, have: Array) -> Array[String]:
	var out: Array[String] = []
	for f: String in STEMS:
		if row.has(f) and have.has(f):
			out.append(f)
	return out

## Target dB of each stem of a location theme (A-03): {file, cave, fight}.
## Cave and surface swap on `under`; the fight stem is up at `fight_db` while
## `in_fight`, whatever the depth (it works independently of the cave stem).
static func stem_levels(in_fight: bool, is_cave: bool, c: Dictionary) -> Dictionary:
	return {
		"file": SILENT_DB if is_cave else 0.0,
		"cave": 0.0 if is_cave else SILENT_DB,
		"fight": float(c.get("fight_db", 0.0)) if in_fight else SILENT_DB,
	}

## Target dB of the p2 stem of a boss theme at boss `phase` (A-04): silent in
## phase 1, p2_db in phase 2, +p3_boost dB for each phase after.
static func p2_level(phase: int, c: Dictionary) -> float:
	if phase < 2:
		return SILENT_DB
	return float(c.get("p2_db", 0.0)) + float(c.get("p3_boost", 2.0)) * float(phase - 2)

## Seconds until the next `quant` point of a track at `bpm` (`bpb` beats a bar):
## "beat" / "bar" = the next one (0 when on it now), anything else = 0.
## `pos` < 0 (no track) = 0.
static func quant_delay(pos: float, bpm: float, quant: String, bpb: int = 4) -> float:
	if pos < 0.0 or bpm <= 0.0:
		return 0.0
	var unit := 60.0 / bpm
	match quant:
		"beat":
			pass
		"bar":
			unit *= float(maxi(1, bpb))
		_:
			return 0.0
	var to_next := unit - fmod(pos, unit)
	return 0.0 if to_next >= unit - 0.0005 else to_next

## Stinger row of `id` (music.stingers), {} when unknown.
static func stinger_row(c: Dictionary, id: String) -> Dictionary:
	var v: Variant = (c.get("stingers", {}) as Dictionary).get(id, {})
	return v if v is Dictionary else {}

## Stinger id of event `ev` (music.events), "" when the event plays none.
static func stinger_for(c: Dictionary, ev: String) -> String:
	return String((c.get("events", {}) as Dictionary).get(ev, ""))

## Theme level while ducked under a stinger: the stinger's duck_db (0 = none).
static func duck_level(row: Dictionary) -> float:
	return clampf(float(row.get("duck_db", 0.0)), SILENT_DB, 0.0)

## True if a rune of rarity `rar` taken into `slot` plays stg_rune_legend:
## music.rune_rarities lists the rarities, music.rune_slots the slots (duo, legend).
static func rune_is_legend(c: Dictionary, rar: String, slot: String) -> bool:
	return (c.get("rune_rarities", ["epic"]) as Array).has(rar) or (c.get("rune_slots", ["legend", "duo"]) as Array).has(slot)

# ---------------- buses ----------------

## Adds the Theme bus (into Music) if the layout lacks it. Safe to call again.
static func ensure_theme_bus() -> void:
	if AudioServer.get_bus_index(MUSIC_BUS) < 0 or AudioServer.get_bus_index(THEME_BUS) >= 0:
		return
	AudioServer.add_bus(AudioServer.get_bus_index(MUSIC_BUS))
	var i := AudioServer.get_bus_index(MUSIC_BUS) - 1
	AudioServer.set_bus_name(i, THEME_BUS)
	AudioServer.set_bus_send(i, MUSIC_BUS)

## Adds the MusicNavi bus (sends into Music, a chorus and a distortion, both
## idle) when the layout lacks it (AU-02). Safe to call again.
static func ensure_navi_bus() -> void:
	if AudioServer.get_bus_index(MUSIC_BUS) < 0:
		return
	var bi := AudioServer.get_bus_index(NAVI_BUS)
	if bi < 0:
		AudioServer.add_bus(AudioServer.get_bus_index(MUSIC_BUS))
		bi = AudioServer.get_bus_index(MUSIC_BUS) - 1
		AudioServer.set_bus_name(bi, NAVI_BUS)
		AudioServer.set_bus_send(bi, MUSIC_BUS)
	if _bus_effect(bi, "AudioEffectChorus") == null:
		var ch := AudioEffectChorus.new()
		ch.wet = 0.0
		AudioServer.add_bus_effect(bi, ch)
	if _bus_effect(bi, "AudioEffectDistortion") == null:
		var ds := AudioEffectDistortion.new()
		ds.drive = 0.0
		ds.mode = AudioEffectDistortion.MODE_OVERDRIVE
		AudioServer.add_bus_effect(bi, ds)
		AudioServer.set_bus_effect_enabled(bi, AudioServer.get_bus_effect_count(bi) - 1, false)

## A-07: the Music compressor keyed by SFX (last on Music), the Master glue
## compressor and hard limiter (last on Master), values from audio.json `mix`.
## Adds what is missing, keeps the compressor last; safe to call again.
static func ensure_mix(m: Dictionary) -> void:
	if not m.is_empty():
		mix_cfg = m
	m = mix_cfg
	var mi := AudioServer.get_bus_index(MUSIC_BUS)
	if mi >= 0 and m.has("music_comp"):
		var c := _take_effect(mi, "AudioEffectCompressor") as AudioEffectCompressor
		if c == null:
			c = AudioEffectCompressor.new()
		_apply_comp(c, m.music_comp as Dictionary)
		AudioServer.add_bus_effect(mi, c)
	if m.has("master_limiter"):
		var lim := _take_effect(0, "AudioEffectHardLimiter") as AudioEffectHardLimiter
		var mc := _take_effect(0, "AudioEffectCompressor") as AudioEffectCompressor
		if m.has("master_comp"):
			if mc == null:
				mc = AudioEffectCompressor.new()
			_apply_comp(mc, m.master_comp as Dictionary)
			AudioServer.add_bus_effect(0, mc)
		if lim == null:
			lim = AudioEffectHardLimiter.new()
		var l: Dictionary = m.master_limiter
		lim.ceiling_db = float(l.get("ceiling_db", -1.0))
		lim.pre_gain_db = float(l.get("pre_gain_db", 0.0))
		lim.release = float(l.get("release", 0.1))
		AudioServer.add_bus_effect(0, lim)

static func _apply_comp(c: AudioEffectCompressor, d: Dictionary) -> void:
	c.threshold = float(d.get("threshold", -24.0))
	c.ratio = float(d.get("ratio", 3.0))
	c.attack_us = float(d.get("attack_us", 5000.0))
	c.release_ms = float(d.get("release_ms", 250.0))
	c.gain = float(d.get("gain", 0.0))
	c.mix = float(d.get("mix", 1.0))
	c.sidechain = StringName(String(d.get("sidechain", "")))

## Removes the first effect of class `cls` from bus `bi` and returns it (null if none).
## First effect of class `cls` on bus `bi` (left in place), null if none.
static func _bus_effect(bi: int, cls: String) -> AudioEffect:
	for k in AudioServer.get_bus_effect_count(bi):
		var e := AudioServer.get_bus_effect(bi, k)
		if e.is_class(cls):
			return e
	return null

static func _take_effect(bi: int, cls: String) -> AudioEffect:
	for k in AudioServer.get_bus_effect_count(bi):
		var e := AudioServer.get_bus_effect(bi, k)
		if e.is_class(cls):
			AudioServer.remove_bus_effect(bi, k)
			return e
	return null

# ---------------- what Audio tells us ----------------

## Main menu on screen.
func on_title() -> void:
	_director = null
	scene = ""
	_navi_to({})
	play_theme("title")

## The base (застава) entered.
func on_base() -> void:
	_director = null
	scene = ""
	_navi_to({})
	play_theme("base")

## A story scene of scenes.json started (AU-01): its music["*"] plays. A scene
## without music changes nothing (old behaviour, AU-01 edge case 6).
func on_scene(scene_id: String) -> void:
	on_beat(scene_id, "*")

## Beat `beat` of scene `scene_id` reached: music[beat] over scene_fade s
## ("keep" / none = nothing changes, "" = silence, the ambient stays). The Навь
## layer and the cave stem rest while a scene with music runs.
func on_beat(scene_id: String, beat: String) -> void:
	var row: Dictionary = Tune.table("scenes").get(scene_id, {})
	var key := scene_theme(row, beat)
	if key == "keep":
		return
	scene = scene_id
	_navi_to({})
	_set_under(false, 0.01)
	play_theme(key, scene_fade_of(row, beat, float(cfg.get("scene_fade", 2.0))))

## A story scene ended: nothing changes, the next stage sets the music
## (on_room, on_base, another on_scene or the run summary).
func on_scene_end() -> void:
	pass

## The run summary opened (AU-01 rule 8): a win plays stg_run_win here; over the
## finale / base themes it ducks them by summary_duck_db instead of stopping them.
func on_summary(outcome: String) -> void:
	scene = ""
	_navi_to({})
	if outcome != "win":
		return
	var id := stinger_for(cfg, "run_win")
	if current in ["finale", "base"]:
		var row := stinger_row(cfg, id).duplicate()
		if not row.is_empty():
			row.erase("stop")
			row["duck_db"] = float(cfg.get("summary_duck_db", -9.0))
			stinger(id, row)
			return
	stinger(id)

## The omen post of a boss law rose (AU-02 rule 6): the Навь layer comes up by
## omen_boost_db for `t` s.
func on_omen(t: float) -> void:
	if not navi_on or _navi == null:
		return
	var base := float(navi_row.get("db", SILENT_DB))
	var up := base + float(navi_cfg.get("omen_boost_db", 6.0))
	if _navi_tw != null and _navi_tw.is_valid():
		_navi_tw.kill()
	_navi_tw = create_tween()
	_navi_tw.tween_property(_navi, "volume_db", up, 0.3)
	_navi_tw.tween_interval(maxf(0.0, t - 0.6))
	_navi_tw.tween_property(_navi, "volume_db", base, 0.3)

## Виток the Навь layer follows (navi_level, else Navi.level).
func _level() -> int:
	return navi_level if navi_level >= 0 else Navi.level

## Brings the Навь layer to band `row` ({} = off) at the pitch of the theme now.
func _navi_to(row: Dictionary) -> void:
	if _navi == null:
		return
	var was := navi_on
	navi_on = not row.is_empty()
	navi_row = row
	if _navi_tw != null and _navi_tw.is_valid():
		_navi_tw.kill()
	if not navi_on:
		if was and _navi.playing:
			_navi_tw = create_tween()
			_navi_tw.tween_property(_navi, "volume_db", SILENT_DB, float(navi_cfg.get("fade_out", 2.0)))
			_navi_tw.tween_callback(_navi.stop)
		return
	var bi := AudioServer.get_bus_index(NAVI_BUS)
	if bi >= 0:
		var ch := _bus_effect(bi, "AudioEffectChorus") as AudioEffectChorus
		if ch != null:
			ch.wet = clampf(float(row.get("wet", 0.0)), 0.0, 1.0)
		var drive := float(row.get("drive", 0.0))
		for k in AudioServer.get_bus_effect_count(bi):
			var ds := AudioServer.get_bus_effect(bi, k) as AudioEffectDistortion
			if ds != null:
				ds.drive = clampf(drive, 0.0, 1.0)
				AudioServer.set_bus_effect_enabled(bi, k, drive > 0.0)
	_navi.pitch_scale = navi_pitch(float(DarkAudio.key_for({ "keys": keys }, current).root))
	if _navi.stream == null:
		var path := file_path(String(navi_cfg.get("file", "mus_navi_layer")))
		if not ResourceLoader.exists(path):
			return
		_navi.stream = load(path) as AudioStream
		if _navi.stream is AudioStreamOggVorbis:
			(_navi.stream as AudioStreamOggVorbis).loop = true
	if closed:
		return
	if not _navi.playing:
		_navi.volume_db = SILENT_DB
		_navi.play()
	_navi_tw = create_tween()
	_navi_tw.tween_property(_navi, "volume_db", float(row.get("db", SILENT_DB)), float(navi_cfg.get("fade_in", 3.0)))

## RunDirector.room_started.
func on_room(stage: String, dir: Node) -> void:
	_director = weakref(dir) if stage != "base" else null
	scene = ""
	_boss_down = false
	miniboss = false
	hushed = false
	var run: Object = dir.get("run") if dir != null else null
	var tier := RunRoute.key(int(run.get("tier"))) if run != null else "1"  # the route's location (LD-4)
	var loc: Dictionary = Tune.table("locations").get(tier, {})
	# boss-fights.md §3.6: the lair's boss this run (the alt boss takes turns);
	# it plays its own theme when it has one, else the location boss's theme
	var row: Dictionary = dir.call("loc_row") if dir != null and dir.has_method("loc_row") else loc
	play_theme(theme_for(stage, loc_theme(loc), lair_boss(loc, row, cfg), false, cfg))
	_set_under(false, 0.01)
	# AU-02: the Навь layer under the rooms of a run (not the base / the rest stop)
	var lv := _level()
	_navi_to(navi_band(lv, navi_cfg.get("bands", [])) if lv > 0 and not stage in ["base", "haven"] else {})

## A boss fell: stg_boss_down (stg_run_win for the last one, music.final_boss),
## and the battle theme gives way to the location's underground stem.
func on_boss_killed(boss_id: String = "") -> void:
	_boss_down = true
	if boss_id != "" and boss_id == String(cfg.get("final_boss", "koschei")):
		# the run is won: stg_boss_down now, stg_run_win waits for the run summary
		# (AU-01 rule 8); no location stem under the victory scenes (Тема 6), whose
		# own music (scenes.json "*") comes in over scene_fade
		on_boss_down()
		play_theme("", float(cfg.get("scene_fade", 2.0)))
		_set_under(false, 0.01)
		_navi_to({})
		return
	else:
		on_boss_down()
	if current.begins_with("boss_"):
		play_theme(_location_lib(), float(cfg.get("boss_out_fade", 4.0)))
		_set_under(bool(cfg.get("after_boss_under", true)), 0.01)

## First `woke` of an enemy in a combat room: the fight stem comes up (A-03).
func on_fight_start() -> void:
	if fight or hushed:
		return
	fight = true
	_fight_to(true, float(cfg.get("fight_in", 1.0)), true)

## The room's doors opened (cleared): the fight stem falls, stg_room_clear.
func on_doors_opened() -> void:
	var was := fight
	if was and not _boss_down:
		on_room_clear()
	fight = false
	miniboss = false
	_boost_to(0.0, float(cfg.get("fight_out", 3.0)))
	_fight_to(false, float(cfg.get("fight_out", 3.0)), false)

## A хозяин места woke (A-05): stg_miniboss_in, the fight stem at once and +mb_boost dB.
func on_miniboss_woke() -> void:
	stinger(stinger_for(cfg, "miniboss_in"))
	miniboss = true
	fight = true
	_fight_to(true, float(cfg.get("fight_in", 1.0)), false)
	_boost_to(float(cfg.get("mb_boost", 2.0)), float(cfg.get("fight_in", 1.0)))

## The хозяин места died: stg_miniboss_down, the fight stem fades over fight_out.
func on_miniboss_died() -> void:
	stinger(stinger_for(cfg, "miniboss_down"))
	miniboss = false
	fight = false
	_boost_to(0.0, float(cfg.get("fight_out", 3.0)))
	_fight_to(false, float(cfg.get("fight_out", 3.0)), false)

## LairBoss.phase_changed (A-04): stg_boss_phase on the beat, the p2 stem in over
## p2_in s (phase 3: +p3_boost dB).
func on_boss_phase(p: int) -> void:
	if p <= boss_phase or not current.begins_with("boss_"):
		return
	boss_phase = p
	on_boss_phase_stinger()
	var sync := _sync()
	var i := _slot("p2")
	if sync == null or i < 0:
		return
	if _p2_tw != null and _p2_tw.is_valid():
		_p2_tw.kill()
	_p2_tw = create_tween()
	_p2_tw.tween_method(func(db: float) -> void: sync.set_sync_stream_volume(i, db), sync.get_sync_stream_volume(i), p2_level(p, cfg), float(cfg.get("p2_in", 0.5)))

## The music hushes (A-04 §4: the room of Горыныч's shield, story-beats run 4):
## the theme fades out over hush_fade s, the ambient stays; off brings it back.
func hush(on: bool) -> void:
	if on == hushed:
		return
	hushed = on
	if on:
		_hush_from = current
		play_theme("", float(cfg.get("hush_fade", 1.5)))
	elif _hush_from != "":
		play_theme(_hush_from, float(cfg.get("hush_fade", 1.5)))

## Stinger events (A-06), one per EVENTS entry.
func on_room_clear() -> void:
	stinger(stinger_for(cfg, "room_clear"))

func on_boss_down() -> void:
	stinger(stinger_for(cfg, "boss_down"))

func on_hero_death() -> void:
	fight = false
	stinger(stinger_for(cfg, "hero_death"))

func on_rune_legend() -> void:
	stinger(stinger_for(cfg, "rune_legend"))

func on_run_win() -> void:
	stinger(stinger_for(cfg, "run_win"))

func on_miniboss_in() -> void:
	on_miniboss_woke()

func on_miniboss_down() -> void:
	on_miniboss_died()

func on_boss_phase_stinger() -> void:
	stinger(stinger_for(cfg, "boss_phase"))

# ---------------- playback ----------------

## Cross-fades to theme `key` (audio.json music.tracks); unknown key = fade out.
func play_theme(key: String, fade: float = -1.0) -> void:
	if closed or key == current or _players.is_empty():
		return
	current = key
	fight = false
	boss_phase = 1
	if fade < 0.0:
		fade = float(cfg.get("fade", 2.5))
	var old := _players[_cur]
	_kill_fade(_cur)
	for tw: Tween in [_fight_tw, _p2_tw, _boost_tw]:
		if tw != null and tw.is_valid():
			tw.kill()
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", SILENT_DB, fade)
		tw.tween_callback(old.stop)
		_fades[_cur] = tw
	var row: Dictionary = (cfg.get("tracks", {}) as Dictionary).get(key, {})
	var s := _stream_for(row)
	if s == null:
		return
	_cur = 1 - _cur
	_kill_fade(_cur)
	var p := _players[_cur]
	p.stream = s
	var sync := s as AudioStreamSynchronized
	if sync != null:  # cached streams keep the levels of their last use
		var lv := stem_levels(false, false, cfg)
		for f: String in STEMS:
			var i := _slot(f)
			if i >= 0:
				sync.set_sync_stream_volume(i, float(lv.get(f, SILENT_DB)))
	p.volume_db = SILENT_DB
	p.play()
	_fades[_cur] = create_tween()
	_fades[_cur].tween_property(p, "volume_db", _row_db(key), fade)

## Plays stinger `id` (music.stingers) on the stinger player, quantized to the
## theme's beat / bar, transposed to its key when `tonal`; the themes duck by
## duck_db for its length (stop = the theme stops for good). Unknown id / file: no-op.
## `over` replaces the stinger's row (on_summary: a duck in place of the stop).
func stinger(id: String, over: Dictionary = {}) -> void:
	var row := over if not over.is_empty() else stinger_row(cfg, id)
	if row.is_empty() or _stg == null or not is_inside_tree():
		return
	var path := file_path(String(row.get("file", id)))
	if not ResourceLoader.exists(path):
		return
	var s := load(path) as AudioStream
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = false
	stinger_log.append(id)
	var k := DarkAudio.key_for({ "keys": keys }, current)
	var delay := quant_delay(_pos(), float(k.bpm), String(row.get("quant", "none")), int(cfg.get("beats_per_bar", 4)))
	var pitch := DarkAudio.pitch_of(float(k.root)) if bool(row.get("tonal", false)) else 1.0
	if delay > 0.0:
		get_tree().create_timer(delay, true, false, true).timeout.connect(_start_stinger.bind(s, row, pitch))
	else:
		_start_stinger(s, row, pitch)

func _start_stinger(s: AudioStream, row: Dictionary, pitch: float) -> void:
	if closed or not is_inside_tree():
		return
	_stg.stream = s
	_stg.volume_db = float(row.get("db", 0.0))
	_stg.pitch_scale = clampf(pitch, 0.25, 4.0)
	_stg.play()
	if bool(row.get("stop", false)):
		play_theme("", float(cfg.get("duck_attack", 0.08)))
	var duck := duck_level(row)
	var bi := AudioServer.get_bus_index(THEME_BUS)
	if duck >= -0.01 or bi < 0:
		return
	if _duck_tw != null and _duck_tw.is_valid():
		_duck_tw.kill()
	var dur := s.get_length() / maxf(0.25, _stg.pitch_scale)
	var att := float(cfg.get("duck_attack", 0.08))
	var rel := float(cfg.get("duck_release", 0.6))
	_duck_tw = create_tween()
	var setv := func(db: float) -> void: AudioServer.set_bus_volume_db(bi, db)
	_duck_tw.tween_method(setv, AudioServer.get_bus_volume_db(bi), duck, att)
	_duck_tw.tween_interval(maxf(0.0, dur - att - rel))
	_duck_tw.tween_method(setv, duck, 0.0, rel)

func _row_db(key: String) -> float:
	var row: Dictionary = (cfg.get("tracks", {}) as Dictionary).get(key, {})
	return float(row.get("db", cfg.get("db", -10.0)))

func _kill_fade(i: int) -> void:
	if _fades[i] != null and _fades[i].is_valid():
		_fades[i].kill()
	_fades[i] = null

## Loads a theme: a plain looping Ogg, or an AudioStreamSynchronized of its stems.
func _stream_for(row: Dictionary) -> AudioStream:
	var file := String(row.get("file", ""))
	if file == "":
		return null
	var key := file
	if _streams.has(key):
		return _streams[key]
	var loaded: Dictionary = {}
	for f: String in STEMS:
		if row.has(f):
			var a := _ogg(String(row[f]))
			if a != null:
				loaded[f] = a
	if not loaded.has("file"):
		return null
	var slots := stem_slots(row, loaded.keys())
	var s: AudioStream = loaded.file
	if slots.size() > 1:
		var sync := AudioStreamSynchronized.new()
		sync.stream_count = slots.size()
		for i in slots.size():
			sync.set_sync_stream(i, loaded[slots[i]])
			sync.set_sync_stream_volume(i, 0.0 if i == 0 else SILENT_DB)
		s = sync
	var map: Dictionary = {}
	for i in slots.size():
		map[slots[i]] = i
	_slots[key] = map
	_streams[key] = s
	return s

func _ogg(file: String) -> AudioStream:
	var path := file_path(file)
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStream
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	return s

## Sync index of stem `field` in the theme playing now, -1 if it has none.
func _slot(field: String) -> int:
	var row: Dictionary = (cfg.get("tracks", {}) as Dictionary).get(current, {})
	var map: Dictionary = _slots.get(String(row.get("file", "")), {})
	return int(map.get(field, -1))

func _sync() -> AudioStreamSynchronized:
	var p := _players[_cur] if not _players.is_empty() else null
	return p.stream as AudioStreamSynchronized if p != null else null

## Playback position of the theme (s), -1 when none plays.
func _pos() -> float:
	if _players.is_empty() or current == "" or not _players[_cur].playing:
		return -1.0
	return _players[_cur].get_playback_position()

func _location_lib() -> String:
	var d: Node = _director.get_ref() as Node if _director != null else null
	var run: Object = d.get("run") if d != null else null
	var tier := RunRoute.key(int(run.get("tier"))) if run != null else "1"  # the route's location (LD-4)
	return loc_theme(Tune.table("locations").get(tier, {}) as Dictionary)

## Fades the fight stem to its level for `v` over `t` s; `quantize` waits for
## the next beat of the theme first (A-03 §3).
func _fight_to(v: bool, t: float, quantize: bool) -> void:
	var sync := _sync()
	var i := _slot("fight")
	if sync == null or i < 0:
		return
	if _fight_tw != null and _fight_tw.is_valid():
		_fight_tw.kill()
	_fight_tw = create_tween()
	if quantize:
		var k := DarkAudio.key_for({ "keys": keys }, current)
		var d := quant_delay(_pos(), float(k.bpm), "beat")
		if d > 0.0:
			_fight_tw.tween_interval(d)
	var to := float(stem_levels(v, under, cfg).fight)
	_fight_tw.tween_method(func(db: float) -> void: sync.set_sync_stream_volume(i, db), sync.get_sync_stream_volume(i), to, t)

## Theme level offset (A-05: +mb_boost while a хозяин места fights) over `t` s.
func _boost_to(db: float, t: float) -> void:
	if _players.is_empty() or current == "" or not _players[_cur].playing:
		return
	_kill_fade(_cur)
	if _boost_tw != null and _boost_tw.is_valid():
		_boost_tw.kill()
	_boost_tw = create_tween()
	_boost_tw.tween_property(_players[_cur], "volume_db", _row_db(current) + db, t)

## Swaps the surface and cave stems of the playing location theme.
func _set_under(v: bool, fade: float = -1.0) -> void:
	under = v
	var sync := _sync()
	var ci := _slot("cave")
	var si := _slot("file")
	if sync == null or ci < 0 or si < 0:
		return
	if fade < 0.0:
		fade = float(cfg.get("cave_fade", 3.0))
	if _cave_tw != null and _cave_tw.is_valid():
		_cave_tw.kill()
	var from := sync.get_sync_stream_volume(ci)
	var to := float(stem_levels(fight, v, cfg).cave)
	_cave_tw = create_tween()
	_cave_tw.tween_method(func(db: float) -> void:
		sync.set_sync_stream_volume(ci, db)
		# surface stem mirrors the cave one on an equal-power curve
		var lin := db_to_linear(db)
		sync.set_sync_stream_volume(si, linear_to_db(maxf(sqrt(maxf(1.0 - lin * lin, 0.0)), 0.001))), from, to, fade)

func _process(dt: float) -> void:
	_poll_t -= dt
	if _poll_t > 0.0 or _director == null:
		return
	_poll_t = float(cfg.get("poll", 0.3))
	var d: Node = _director.get_ref() as Node
	if d == null or current.begins_with("boss_") or scene != "":
		return
	var w: Object = d.get("world")
	var lr: Object = w.get("level_room") if w != null else null
	var ho: Variant = w.get("player") if w != null else null
	# a freed hero (room cleared this frame) must not be cast: check before the cast
	if lr == null or not is_instance_valid(lr) or ho == null or not is_instance_valid(ho):
		return
	var hero := ho as Node2D
	if hero == null:
		return
	var v := is_under(lr.get("level") as Dictionary, int(lr.call("room_at", hero.global_position)))
	if v != under:
		_set_under(v)
