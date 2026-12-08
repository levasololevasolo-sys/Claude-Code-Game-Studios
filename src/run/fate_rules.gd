## Доли — стартовые карты у ворот (redesign-plan С-7). From fates.json
## min_runs finished runs on, a new run draws `count` of the 12 cards and the
## hero keeps one: a starting weapon family, a gift and a flaw. The flaw's
## burden raises run embers: M_fate = min(1 + burden_k·Σburden, m_cap). Gift and
## flaw mods use the Перекрёсток mod keys (CrossroadsRules.combine). Pure.
class_name FateRules
extends RefCounted

## The table (fates.json), empty argument -> Tune.
static func table(tbl: Dictionary = {}) -> Dictionary:
	return tbl if not tbl.is_empty() else Tune.table("fates")

## True when the cards are dealt: `runs` finished runs >= min_runs.
static func open(runs: int, tbl: Dictionary) -> bool:
	return runs >= int(tbl.get("min_runs", 1)) and not (tbl.get("cards", {}) as Dictionary).is_empty()

## Row of card `id` ({} = none).
static func card(id: String, tbl: Dictionary) -> Dictionary:
	return (tbl.get("cards", {}) as Dictionary).get(id, {})

## `count` distinct card ids drawn on `rng` from the sorted ids.
static func deal(rng: RandomNumberGenerator, tbl: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for id: String in (tbl.get("cards", {}) as Dictionary):
		ids.append(id)
	ids.sort()
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := ids[i]
		ids[i] = ids[j]
		ids[j] = t
	return ids.slice(0, mini(int(tbl.get("count", 3)), ids.size()))

## M_fate for the flaws of cards `ids`: min(1 + burden_k × Σburden, m_cap).
static func m_fate(ids: Array, tbl: Dictionary) -> float:
	var sum := 0.0
	for id: Variant in ids:
		sum += float((card(String(id), tbl).get("flaw", {}) as Dictionary).get("burden", 0))
	return minf(1.0 + float(tbl.get("burden_k", 0.1)) * sum, float(tbl.get("m_cap", 1.3)))

## Mods of card `id` for the run: gift + flaw mods, and embers_mult × M_fate.
static func mods(id: String, tbl: Dictionary) -> Dictionary:
	var c := card(id, tbl)
	if c.is_empty():
		return {}
	var m := CrossroadsRules.combine([(c.get("gift", {}) as Dictionary).get("mods", {}),
		(c.get("flaw", {}) as Dictionary).get("mods", {}), { "embers_mult": m_fate([id], tbl) }])
	return m

## Hp the hero starts with under card `id`: max_hp × (1 − flaw.hp_start).
static func start_hp(id: String, max_hp: float, tbl: Dictionary) -> float:
	var f := float((card(id, tbl).get("flaw", {}) as Dictionary).get("hp_start", 0.0))
	return maxf(1.0, roundf(max_hp * (1.0 - clampf(f, 0.0, 0.9))))
