## QA level dump (Integration, tests/integration/qa/): builds the run's graph
## levels for tiers 1-5 over a range of seeds exactly as RunDirector does and
## writes each as JSON (grid, rooms, marks, forks, shrines) for the offline
## reachability check tools/qa/reach.py.
## Run: godot --headless --path . res://tests/integration/qa/level_dump.tscn -- --out=<dir> --seeds=1..40
extends Node

func _ready() -> void:
	var out := "/tmp/qa/levels"
	var s0 := 1
	var s1 := 20
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--seeds="):
			var r := a.trim_prefix("--seeds=").split("..")
			s0 = int(r[0])
			s1 = int(r[1])
	DirAccess.make_dir_recursive_absolute(out)
	var only: Array = []  # --lseed=<tier>:<level seed>: dump these levels only
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lseed="):
			var p := a.trim_prefix("--lseed=").split(":")
			only.append([int(p[0]), int(p[1])])
	var locs: Dictionary = Tune.table("locations")
	for o: Array in only:
		var lb := LevelGen.library(String((locs.get(str(o[0]), {}) as Dictionary).get("lib", "swamp")))
		var lv0 := LevelGen.build(int(o[1]), int(o[0]), lb, LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), int(o[0])), { "knight": true, "secret_ok": true, "elites_ok": true })
		var f0 := FileAccess.open(out.path_join("L%d_%d.json" % [o[0], o[1]]), FileAccess.WRITE)
		f0.store_string(JSON.stringify(_plain(lv0)))
		f0.close()
	if not only.is_empty():
		CheckExit.quit(self)
		return
	for tier in range(1, 6):
		var lib_id := String((locs.get(str(tier), {}) as Dictionary).get("lib", "swamp"))
		var lib := LevelGen.library(lib_id)
		for s in range(s0, s1 + 1):
			var lt := LevelGen.tuning_for(Tune.data)
			var opts := { "knight": true, "secret_ok": true, "elites_ok": true }
			var lv := LevelGen.build(LevelGen.level_seed(s, tier), tier, lib, LevelGen.with_seals(lt, Tune.table("artifacts"), tier), opts)
			var f := FileAccess.open(out.path_join("t%d_s%d.json" % [tier, s]), FileAccess.WRITE)
			f.store_string(JSON.stringify(_plain(lv)))
			f.close()
		print("tier %d (%s) dumped" % [tier, lib_id])
	CheckExit.quit(self)

func _plain(v: Variant) -> Variant:
	if v is Dictionary:
		var o := {}
		for k in v:
			o[str(k)] = _plain(v[k])
		return o
	if v is Array or v is PackedStringArray:
		var a := []
		for x in v:
			a.append(_plain(x))
		return a
	if v is Vector2i or v is Vector2:
		return [v.x, v.y]
	if v is Vector3:
		return [v.x, v.y, v.z]
	return v
