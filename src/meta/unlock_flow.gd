## Onboarding over the first runs (redesign-plan И-2, UX-2; data
## assets/data/unlock_flow.json): mechanics open one at a time by finished
## runs, each announced by its Застава teacher and taught by TutorialHint steps
## in the first run where it is open. Pure rules on the table and MetaState;
## the live gate (`open`) is enforced only in a real run — RunDirector sets
## `enforce` and `runs` — so tests and -check runs see everything open.
class_name UnlockFlow
extends RefCounted

## True in a real run (never under a -check flag or in tests).
static var enforce: bool = false
## Finished runs of the save in play (MetaState.runs), set with `enforce`.
static var runs: int = 0

## The table (Tune when up, else read from disk).
static func table() -> Dictionary:
	var tl := Engine.get_main_loop() as SceneTree
	var tune := tl.root.get_node_or_null("Tune") if tl else null
	if tune:
		return tune.call("table", "unlock_flow")
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/unlock_flow.json"))
	return v if v is Dictionary else {}

## Live gate for player action `gate` ("parry", "sub"): true unless enforced
## and the mechanic carrying that gate is not yet open.
static func open(gate: String) -> bool:
	return not enforce or gate_open(gate, runs, table())

## True when no closed mechanic (run > `n`) carries `gate`. Pure.
static func gate_open(gate: String, n: int, t: Dictionary) -> bool:
	for m: Dictionary in t.get("mechanics", []):
		if gate in (m.get("gates", []) as Array) and int(m.get("run", 0)) > n:
			return false
	return true

## Ids of the mechanics open after `n` finished runs. Pure.
static func opened(n: int, t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for m: Dictionary in t.get("mechanics", []):
		if int(m.get("run", 0)) <= n:
			out.append(String(m.id))
	return out

## Tutorial step ids to teach in a run after `n` finished runs: the lessons
## of every open mechanic not yet marked taught in `flags` ("lesson_<id>"). Pure.
static func lessons(n: int, t: Dictionary, flags: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for m: Dictionary in t.get("mechanics", []):
		if int(m.get("run", 0)) > n:
			continue
		for l: Variant in m.get("lessons", []):
			if not flags.has("lesson_" + String(l)):
				out.append(String(l))
	return out

## The teacher news to tell at the base after `n` finished runs: the first
## open mechanic with a teacher whose line was not told ("told_<id>" not in
## `flags`) for each teacher — {teacher: {id, line}}. Pure.
static func news(n: int, t: Dictionary, flags: Dictionary) -> Dictionary:
	var out := {}
	for m: Dictionary in t.get("mechanics", []):
		var teacher := String(m.get("teacher", ""))
		if teacher == "" or int(m.get("run", 0)) > n or flags.has("told_" + String(m.id)) or out.has(teacher):
			continue
		out[teacher] = { "id": String(m.id), "line": String(m.get("line", "")) }
	return out
