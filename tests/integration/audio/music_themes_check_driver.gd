## Music themes check (audio-director TZ A-01, A-02; design/audio/music.md): a
## normal launch -> base -> gate -> a run, then the director enters the level
## and the lair of every tier 1-5 (and the lair of the alt boss, Баба Яга, on
## tier 2), logging Audio.music.current each time: tiers 4/5 play bridge /
## koschei, every lair plays its boss's theme.
## Uses the real slot files (deletes them): cloud workspace only. Run:
##   godot --headless -s res://tests/integration/audio/music_themes_check.gd
## Writes user://music_themes_check/log.txt; exit code = failed checks > 0.
extends Node

const EXPECT_LEVEL: Array[String] = ["", "swamp", "forest", "frost", "bridge", "koschei"]

var out_dir: String = "user://music_themes_check"
var _fails: int = 0
var _lines: PackedStringArray = []
var root: Window

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = get_tree().root
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[music-themes] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _wait(cond: Callable, frames: int = 900) -> bool:
	for i in frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

func _secs(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout

func _find(cls: Variant) -> Node:
	for n in root.find_children("*", "", true, false):
		if is_instance_of(n, cls):
			return n
	return null

func _music() -> MusicPlayer:
	return root.get_node("Audio").get("music") as MusicPlayer

func _state(m: MusicPlayer) -> String:
	var p := m._players[m._cur]
	var file := p.stream.resource_path if p.stream is AudioStreamOggVorbis else ""
	if p.stream is AudioStreamSynchronized:
		file = (p.stream as AudioStreamSynchronized).get_sync_stream(0).resource_path + " + cave stem"
	return "current=%s (playing %s, %s)" % [m.current, p.playing, file.get_file()]

func _enter(d: RunDirector, tier: int, stage: String, alt: bool = false) -> void:
	d.run.tier = tier
	d.run.stage = stage
	d.run.room_k = 1
	d.run.hp = d.run.max_hp
	if Tune.table("locations").get(str(tier), {}).has("alt_boss"):
		d._alt_pick["%d:%d" % [d.run.run_seed, tier]] = alt
	d.world.player.inv = 1.0e6
	d.enter_room()
	await _secs(1.0)

func _run() -> void:
	var m := _music()
	var ok := await _wait(func() -> bool: return _find(MainMenu) != null)
	_ok(ok, "the main menu opens")
	var mm := _find(MainMenu) as MainMenu
	for i in range(1, SaveSlots.SLOTS + 1):
		SaveSlots.delete_slot(i)
	mm.start.emit(1, true)
	ok = await _wait(func() -> bool: return _find(DifficultyChoiceScreen) != null or _find(Prologue) != null)
	if _find(DifficultyChoiceScreen) != null:
		(_find(DifficultyChoiceScreen) as DifficultyChoiceScreen).take(1)
	ok = await _wait(func() -> bool: return _find(Prologue) != null)
	(_find(Prologue) as Prologue).call("_finish")
	var w := _find(World) as World
	ok = await _wait(func() -> bool: return w.director != null and w.director.phase == "base")
	var d := w.director
	d.base.use("gate")
	ok = await _wait(func() -> bool: return d.run != null and d.phase != "base")
	ok = await _wait(func() -> bool: return d.screen is RuneOfferScreen, 300)
	if ok:
		(d.screen as RuneOfferScreen).take(0)
	ok = await _wait(func() -> bool: return d.phase == "level" and d.flow != null, 600)
	_ok(ok, "a run is on (phase %s)" % d.phase)
	if d.screen != null and d.screen.has_method("queue_free"):
		d.screen.queue_free()
	w.player.scripted = true
	for tier in range(1, 6):
		await _enter(d, tier, "room")
		var loc: Dictionary = Tune.table("locations").get(str(tier), {})
		_ok(m.current == EXPECT_LEVEL[tier], "tier %d %s, level: %s" % [tier, loc.get("name", ""), _state(m)])
		await _enter(d, tier, "lair")
		var boss := String(loc.get("boss", ""))
		_ok(m.current == "boss_" + boss, "tier %d lair of %s: %s" % [tier, boss, _state(m)])
		if loc.has("alt_boss"):
			await _enter(d, tier, "lair", true)
			var alt := String((loc.alt_boss as Dictionary).get("boss", ""))
			_ok(m.current == "boss_" + alt, "tier %d lair of the alt boss %s: %s" % [tier, alt, _state(m)])
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	get_tree().paused = false
	CheckExit.quit(self, 1 if _fails > 0 else 0)
