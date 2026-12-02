## Узел гибели и кровная обида (redesign-plan Н-8 / СВ-5). Pure rules on plain
## data; GrudgeKeeper plays them in the run. MetaState.grudge holds one grudge:
## {kind, name, loc, section, embers, age} or {} when none.
##  - kind: enemies.json id of the killer that guards the knot ("" = unguarded knot:
##    a trap, a lair boss or a kind that cannot stand guard, grudge.json skip_roles);
##  - loc: the location of the death (its locations.json row number, the route's
##    place, RunRoute LD-4: equal to the tier on a linear route); section: the level section (graph
##    mode: room sec; rooms mode: room number; LAIR when the hero fell in the lair);
##  - embers: embers_share of the embers lost in Навь, given back on pick-up;
##  - age: runs the grudge has hung unanswered (Доля hints at hint_after).
## Run events (RunState.grudge_ev): "" = the knot was never laid this run,
## "placed", "answered" (guard beaten, knot picked), "found" (unguarded knot
## picked), "burned" (the hero entered the lair of that location without it).
class_name GrudgeRules
extends RefCounted

## Section value of a death in the lair: the knot goes to the deepest section.
const LAIR: int = 99

## The grudge a death leaves, {} when none. `run`: RunState.to_dict() of the
## finished run (tier, killer_id, killed_by, death_sec); `lost`: embers lost in
## Навь; `enemies`: enemies.json; `cfg`: grudge.json. Pure.
static func make(outcome: String, run: Dictionary, lost: int, enemies: Dictionary, cfg: Dictionary) -> Dictionary:
	if outcome != "dead":
		return {}
	var embers := maxi(0, roundi(float(lost) * float(cfg.get("embers_share", 0.5))))
	var kind := String(run.get("killer_id", ""))
	var row: Variant = enemies.get(kind, null)
	if not row is Dictionary or kind.begins_with("_") \
			or String((row as Dictionary).get("role", "")) in (cfg.get("skip_roles", []) as Array):
		kind = ""
	if kind == "" and embers <= 0:
		return {}
	return { "kind": kind, "name": String((row as Dictionary).get("name", kind)) if kind != "" else "",
		"loc": int(RunRoute.key_in(run.get("route", []) if run.get("route") is Array else [], int(run.get("tier", 1)))), "section": int(run.get("death_sec", 1)), "embers": embers, "age": 0 }

## The grudge after a run: answered / found / burned clear it, otherwise it ages
## by one; then a new death's grudge (`fresh`) replaces it. Returns {grudge,
## event, fresh}: event is what became of the old grudge — "answered", "found",
## "burned", "lost" (a new death took its place), "kept", or "" (there was none);
## fresh = a new grudge was tied this run. Pure.
static func settle(old: Dictionary, run_ev: String, fresh: Dictionary) -> Dictionary:
	var g := old.duplicate()
	var ev := ""
	if not g.is_empty():
		if run_ev in ["answered", "found", "burned"]:
			ev = run_ev
			g = {}
		else:
			g["age"] = int(g.get("age", 0)) + 1
			ev = "kept"
	if not fresh.is_empty():
		if ev == "kept":
			ev = "lost"
		g = fresh.duplicate()
	return { "grudge": g, "event": ev, "fresh": not fresh.is_empty() }

## Pack to swap for the guard: among `cands` [{id, sec}] the one whose section is
## nearest `section` (LAIR = the deepest); ties go to the lowest id. -1 when empty. Pure.
static func pick_pack(cands: Array, section: int) -> int:
	var best := -1
	var best_d := 1 << 30
	var best_id := 1 << 30
	var top := -1
	for c: Dictionary in cands:
		top = maxi(top, int(c.sec))
	var want := top if section >= LAIR else section
	for c: Dictionary in cands:
		var d := absi(int(c.sec) - want)
		if d < best_d or (d == best_d and int(c.id) < best_id):
			best_d = d
			best_id = int(c.id)
			best = int(c.id)
	return best

## True when the grudge belongs to location `tier`. Pure.
static func here(grudge: Dictionary, tier: int) -> bool:
	return not grudge.is_empty() and int(grudge.get("loc", 0)) == tier

## «<Вид>, что тебя сгубил». Pure.
static func title(grudge: Dictionary, cfg: Dictionary) -> String:
	return String(cfg.get("title", "%s, что тебя сгубил")) % String(grudge.get("name", "?"))

## The killer's way (grudge.json rules by enemies.json role). Pure.
static func rule(role: String, cfg: Dictionary) -> String:
	return String((cfg.get("rules", {}) as Dictionary).get(role, cfg.get("rule_default", "")))

## True when Доля hints: the grudge hung `hint_after` runs or more. Pure.
static func hint_due(grudge: Dictionary, cfg: Dictionary) -> bool:
	return not grudge.is_empty() and String(grudge.get("kind", "")) != "" \
		and int(grudge.get("age", 0)) >= int(cfg.get("hint_after", 3))

## Доля's hint line. Pure.
static func hint_line(grudge: Dictionary, loc_name: String, role: String, cfg: Dictionary) -> String:
	return String(cfg.get("hint_line", "%s · %s · %s")) % [String(grudge.get("name", "?")), loc_name, rule(role, cfg)]

## One of Баюн's revenge lines by `roll` in 0..1. Pure.
static func revenge_line(cfg: Dictionary, roll: float) -> String:
	var a: Array = cfg.get("revenge_lines", [])
	if a.is_empty():
		return ""
	return String(a[clampi(int(roll * a.size()), 0, a.size() - 1)])

## Run summary lines for a settle() result `gs` ({} = none). Pure.
static func summary_lines(gs: Dictionary, cfg: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	if gs.is_empty():
		return out
	var t: Dictionary = cfg.get("summary", {})
	var ev := String(gs.get("event", ""))
	if ev != "" and t.has(ev) and not (ev == "kept" and bool(gs.get("fresh", false))):
		out.append(String(t[ev]))
	if bool(gs.get("fresh", false)):
		var g: Dictionary = gs.get("grudge", {})
		if String(g.get("kind", "")) != "":
			out.append(String(t.get("fresh_guarded", "%d %s")) % [int(g.get("embers", 0)), String(g.get("name", ""))])
		else:
			out.append(String(t.get("fresh_free", "%d")) % int(g.get("embers", 0)))
	return out

## Where the guard and the knot stand round a pack spot `x`: Vector2(guard x,
## knot x), `spread` px apart (guard left), slid inside [lo, hi]; a span narrower
## than `spread` puts them at its two ends, an empty span both at `x`. Pure.
static func spread_x(x: float, spread: float, lo: float, hi: float) -> Vector2:
	if hi <= lo:
		return Vector2(x, x)
	if hi - lo <= spread:
		return Vector2(lo, hi)
	var g := x - spread * 0.4
	g = clampf(g, lo, hi - spread)
	return Vector2(g, g + spread)
