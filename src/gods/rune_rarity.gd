## Rune rarity (redesign-plan С-3): Простая, Светлая, Золотая, Былинная.
## A rarity is rolled per offered card from rarity_w[location] and stays with
## the rune for the run; it scales the rune's numbers by the key's mode (see
## assets/data/rune_rarity.json _note for the multipliers and why). Pure: the
## table and the random stream are parameters (ADR-0003).
class_name RuneRarity
extends RefCounted

## The rarity a rune without one counts as.
const BASE: String = "simple"
## Statuses whose amount is a stack count (RunBuild._add_status ceils them).
const STACK_STATUSES: Array[String] = ["shock", "cuts"]
## Rune slots that carry a rarity (they have levels).
const RARE_SLOTS: Array[String] = ["strike", "dash", "flare", "passive"]

## Rarity ids weakest first (["simple"] when the table is empty).
static func order(tbl: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for v: Variant in (tbl.get("order", []) as Array):
		out.append(String(v))
	if out.is_empty():
		out.append(BASE)
	return out

## Weights of location `loc` (1..5), in order(); a missing location uses the
## highest listed one below it, then the lowest. Empty table -> [1].
static func weights(loc: int, tbl: Dictionary) -> Array[float]:
	var w: Dictionary = tbl.get("rarity_w", {})
	var out: Array[float] = []
	var best := -1
	for k: String in w:
		var n := int(k)
		if n <= loc and n > best:
			best = n
	if best < 0:
		for k: String in w:
			best = int(k) if best < 0 else mini(best, int(k))
	if best < 0:
		out.append(1.0)
		return out
	for v: Variant in (w[str(best)] as Array):
		out.append(maxf(0.0, float(v)))
	return out

## One rarity for location `loc`, weighted by rarity_w. Always consumes one randf.
static func roll(rng: RandomNumberGenerator, loc: int, tbl: Dictionary) -> String:
	var ids := order(tbl)
	var w := weights(loc, tbl)
	var total := 0.0
	for i in mini(w.size(), ids.size()):
		total += w[i]
	var u := rng.randf() * total
	if total <= 0.0:
		return ids[0]
	for i in mini(w.size(), ids.size()):
		u -= w[i]
		if u < 0.0:
			return ids[i]
	return ids[mini(w.size(), ids.size()) - 1]

## Rarities of the cards `ids` of an offer: {id: rarity} for runes of a
## RARE_SLOTS slot only (duos, legend, rest get none). `slot_of` maps id -> slot.
static func roll_offer(ids: Array[String], slot_of: Callable, rng: RandomNumberGenerator, loc: int, tbl: Dictionary) -> Dictionary:
	var out := {}
	for id in ids:
		if String(slot_of.call(id)) in RARE_SLOTS:
			out[id] = roll(rng, loc, tbl)
	return out

## Row of rarity `rar` ({} when unknown).
static func tier(rar: String, tbl: Dictionary) -> Dictionary:
	var t: Variant = (tbl.get("tiers", {}) as Dictionary).get(rar, {})
	return t if t is Dictionary else {}

## Display name («Золотая»); "" for an unknown rarity.
static func display_name(rar: String, tbl: Dictionary) -> String:
	return String(tier(rar, tbl).get("name", ""))

## Frame colour of rarity `rar` (bone grey when unknown).
static func colour(rar: String, tbl: Dictionary) -> Color:
	return Color(String(tier(rar, tbl).get("colour", "#b9b2a2")))

## 0 for the weakest rarity .. 3 for Былинная (frame ornament level).
static func rank(rar: String, tbl: Dictionary) -> int:
	return maxi(0, order(tbl).find(rar))

## Scaling mode of `key` in rune row `row`: scale, bonus, less, count or "".
## «amount» of a stack status counts as count.
static func mode_of(key: String, row: Dictionary, tbl: Dictionary) -> String:
	if key == "amount" and String(row.get("status", "")) in STACK_STATUSES:
		return "count"
	return String((tbl.get("modes", {}) as Dictionary).get(key, ""))

## Value `v` of `key` (mode from mode_of) at rarity `rar`. Unknown rarity,
## unknown key or the base rarity (m 1, add 0) give `v` unchanged.
static func scale(v: float, mode: String, rar: String, tbl: Dictionary) -> float:
	var t := tier(rar, tbl)
	if t.is_empty() or mode == "":
		return v
	var m := float(t.get("m", 1.0))
	match mode:
		"scale":
			return v * m
		"bonus":
			return 1.0 + (v - 1.0) * m
		"less":
			if v >= 1.0:
				return v
			return maxf(float(tbl.get("less_floor", 0.2)), 1.0 - (1.0 - v) * m)
		"count":
			return v + float(int(t.get("add", 0))) if v > 0.0 else v
	return v

## Copy of rune `row` with every per-level array scaled to rarity `rar` (the
## offer card's number line). Scalars stay (they are read through RunBuild.value).
static func scaled_row(row: Dictionary, rar: String, tbl: Dictionary) -> Dictionary:
	if tier(rar, tbl).is_empty() or rar == BASE:
		return row
	var out := row.duplicate()
	for k: String in row:
		var v: Variant = row[k]
		if not v is Array:
			continue
		var mode := mode_of(k, row, tbl)
		if mode == "":
			continue
		var a: Array = []
		for x: Variant in (v as Array):
			a.append(scale(float(x), mode, rar, tbl) if (x is float or x is int) else x)
		out[k] = a
	return out
