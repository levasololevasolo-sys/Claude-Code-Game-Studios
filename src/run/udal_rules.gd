## Удаль (redesign-plan Б-6): a streak of kills without taking damage inside
## one заслон (a fight room, or a whole graph level). Every kill adds 1 × the
## rooster multiplier (RoosterHut.udal_mult_now: ×udal_mult for udal_time s
## after a crow). Crossing a threshold (tuning.json udal.steps 5/10/20) gives
## Вспышка charge (in charge_per_hit units) and bonus embers once per заслон.
## Any hp lost ends the streak. Separate from Ярило's `yar` status (that one
## is a timed enemy status of a god). Pure: the state is a Dictionary
## {n: float, got: Array[int]} that the RunDirector owns.
## udal.enabled = false (the shipped default, creative-director ТЗ «Что
## вырезать»): no streak is counted, nothing is paid, the HUD line stays empty.
## The rule stays here for a flag-on test.
class_name UdalRules
extends RefCounted

## Fresh streak state.
static func fresh() -> Dictionary:
	return { "n": 0.0, "got": [] }

## The udal table (tuning.json "udal"), with defaults.
static func cfg(tune: Dictionary) -> Dictionary:
	var d := { "enabled": false, "steps": [5, 10, 20], "charge_hits": [2, 4, 8], "embers": [5, 12, 30] }
	d.merge(tune.get("udal", {}) as Dictionary, true)
	return d

## True when Удаль is switched on in the table `c` (udal.enabled).
static func enabled(c: Dictionary) -> bool:
	return bool(c.get("enabled", false))

## One kill worth `mult` (rooster ×2 or 1). Returns the step indices crossed
## now (each step pays once per streak); `st` is changed in place. Switched
## off: nothing is counted, [] is returned.
static func add_kill(st: Dictionary, mult: float, c: Dictionary) -> Array[int]:
	if not enabled(c):
		return []
	st["n"] = float(st.get("n", 0.0)) + maxf(mult, 0.0)
	var out: Array[int] = []
	var steps: Array = c.get("steps", [])
	var got: Array = st.get("got", [])
	for i in steps.size():
		if float(st.n) >= float(steps[i]) and not i in got:
			got.append(i)
			out.append(i)
	st["got"] = got
	return out

## The hero lost hp: the streak is gone (the paid steps can be earned again).
static func hurt(st: Dictionary) -> void:
	st["n"] = 0.0
	st["got"] = []

## Charge of step `i`: charge_hits[i] × charge_per_hit.
static func charge_of(i: int, c: Dictionary, charge_per_hit: float) -> float:
	var a: Array = c.get("charge_hits", [])
	return float(a[i]) * charge_per_hit if i >= 0 and i < a.size() else 0.0

## Embers of step `i` before the difficulty / fate multipliers.
static func embers_of(i: int, c: Dictionary) -> int:
	var a: Array = c.get("embers", [])
	return int(a[i]) if i >= 0 and i < a.size() else 0

## The next threshold above the streak, or -1 past the last one.
static func next_step(st: Dictionary, c: Dictionary) -> int:
	for s: Variant in c.get("steps", []):
		if float(st.get("n", 0.0)) < float(s):
			return int(s)
	return -1

## HUD text: "" with no streak or switched off, else «Удаль 7/10» (× marks a
## crow bonus).
static func hud(st: Dictionary, c: Dictionary, mult: float) -> String:
	if not enabled(c):
		return ""
	var n := int(floorf(float(st.get("n", 0.0))))
	if n <= 0:
		return ""
	var nx := next_step(st, c)
	var t := "Удаль %d" % n + ("/%d" % nx if nx > 0 else "")
	return t + (" ×" + ("%d" % roundi(mult) if is_equal_approx(mult, roundf(mult)) else "%.1f" % mult) if mult > 1.0 else "")
