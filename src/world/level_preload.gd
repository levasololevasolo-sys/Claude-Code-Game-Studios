## Background loading of a location's art before the hero walks into it
## (bug 2026-12-01: entering a new location froze the game for ~15 s while its
## textures, enemy sheets and boss art were read in place by start_level).
## The list of resources each location needs comes from
## assets/data/level_preload.json ({"<location key>": [res:// paths]}), written
## by tests/integration/world/preload_check_driver.gd (`--preload-write`).
## `request(key)` starts ResourceLoader threaded loads for every path not yet in
## the cache; `poll()` (called every frame by the owner) takes finished ones and
## holds them, so the later `load()` in start_level gets them from the cache.
## `release()` lets them go once the level holds its own references.
class_name LevelPreload
extends RefCounted

## Suffix of a location's lair key in the manifest ("2/lair": the boss art).
const LAIR: String = "/lair"
## What is preloaded: images only. They are the weight of a location (painted
## backdrops, sheets); fonts, sounds and shaders are few and small, and a
## threaded load of an Ogg stream or a font left RefCounted parts behind at exit.
const KINDS: Array[String] = ["png", "webp", "jpg", "svg"]
## The manifest file.
const PATH: String = "res://assets/data/level_preload.json"

## Paths of resources requested and not yet taken: path -> true.
var pending: Dictionary = {}
## Resources loaded and held: path -> Resource.
var held: Dictionary = {}
## Location keys requested so far: key -> the paths started for it.
var keys: Dictionary = {}
## Paths that failed to load (logged once).
var failed: Array[String] = []

static var _manifest: Dictionary = {}

## The manifest ({} when the file is missing). Read once.
static func manifest() -> Dictionary:
	if _manifest.is_empty() and FileAccess.file_exists(PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_manifest = parsed if parsed is Dictionary else {}
	return _manifest

## The resource paths location `key` needs (manifest `m`; [] when unknown). Pure.
static func paths_for(key: String, m: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var v: Variant = m.get(key, [])
	if v is Array:
		for p: Variant in v:
			if p is String and String(p).begins_with("res://") and String(p).get_extension() in KINDS:
				out.append(String(p))
	return out

## Starts loading location `key` in the background. Returns how many threaded
## loads were started (0 when everything is cached already or the key is known).
func request(key: String, m: Dictionary = {}) -> int:
	if key == "" or keys.has(key):
		return 0
	var mine: Array[String] = []
	keys[key] = mine
	for p in paths_for(key, m if not m.is_empty() else manifest()):
		if pending.has(p):
			mine.append(p)
			continue
		if held.has(p) or ResourceLoader.has_cached(p) or not ResourceLoader.exists(p):
			continue
		if ResourceLoader.load_threaded_request(p, "", false) == OK:
			pending[p] = true
			mine.append(p)
	return mine.size()

## Takes the loads that finished (call once a frame). Returns how many are left.
func poll() -> int:
	for p: String in pending.keys():
		var st := ResourceLoader.load_threaded_get_status(p)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		pending.erase(p)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			held[p] = ResourceLoader.load_threaded_get(p)
		else:
			failed.append(p)
			push_warning("LevelPreload: could not load %s" % p)
	return pending.size()

## True when nothing requested is still loading.
func done() -> bool:
	return pending.is_empty()

## Waits for the pending loads of location `key` ("" = all of them): the hero
## is at the door and the level is about to be built; what is left now would
## load in place anyway. Loads of other keys keep going.
func finish(key: String = "") -> void:
	var list: Array = pending.keys() if key == "" else (keys.get(key, []) as Array)
	for p: String in list:
		if not pending.has(p):
			continue
		pending.erase(p)
		var r := ResourceLoader.load_threaded_get(p)
		if r != null:
			held[p] = r
		else:
			failed.append(p)

## Drops the held resources and the requested keys (after the level is built:
## its nodes hold what they use; the rest may be freed). Loads still running
## are left to finish and are taken by poll().
func release() -> void:
	held.clear()
	keys.clear()
