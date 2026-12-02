## Location art preload check (bug 2026-12-01: entering a new location froze the
## game for ~15 s; LevelPreload, assets/data/level_preload.json).
##
## Check mode (`--preload-check=<dir>`): after the run's first room, for each
## location 2..5 and then 1: the level of the room before is cleared, the
## location's art is requested through LevelPreload and waited for, and only
## then is the location's level started. Every asset that start_level still had
## to read from disk (not cached before it, cached after it) is a cold load: more
## than COLD_MAX of them is a FAIL (the manifest is stale: run the write mode).
## The same for the lair boss ("<key>/lair"). The world build time is logged.
##
## Write mode (add `--preload-write`, optionally `--preload-keys=2,3`): builds
## each location's level on SEEDS and spawns its lair boss (and alt boss), and
## writes every asset then in the cache (less what stays cached with no level,
## for keys other than 1) to assets/data/level_preload.json
## (tools/perf/make_level_preload.sh runs one process per key, so a key's list
## does not depend on what an earlier key loaded).
##
## Started by world.gd with `-- --preload-check=<dir>`; run it with
## `--fresh --save=user://preload_save.json`.
extends Node

## Seeds whose levels make up the manifest (decor and packs differ by seed).
const SEEDS: Array[int] = [11, 2024, 31337, 4242, 777, 90001]
## Seed of the level played in the check (not one of SEEDS).
const CHECK_SEED: int = 5150
## Cold loads one location may still have (a rare decor variant no SEEDS level
## had). More means the manifest misses something real.
const COLD_MAX: int = 3
## Where assets live (imported files show as <file>.import in the project).
const ROOTS: Array[String] = ["res://assets", "res://scenes", "res://src"]
const RES_EXT: Array[String] = ["tres", "res", "tscn", "gdshader", "shader", "material"]

var out_dir: String = "user://preload_check"
var _w: World
var _log: PackedStringArray = []
var _fail: int = 0
var _all: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 3
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[preload-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Every loadable asset path of the project (imported files and resources).
static func asset_paths() -> Array[String]:
	var out: Array[String] = []
	for r in ROOTS:
		_walk(r, out)
	out.sort()
	return out

static func _walk(dir: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		var p := dir.path_join(f)
		if f.ends_with(".import"):
			out.append(p.trim_suffix(".import"))
		elif f.get_extension() in RES_EXT:
			out.append(p)
	for sub in d.get_directories():
		if not sub.begins_with("."):
			_walk(dir.path_join(sub), out)

## The asset paths in the resource cache now (images: what LevelPreload loads,
## LevelPreload.KINDS; shaders, fonts and sounds are small and load in place).
func _cached() -> Dictionary:
	var out := {}
	for p in _all:
		if p.get_extension() in LevelPreload.KINDS and ResourceLoader.has_cached(p):
			out[p] = true
	return out

## Clears the room and lets the freed resources go.
func _clear() -> void:
	_w._clear_room()
	for n: Node in get_tree().get_nodes_in_group("enemies"):
		n.queue_free()
	await _frames(6)

## Builds and starts the level of location `key` (linear route: key = tier) on `sd`.
func _enter(key: String, sd: int) -> int:
	var tier := int(key)
	var loc: Dictionary = Tune.table("locations").get(key, {})
	var lib := LevelGen.library(String(loc.get("lib", "swamp")))
	var t := LevelGen.with_tables(LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier), Tune.table("encounters")), tier)
	var lv := LevelGen.build(LevelGen.level_seed(sd, tier), tier, lib, t, { "knight": true, "secret_ok": true, "elites_ok": true })
	_w.tier = tier
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var t0 := Time.get_ticks_msec()
	_w.start_level(lv, rng)
	var ms := Time.get_ticks_msec() - t0
	await _frames(4)
	return ms

## Spawns the lair boss `id` of location `key` (and lets it draw a few frames).
func _boss(id: String) -> void:
	if id == "" or not Tune.table("bosses").has(id):
		return
	var b := LairBoss.make(id)
	_w.spawn_enemy(b, Vector2(600, Tune.f("ground_y")), 0, true, 7)
	await _frames(4)

func _bosses_of(key: String) -> Array[String]:
	var loc: Dictionary = Tune.table("locations").get(key, {})
	var out: Array[String] = [String(loc.get("boss", ""))]
	var alt: Variant = loc.get("alt_boss", {})
	if alt is Dictionary and String((alt as Dictionary).get("boss", "")) != "":
		out.append(String((alt as Dictionary).boss))
	return out

func _keys() -> Array[String]:
	var out: Array[String] = []
	for k: String in Tune.table("locations"):
		if k.is_valid_int() and LevelMode.graph_for(String((Tune.table("locations")[k] as Dictionary).get("lib", ""))):
			out.append(k)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preload-keys="):
			out.assign(Array(a.trim_prefix("--preload-keys=").split(",", false)))
	return out

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	await _frames(20)
	if _w.director and _w.director.screen:
		_w.director.screen.queue_free()
	if _w.director:
		_w.director.set_process(false)  # the check drives its own LevelPreload
	_all = asset_paths()
	_note("%d asset paths in the project" % _all.size())
	if OS.get_cmdline_user_args().has("--preload-write"):
		await _write()
	else:
		await _check_all()
	var f := FileAccess.open(out_dir.path_join("preload-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
	_note("DONE: %d FAIL" % _fail)
	CheckExit.quit(self, 1 if _fail > 0 else 0)

## Write mode: the manifest rows of the keys of this process, merged into the file.
func _write() -> void:
	var m: Dictionary = {}
	var path := ProjectSettings.globalize_path(LevelPreload.PATH)
	if FileAccess.file_exists(LevelPreload.PATH):
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(LevelPreload.PATH))
		if old is Dictionary:
			m = old
	for key in _keys():
		await _clear()
		# What stays cached with no level (core, static caches, the run's first
		# location in this process) is not the key's own: a location other than
		# 1 lists only what it adds. Requesting the first location's art again
		# from its own lair raced the main thread's loads of the same files.
		var base := {} if key == "1" else _cached()
		var seen := {}
		for sd in SEEDS:
			await _clear()
			await _enter(key, sd)
			seen.merge(_cached())
		var lvl: Array = seen.keys().filter(func(p: String) -> bool: return not base.has(p))
		lvl.sort()
		for b in _bosses_of(key):
			await _boss(b)
		var lair: Array = _cached().keys().filter(func(p: String) -> bool: return not seen.has(p))
		lair.sort()
		m[key] = lvl
		m[key + LevelPreload.LAIR] = lair
		_note("location %s: %d level files, %d lair files" % [key, lvl.size(), lair.size()])
	m["_comment"] = "Written by tests/integration/world/preload_check_driver.gd --preload-write (tools/perf/make_level_preload.sh). Assets each location (and \"<key>/lair\": its boss) loads; LevelPreload reads them in the background before the hero enters."
	var keys: Array = m.keys()
	keys.sort()
	var ordered := {}
	for k: String in keys:
		ordered[k] = m[k]
	var f := FileAccess.open(path, FileAccess.WRITE)
	_check(f != null, "manifest written to %s" % path)
	if f:
		f.store_string(JSON.stringify(ordered, "\t") + "\n")

## Check mode: every location enters with (almost) nothing left to read.
func _check_all() -> void:
	var man := LevelPreload.manifest()
	var order: Array[String] = _keys()
	order.erase("1")
	order.append("1")
	for key in order:
		_check(not LevelPreload.paths_for(key, man).is_empty(), "manifest lists the art of location %s" % key)
		for p in LevelPreload.paths_for(key, man) + LevelPreload.paths_for(key + LevelPreload.LAIR, man):
			if not ResourceLoader.exists(p):
				_check(false, "manifest path %s exists" % p)
		await _clear()
		var pre := LevelPreload.new()
		var t0 := Time.get_ticks_msec()
		var n := pre.request(key, man)
		while pre.poll() > 0 and Time.get_ticks_msec() - t0 < 120000:
			await get_tree().process_frame
		_check(pre.done() and pre.failed.is_empty(), "location %s: %d files loaded in the background in %d ms (%d failed)" % [key, n, Time.get_ticks_msec() - t0, pre.failed.size()])
		var before := _cached()
		var ms := await _enter(key, CHECK_SEED)
		var cold: Array = _cached().keys().filter(func(p: String) -> bool: return not before.has(p))
		_check(cold.size() <= COLD_MAX, "location %s: start_level %d ms, %d cold loads %s" % [key, ms, cold.size(), str(cold.slice(0, 8))])
		var lpre := LevelPreload.new()
		lpre.request(key + LevelPreload.LAIR, man)
		lpre.finish()
		var before_b := _cached()
		for b in _bosses_of(key):
			await _boss(b)
		var cold_b: Array = _cached().keys().filter(func(p: String) -> bool: return not before_b.has(p))
		_check(cold_b.size() <= COLD_MAX, "location %s lair: %d cold loads %s" % [key, cold_b.size(), str(cold_b.slice(0, 8))])
		pre.release()
		lpre.release()
