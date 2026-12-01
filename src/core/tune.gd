## Reads gameplay values from assets/data/ (ADR-0001). Autoload name: Tune.
## Scalars live in tuning.json (f(), get_value()); tables of rows by id live in
## assets/data/<name>.json (table(), row()), read once and cached.
extends Node

const PATH: String = "res://assets/data/tuning.json"
## Folder of the table files: table("enemies") reads <DATA_DIR>enemies.json.
const DATA_DIR: String = "res://assets/data/"

## The parsed tuning file.
var data: Dictionary = {}
## Parsed tables by name (cache of table()).
var _tables: Dictionary = {}
## Guards _tables: RunDirector.prebuild runs LevelGen.build on a WorkerThreadPool
## thread while the main thread reads (and first-loads) tables. A Dictionary that
## gets a new key while another thread reads it can crash the engine (the base
## crash of 2026-12-01: the hero walked to the Пряха while the next level was
## being built).
var _lock: Mutex = Mutex.new()
## How many table() calls came from a thread other than the main one. The level
## builder is handed every table it needs (RunDirector.level_params), so a worker
## should never ask; tests/unit/run/level_prebuild_test.gd keeps this at 0.
var off_main_calls: int = 0

func _init() -> void:
	reload()

## Reloads the tuning file from disk and drops the table cache.
func reload() -> void:
	var text := FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(text)
	data = parsed if parsed is Dictionary else {}
	_lock.lock()
	_tables.clear()
	_lock.unlock()
	if data.is_empty():
		push_error("Tune: could not read %s" % PATH)

## Returns a number from the tuning file.
func f(key: String) -> float:
	if not data.has(key):
		push_error("Tune: missing key '%s' in %s" % [key, PATH])
		return 0.0
	return float(data[key])

## Returns any value (array, dictionary) from the tuning file.
func get_value(key: String) -> Variant:
	return data.get(key)

## Tables whose rows may be reskins of another row ("base", see resolve_bases).
const BASE_TABLES: Array[String] = ["enemies", "bosses", "limb_zones"]

## Returns every row of assets/data/<table_name>.json: {id: {...}}. Keys starting
## with "_" (notes) are kept; callers skip them. Read once, then cached.
## Thread-safe: the cache is read and filled under a lock.
func table(table_name: String) -> Dictionary:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		off_main_calls += 1
	_lock.lock()
	if not _tables.has(table_name):
		var path := DATA_DIR + table_name + ".json"
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			push_error("Tune: could not read table %s" % path)
			parsed = {}
		_tables[table_name] = resolve_bases(parsed) if table_name in BASE_TABLES else parsed
	var out: Dictionary = _tables[table_name]
	_lock.unlock()
	return out

## Rows with "base": "<id>" get every field of that row of the same table that
## they do not set themselves (a reskin: new look and name, the base's rules).
## One level deep; an unknown base leaves the row as it is. Pure (tested).
## Example: {"a": {"hp": 3, "w": 1}, "b": {"base": "a", "hp": 5}} -> b = {"base": "a", "hp": 5, "w": 1}.
static func resolve_bases(t: Dictionary) -> Dictionary:
	for id: Variant in t:
		var r: Variant = t[id]
		if not r is Dictionary or not (r as Dictionary).get("base") is String:
			continue
		var b: Variant = t.get(String((r as Dictionary).base), null)
		if b is Dictionary and not (b as Dictionary).has("base"):
			var m: Dictionary = (b as Dictionary).duplicate(true)
			m.merge(r as Dictionary, true)
			t[id] = m
	return t

## Returns one row of a table by id, or {} with an error when it is missing.
func row(table_name: String, id: String) -> Dictionary:
	var t := table(table_name)
	if not t.has(id) or not t[id] is Dictionary:
		push_error("Tune: no row '%s' in table '%s'" % [id, table_name])
		return {}
	return t[id]
