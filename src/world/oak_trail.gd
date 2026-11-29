## «Дубовая тропа» (LD-3, story bible §4.2): the path to Кощей's needle in
## level 5. The first fork always has an oak gate (no god reward behind it);
## its three secret_trail rooms hold the chest on the oak (o), the hare (a) and
## the duck pond (w). Each step done moves RunState.needle_stage on
## ("" < chest < hare < duck < egg); the lair fight starts its phase-2 quest
## past it. Failing a step blocks nothing. Static rules and the spawner.
class_name OakTrail
extends RefCounted

## RunState.needle_stage values in order.
const STAGES: Array[String] = ["", "chest", "hare", "duck", "egg"]
## doors.json type of the oak gate.
const GATE_TYPE: String = "oak"

## The later of needle stages `cur` and `got` (a stage never goes back). Pure.
static func advance(cur: String, got: String) -> String:
	return got if STAGES.find(got) > STAGES.find(cur) else cur

## True when stage `cur` has reached `want`. Pure.
static func reached(cur: String, want: String) -> bool:
	return STAGES.find(cur) >= STAGES.find(want)

## Door info of the oak gate.
static func gate_info() -> Dictionary:
	return { "type": GATE_TYPE, "god": "", "arg": "Дубовая тропа" }

## Index of the oak trail among the gates of fork `fi` of `level`, -1 if none.
static func trail_of(level: Dictionary, fi: int) -> int:
	var forks: Array = level.get("forks", [])
	if fi < 0 or fi >= forks.size():
		return -1
	return int((forks[fi] as Dictionary).get("oak", -1))

## Puts the oak gate over its trail in the fork's gate infos `infos` (the
## other gates keep their DoorRules rewards). Returns `infos`.
static func mark_gate(level: Dictionary, fi: int, infos: Array) -> Array:
	var ti := trail_of(level, fi)
	if ti >= 0 and ti < infos.size():
		infos[ti] = gate_info()
	return infos

## Gate infos of fork `fi` with plain placeholders and the oak gate (checks).
static func gate_infos(level: Dictionary, fi: int) -> Array:
	var n := (((level.forks as Array)[fi] as Dictionary).trails as Array).size()
	var infos: Array = []
	for i in n:
		infos.append({ "type": "loot", "god": "" })
	return mark_gate(level, fi, infos)

## Spawns the oak chest, the hare and the duck of `level` into `w`.
static func spawn(w: World, level: Dictionary, lr: LevelRoom) -> void:
	for m: Dictionary in level.get("marks", []):
		var mode := ""
		match String(m.ch):
			"o":
				mode = "chest"
			"a":
				mode = "hare"
			"w":
				mode = "duck"
		if mode == "":
			continue
		var p := OakPiece.new()
		p.mode = mode
		p.world = w
		p.room_rect = lr.room_rect(int(m.room))
		p.floor_y = lr.cell_floor(m.c).y
		p.position = lr.cell_floor(m.c)
		LateHazards._add(w, p)
