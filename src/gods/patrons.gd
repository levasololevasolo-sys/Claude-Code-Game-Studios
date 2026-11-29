## Run patrons and the duo pity (redesign-plan С-2): each run draws `patrons_n`
## of the open gods, and the draw holds at least `patrons_min_duos` god pairs
## that share a duo (Союз), so a build can always reach one. Every door, lair
## and start offer of the run comes from the patrons. Duo pity: the offer
## windows where a duo could show but did not are counted, and the
## `duo_pity`-th window shows one for sure (3 = the 3rd window). Pure: the
## random stream and the tables are parameters (ADR-0003).
class_name Patrons
extends RefCounted

## God pairs [a, b] (sorted inside, list sorted) of every implemented duo row
## of runes.json `table`.
static func duo_pairs(table: Dictionary) -> Array:
	var out: Array = []
	for id: String in table:
		var r: Variant = table[id]
		if id.begins_with("_") or not r is Dictionary or String((r as Dictionary).get("slot", "")) != "duo":
			continue
		if not bool((r as Dictionary).get("implemented", true)):
			continue
		var gs: Array = (r as Dictionary).get("gods", [])
		if gs.size() != 2:
			continue
		var p := [String(gs[0]), String(gs[1])]
		p.sort()
		if not p in out:
			out.append(p)
	out.sort()
	return out

## Number of `pairs` whose both gods are in `gods`.
static func pairs_in(gods: Array, pairs: Array) -> int:
	var n := 0
	for p: Array in pairs:
		if String(p[0]) in gods and String(p[1]) in gods:
			n += 1
	return n

## The run's patrons: `n` of `open` (all of them when there are no more than
## `n`), drawn evenly among the n-sets holding at least `min_pairs` duo pairs;
## when no set reaches it, among the sets with the most pairs. Result sorted.
## Deterministic for a seeded `rng` (one randi_range call).
static func pick(rng: RandomNumberGenerator, open: Array, pairs: Array, n: int, min_pairs: int) -> Array[String]:
	var gods: Array[String] = []
	for g: Variant in open:
		if not String(g) in gods:
			gods.append(String(g))
	gods.sort()
	if n <= 0 or gods.size() <= n:
		return gods
	var best: Array = []
	var best_n := -1
	var good: Array = []
	for combo: Array in _combos(gods, n):
		var k := pairs_in(combo, pairs)
		if k >= min_pairs:
			good.append(combo)
		if k > best_n:
			best_n = k
			best = [combo]
		elif k == best_n:
			best.append(combo)
	var from: Array = good if not good.is_empty() else best
	var out: Array[String] = []
	out.assign(from[rng.randi_range(0, from.size() - 1)])
	return out

## Every `n`-subset of sorted `items`, in lexicographic order.
static func _combos(items: Array[String], n: int) -> Array:
	var out: Array = []
	var idx: Array[int] = []
	for i in n:
		idx.append(i)
	var m := items.size()
	while true:
		var c: Array = []
		for i in idx:
			c.append(items[i])
		out.append(c)
		var j := n - 1
		while j >= 0 and idx[j] == m - n + j:
			j -= 1
		if j < 0:
			break
		idx[j] += 1
		for k in range(j + 1, n):
			idx[k] = idx[k - 1] + 1
	return out

## Patrons kept from a saved run: the saved ones still open; when none is
## left (gods switched off since), a fresh pick is needed and [] is returned.
static func restore(saved: Array, open: Array) -> Array[String]:
	var out: Array[String] = []
	for g: Variant in saved:
		if String(g) in open and not String(g) in out:
			out.append(String(g))
	return out

## Does this offer window force a duo? `dry` = windows with a possible duo that
## showed none so far; `pity` = duo_pity (0 or less = never forced).
static func duo_forced(dry: int, pity: int) -> bool:
	return pity > 0 and dry >= pity - 1

## The dry counter after an offer window: a shown duo resets it, a possible but
## missing duo adds one, a window with no possible duo leaves it.
static func next_dry(dry: int, possible: bool, shown: bool) -> int:
	if shown:
		return 0
	return dry + 1 if possible else dry
