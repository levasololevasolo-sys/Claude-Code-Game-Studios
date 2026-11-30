## First-run lessons (review P0-10, data assets/data/tutorial.json): which
## step is shown, when an act finishes it, when a step times out. Pure state,
## no nodes: TutorialHint feeds it the hero's acts and draws step_text().
##
## UX-6: a lesson that times out twice is not dropped. It goes to the
## `pending_context` state and comes back when its own situation happens
## (tutorial.json "context": an enemy winding up near the hero for parry and
## sever, a shot flying at him for dash), at most once a room and at most
## context_max_shows times. After that it is quiet, but «Приёмы» in the pause
## still lists it as not mastered.
class_name TutorialRules
extends RefCounted

## State name of a lesson waiting for its situation.
const PENDING_CONTEXT: String = "pending_context"

var steps: Array = []
var step_timeout: float = 25.0
## Index of the shown step; steps.size() = all done.
var i: int = 0
## Seconds the current step has been shown.
var t: float = 0.0
## Ids of steps that already timed out once (they came back at the end).
var retried: Array[String] = []
## Lessons in pending_context: id -> {step, shows, room}.
var pending: Dictionary = {}
## Ids the hero did (mastered), in order.
var mastered: Array[String] = []
## Trigger of each lesson id ("windup_near" / "shot_incoming"; tutorial.json "context").
var contexts: Dictionary = {}
## Shows of a pending lesson before it goes quiet, and seconds one show lasts.
var context_max_shows: int = 3
var context_show: float = 5.0
## The pending lesson shown now by its trigger ({} = none) and its seconds left.
var ctx_step: Dictionary = {}
var ctx_t: float = 0.0

## `only`: step ids to keep (И-2: this run's lessons), empty = every step.
static func make(data: Dictionary, only: Array[String] = []) -> TutorialRules:
	var r := TutorialRules.new()
	r.steps = (data.get("steps", []) as Array).filter(func(s: Dictionary) -> bool: return only.is_empty() or String(s.get("id", "")) in only)
	r.step_timeout = float(data.get("step_timeout", 25.0))
	r.contexts = data.get("context", {})
	r.context_max_shows = int(data.get("context_max_shows", 3))
	r.context_show = float(data.get("context_show", 5.0))
	return r

## True when every step is done or skipped and no pending lesson can still
## come back (all of them used their shows).
func finished() -> bool:
	return i >= steps.size() and ctx_step.is_empty() and live_pending().is_empty()

## Ids in pending_context that may still show (shows < context_max_shows).
func live_pending() -> Array[String]:
	var out: Array[String] = []
	for id: String in pending:
		if int(pending[id].shows) < context_max_shows:
			out.append(id)
	return out

## State of lesson `id`: "mastered", PENDING_CONTEXT, "queued" (still in the
## line) or "" (not taught this run).
func state_of(id: String) -> String:
	if id in mastered:
		return "mastered"
	if pending.has(id):
		return PENDING_CONTEXT
	for k in range(i, steps.size()):
		if String(steps[k].get("id", "")) == id:
			return "queued"
	return ""

## The step shown now: the context lesson while it shows, else the queue's, {} when none.
func current() -> Dictionary:
	if not ctx_step.is_empty():
		return ctx_step
	return steps[i] if i < steps.size() else {}

## True when the current step may show now (a "needs_full" step waits for a
## full ring: `charge_full`).
func showing(charge_full: bool) -> bool:
	var s := current()
	return not s.is_empty() and (not bool(s.get("needs_full", false)) or charge_full)

## The hero did `act` (Events.hero_acted names, "parry", "flare"): true when it
## finished the shown step. A pending lesson done on its own is mastered too.
func on_act(act: String) -> bool:
	for id: String in pending.keys():
		if act in (pending[id].step.get("done", []) as Array):
			pending.erase(id)
			_master(id)
	if not ctx_step.is_empty():
		if act in (ctx_step.get("done", []) as Array):
			ctx_step = {}
			ctx_t = 0.0
			return true
		return false
	var s := current()
	if s.is_empty() or not (act in (s.get("done", []) as Array)):
		return false
	_master(String(s.get("id", "")))
	i += 1
	t = 0.0
	return true

## The situation `trigger` happened in room `room` (TutorialHint watches the
## fight): shows the first pending lesson of that trigger, once a room, up to
## context_max_shows times. True when one was shown.
func context(trigger: String, room: int) -> bool:
	if not ctx_step.is_empty():
		return false
	for id: String in pending:
		var p: Dictionary = pending[id]
		if String(contexts.get(id, "")) != trigger or int(p.shows) >= context_max_shows or int(p.room) == room:
			continue
		p.shows = int(p.shows) + 1
		p.room = room
		ctx_step = p.step
		ctx_t = context_show
		return true
	return false

## Advances the shown time; a step left undone for step_timeout is skipped
## (true when that happened). A skipped step comes back once, after the
## others (honest-review r3); after its second timeout it waits in
## pending_context (UX-6). A waiting needs_full step does not time out.
func tick(dt: float, charge_full: bool) -> bool:
	if not ctx_step.is_empty():
		ctx_t -= dt
		if ctx_t <= 0.0:
			ctx_step = {}
		return false
	if not showing(charge_full):
		return false
	t += dt
	if t >= step_timeout:
		var s := current()
		var id := String(s.get("id", ""))
		if not (id in retried):
			retried.append(id)
			steps.append(s)
		elif contexts.has(id):
			pending[id] = { "step": s, "shows": 0, "room": -999 }
		i += 1
		t = 0.0
		return true
	return false

func _master(id: String) -> void:
	if id != "" and not (id in mastered):
		mastered.append(id)

## Text of step `s` with {key} replaced by `key`.
static func step_text(s: Dictionary, key: String) -> String:
	return String(s.get("text", "")).replace("{key}", key)

## «Приёмы» rows of the pause (UX-6): every step of `all_steps` as
## {id, action, text, done}; `done_ids` are the mastered ones. Not mastered
## first, then mastered, each in the data order. Pure.
static func moves(all_steps: Array, done_ids: Array) -> Array:
	var todo: Array = []
	var ok: Array = []
	for s: Dictionary in all_steps:
		var id := String(s.get("id", ""))
		var row := { "id": id, "action": String(s.get("action", "")), "text": String(s.get("text", "")), "done": id in done_ids }
		(ok if row.done else todo).append(row)
	return todo + ok
