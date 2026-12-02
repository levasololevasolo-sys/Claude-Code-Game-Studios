## Кот Баюн retells the run as a 3-line «былина» (redesign Н-3; И-7 «Рушник
## забега», the last block of the run summary). Pure logic over the line bank
## assets/data/bayun.json (begin / middle / end) and the run's facts. See the
## bank's _note for the `when` keys and the text fields.
class_name Bylina
extends RefCounted

const SLOTS: Array[String] = ["begin", "middle", "end"]

## The facts of a finished run from Game.end_run's `summary`, the gods whose
## runes were taken (`gods`, ids, repeats allowed) and the hero's name.
## Keys: outcome, tier, runs, first, gods, kills, rooms, bosses, ash, needle,
## killer (name), killer_id, role, boss_killer, boss, hero.
static func facts(summary: Dictionary, gods: Array, hero: String = "Нитка") -> Dictionary:
	var run: Dictionary = summary.get("run", {})
	# «tier» of the bayun.json lines names the place: the location row the run's
	# route played at its last tier (RunRoute, LD-4), e.g. 3 = Царство Морены.
	var route: Array = run.get("route", []) if run.get("route") is Array else []
	var tier := int(RunRoute.key_in(route, int(run.get("tier", 1))))
	var runs := int((summary.get("bank_after", {}) as Dictionary).get("runs", 1))
	var kid := String(run.get("killer_id", ""))
	var locs := Tune.table("locations")
	var boss_ids: Array = []
	for k: String in locs:
		if locs[k] is Dictionary:
			boss_ids.append(String((locs[k] as Dictionary).get("boss", "")))
	var erow: Variant = Tune.table("enemies").get(kid, null)
	var role := "trap" if kid == "trap" else (String((erow as Dictionary).get("role", "")) if erow is Dictionary else "")
	var uniq: Array = []
	for g: String in gods:
		if g != "" and not uniq.has(g):
			uniq.append(g)
	return { "outcome": String(summary.get("outcome", "dead")), "tier": tier, "runs": runs, "first": runs <= 1,
		"gods": uniq, "kills": int(run.get("kills", 0)), "rooms": int(run.get("rooms_cleared", 0)),
		"bosses": int(run.get("bosses", 0)), "ash": int(summary.get("ash", 0)), "needle": bool(run.get("needle", false)),
		"killer": String(run.get("killed_by", "")), "killer_id": kid, "role": role,
		"boss_killer": kid != "" and boss_ids.has(kid),
		"boss": String((locs.get(str(tier), {}) as Dictionary).get("boss_name", "")), "hero": hero }

## True when every key of `when` holds for `f` (see bayun.json _note). Pure.
static func when_ok(when: Dictionary, f: Dictionary) -> bool:
	for k: String in when:
		var v: Variant = when[k]
		match k:
			"outcome":
				if v is Array:
					if not (v as Array).has(f.get("outcome", "")):
						return false
				elif String(v) != String(f.get("outcome", "")):
					return false
			"tier":
				if int(v) != int(f.get("tier", 0)):
					return false
			"first", "needle", "boss_killer":
				if bool(v) != bool(f.get(k, false)):
					return false
			"role":
				if String(v) != String(f.get("role", "")):
					return false
			"god":
				if not (f.get("gods", []) as Array).has(String(v)):
					return false
			"gods_min":
				if (f.get("gods", []) as Array).size() < int(v):
					return false
			"gods_max":
				if (f.get("gods", []) as Array).size() > int(v):
					return false
			"runs_min", "kills_min", "rooms_min", "bosses_min", "ash_min":
				if int(f.get(k.trim_suffix("_min"), 0)) < int(v):
					return false
			"kills_max":
				if int(f.get("kills", 0)) > int(v):
					return false
			_:
				return false  # an unknown key never holds (a typo in the bank stays silent, not wrong)
	return true

## The line of `pool` for facts `f`: of the lines whose `when` holds, the most
## specific; among equals `turn` rotates. {} when none holds. Pure.
static func pick(pool: Array, f: Dictionary, turn: int) -> Dictionary:
	var best: Array = []
	var best_n := -1
	for l: Dictionary in pool:
		var w: Dictionary = l.get("when", {})
		if not when_ok(w, f):
			continue
		if w.size() > best_n:
			best_n = w.size()
			best = [l]
		elif w.size() == best_n:
			best.append(l)
	return best[posmod(turn, best.size())] if not best.is_empty() else {}

## Russian plural index of `n`: 0 (1, 21), 1 (2-4, 22-24), 2 (5-20, 0). Pure.
static func plural_i(n: int) -> int:
	var a := absi(n)
	if a % 10 == 1 and a % 100 != 11:
		return 0
	if a % 10 >= 2 and a % 10 <= 4 and (a % 100 < 12 or a % 100 > 14):
		return 1
	return 2

## `text` with the {fields} of `f` and the plural words of `plurals` filled. Pure.
static func fill(text: String, f: Dictionary, plurals: Dictionary) -> String:
	var out := text
	for k: String in ["kills", "rooms", "runs"]:
		var forms: Array = plurals.get(k, ["", "", ""])
		var n := int(f.get(k, 0))
		out = out.replace("{%s_w}" % k, String(forms[plural_i(n)]) if forms.size() == 3 else "")
		out = out.replace("{%s}" % k, str(n))
	for k: String in ["hero", "killer", "boss"]:
		out = out.replace("{%s}" % k, String(f.get(k, "")))
	return out

## The three lines (begin, middle, end) of bank `bank` for facts `f`; `turn`
## (the run number) rotates equal choices. A slot with no line is skipped. Pure.
static func compose(bank: Dictionary, f: Dictionary, turn: int) -> PackedStringArray:
	var out := PackedStringArray()
	var pl: Dictionary = bank.get("plurals", {})
	for i in SLOTS.size():
		var l := pick(bank.get(SLOTS[i], []), f, turn + i)
		if not l.is_empty():
			out.append(fill(String(l.get("ru", "")), f, pl))
	return out
