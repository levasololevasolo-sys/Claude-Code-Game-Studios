## First-run lessons (review P0-10, data assets/data/tutorial.json): which
## step is shown, when an act finishes it, when a step times out. Pure state,
## no nodes: TutorialHint feeds it the hero's acts and draws step_text().
class_name TutorialRules
extends RefCounted

var steps: Array = []
var step_timeout: float = 25.0
## Index of the shown step; steps.size() = all done.
var i: int = 0
## Seconds the current step has been shown.
var t: float = 0.0
## Ids of steps that already timed out once (they came back at the end).
var retried: Array[String] = []

## `only`: step ids to keep (И-2: this run's lessons), empty = every step.
static func make(data: Dictionary, only: Array[String] = []) -> TutorialRules:
	var r := TutorialRules.new()
	r.steps = (data.get("steps", []) as Array).filter(func(s: Dictionary) -> bool: return only.is_empty() or String(s.get("id", "")) in only)
	r.step_timeout = float(data.get("step_timeout", 25.0))
	return r

## True when every step is done (or skipped by its timeout).
func finished() -> bool:
	return i >= steps.size()

## The current step, {} when finished.
func current() -> Dictionary:
	return steps[i] if i < steps.size() else {}

## True when the current step may show now (a "needs_full" step waits for a
## full ring: `charge_full`).
func showing(charge_full: bool) -> bool:
	var s := current()
	return not s.is_empty() and (not bool(s.get("needs_full", false)) or charge_full)

## The hero did `act` (Events.hero_acted names, "parry", "flare"): true when it
## finished the current step.
func on_act(act: String) -> bool:
	var s := current()
	if s.is_empty() or not (act in (s.get("done", []) as Array)):
		return false
	i += 1
	t = 0.0
	return true

## Advances the shown time; a step left undone for step_timeout is skipped
## (true when that happened). A skipped step comes back once, after the
## others (honest-review r3: a missed lesson was lost for good). A waiting
## needs_full step does not time out.
func tick(dt: float, charge_full: bool) -> bool:
	if not showing(charge_full):
		return false
	t += dt
	if t >= step_timeout:
		var id := String(current().get("id", ""))
		if not (id in retried):
			retried.append(id)
			steps.append(current())
		i += 1
		t = 0.0
		return true
	return false

## Text of step `s` with {key} replaced by `key`.
static func step_text(s: Dictionary, key: String) -> String:
	return String(s.get("text", "")).replace("{key}", key)
