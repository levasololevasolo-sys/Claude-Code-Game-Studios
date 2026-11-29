## Голос героя (redesign-plan Н-5): short barks of Ждан on key moments of a
## run (a new location, the lair, a fallen Хозяин, a hard won fight, a rune, a
## deal, a meeting). Pure: the bank (assets/data/barks.json), the clock and the
## roll come in as parameters. Barks keep their own cooldown on top of
## HeroBark's line cooldown, roll a per-moment chance and do not repeat a line
## until the moment's bank is spent. Lines marked "named" wait for the
## hero_named story flag (after the first win the hero is Ждан, not Нитка).
class_name BarkRules
extends RefCounted

## True when the bark cooldown (`cooldown_s`) passed since `last_ms`.
static func cooled(now_ms: int, last_ms: int, cooldown_s: float) -> bool:
	return now_ms - last_ms >= int(cooldown_s * 1000.0)

## Chance of moment `moment` (bank chance[moment], else chance._default, else 1).
static func chance(bank: Dictionary, moment: String) -> float:
	var c: Dictionary = bank.get("chance", {})
	return float(c.get(moment, c.get("_default", 1.0)))

## Lines of `moment` that may be said: {ru, named?} rows or plain strings,
## "named" ones only when `named` is true.
static func lines(bank: Dictionary, moment: String, named: bool) -> Array[String]:
	var out: Array[String] = []
	for l: Variant in (bank.get("lines", {}) as Dictionary).get(moment, []):
		if l is String:
			out.append(l)
		elif l is Dictionary and (named or not bool(l.get("named", false))):
			out.append(String(l.get("ru", "")))
	return out

## Picks a line of `moment` with roll `roll` (0..1): lines not in `recent`
## first; once all were said, any. "" when the moment has no line.
static func pick(bank: Dictionary, moment: String, named: bool, recent: Array, roll: float) -> String:
	var all := lines(bank, moment, named)
	if all.is_empty():
		return ""
	var fresh: Array[String] = []
	for s in all:
		if not s in recent:
			fresh.append(s)
	var from := fresh if not fresh.is_empty() else all
	return from[clampi(int(roll * from.size()), 0, from.size() - 1)]

## The recent list after saying `line`, keeping the last `keep` lines.
static func remember(recent: Array, line: String, keep: int) -> Array:
	var out := recent.duplicate()
	out.erase(line)
	out.append(line)
	while out.size() > maxi(0, keep):
		out.pop_front()
	return out
