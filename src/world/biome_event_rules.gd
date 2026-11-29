## Событие биома (redesign plan /mnt/project-files/last-lumen/redesign-9/redesign-plan.md
## А-10): the event cycle of a location, data in assets/data/biome_events.json.
## Explicit state machine, transitions:
##   quiet --(t >= quiet_t)--> warn --(t >= warn)--> active --(t >= active)--> quiet
## (quiet_t rerolled from `quiet` × event_mult on every entry to quiet;
##  event_mult <= 0 keeps it in quiet forever). Pure static rules.
class_name BiomeEventRules
extends RefCounted

const TABLE: String = "biome_events"
const QUIET: String = "quiet"
const WARN: String = "warn"
const ACTIVE: String = "active"
## state -> next state.
const NEXT: Dictionary = { QUIET: WARN, WARN: ACTIVE, ACTIVE: QUIET }

## The event row of location `tier` ({} when none).
static func row(tbl: Dictionary, tier: int) -> Dictionary:
	return (tbl.get("events", {}) as Dictionary).get(str(tier), {})

## A fresh cycle in quiet: {state, t, quiet_t, mult}. `roll` in [0, 1).
static func start(ev: Dictionary, mult: float, roll: float) -> Dictionary:
	return { "state": QUIET, "t": 0.0, "quiet_t": quiet_time(ev, mult, roll), "mult": mult }

## Quiet time: lerp(quiet[0], quiet[1], roll) × mult; INF when mult <= 0 or no event.
static func quiet_time(ev: Dictionary, mult: float, roll: float) -> float:
	if ev.is_empty() or mult <= 0.0:
		return INF
	var q: Array = ev.get("quiet", [30.0, 40.0])
	return lerpf(float(q[0]), float(q[1]), clampf(roll, 0.0, 1.0)) * mult

## Length of state `state` in `st`.
static func length(ev: Dictionary, st: Dictionary) -> float:
	match String(st.state):
		QUIET:
			return float(st.quiet_t)
		WARN:
			return float(ev.get("warn", 2.0))
	return float(ev.get("active", 6.0))

## Advances `st` by `dt` (in place) and returns it; at most one transition a
## call. `roll` rerolls the quiet time when the cycle comes back to quiet.
static func step(ev: Dictionary, st: Dictionary, dt: float, roll: float) -> Dictionary:
	st.t = float(st.t) + dt
	var span := length(ev, st)
	if float(st.t) >= span:
		st.t = float(st.t) - span
		st.state = NEXT[String(st.state)]
		if String(st.state) == QUIET:
			st.quiet_t = quiet_time(ev, float(st.mult), roll)
			st.t = 0.0
	return st

## 0..1 strength of the event: rises over warn, 1 while active (eased out over
## its last second), 0 in quiet. For the art and the darkness.
static func strength(ev: Dictionary, st: Dictionary) -> float:
	match String(st.state):
		WARN:
			return clampf(float(st.t) / maxf(0.01, float(ev.get("warn", 2.0))), 0.0, 1.0) * 0.5
		ACTIVE:
			var left := float(ev.get("active", 6.0)) - float(st.t)
			return clampf(0.5 + float(st.t) * 2.0, 0.0, 1.0) * clampf(left, 0.0, 1.0)
	return 0.0
