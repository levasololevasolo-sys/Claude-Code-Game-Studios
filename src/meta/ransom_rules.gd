## Ransom of the captives for Кощеево злато (design/gdd/ransom-captives.md):
## after the first win Офеня buys five named captives out of Кощеево царство,
## the n-th ransom costing prices[n] gold whoever it is. Each ransom writes
## meta.story.ransom[id] = {n, paid} and the flag ransom_<id> (its scene rs_<id>,
## its codex entry, its Гостинец). When Офеня leaves for good the rest go free
## (free_rest, flag ransom_free). Pure: meta and table are parameters.
class_name RansomRules
extends RefCounted

## The shipped table (assets/data/ransom.json).
static func table() -> Dictionary:
	return Tune.table("ransom")

## Captive ids in file order (= menu order).
static func ids(t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for c: Variant in t.get("captives", []):
		if c is Dictionary and String((c as Dictionary).get("id", "")) != "":
			out.append(String(c.id))
	return out

## The captive row of `id`, {} when there is none.
static func captive(id: String, t: Dictionary) -> Dictionary:
	for c: Variant in t.get("captives", []):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == id:
			return c
	return {}

## True when the ransom row is open at Офеня: meta.wins >= unlock_wins.
static func open(m: MetaState, t: Dictionary) -> bool:
	return m.wins >= int(t.get("unlock_wins", 1))

## The ransomed captives {id: {n, paid}} ({} on an old save or a broken value).
static func ransomed(m: MetaState) -> Dictionary:
	var r: Variant = m.story.get("ransom", {})
	return r if r is Dictionary else {}

## True when captive `id` is ransomed (or freed).
static func done(m: MetaState, id: String) -> bool:
	return ransomed(m).has(id)

## How many are ransomed.
static func count(m: MetaState) -> int:
	return ransomed(m).size()

## Gold of the next ransom: prices[count]; -1 when the prices run out or all are ransomed.
static func price(m: MetaState, t: Dictionary) -> int:
	var prices: Array = t.get("prices", [])
	var c := count(m)
	if c >= prices.size() or c >= ids(t).size():
		return -1
	return int(prices[c])

## What stops ransoming `id` now, checked in this order: "unknown" (no such
## captive), "closed" (no win yet), "done" (ransomed), "gold" (res.gold < price);
## "" when it can be done.
static func block(m: MetaState, id: String, t: Dictionary) -> String:
	if captive(id, t).is_empty():
		return "unknown"
	if not open(m, t):
		return "closed"
	if done(m, id):
		return "done"
	var p := price(m, t)
	if p < 0 or int(m.res.get("gold", 0)) < p:
		return "gold"
	return ""

## Ransoms `id` (§3.6 step 4): price taken before the count grows, gold paid,
## story.ransom[id] = {n: count + 1, paid: price}, flag ransom_<id> set. False
## and nothing changed when block() is not "".
static func pay(m: MetaState, id: String, t: Dictionary) -> bool:
	if block(m, id, t) != "":
		return false
	var p := price(m, t)
	var c := count(m)
	m.res["gold"] = int(m.res.get("gold", 0)) - p
	var r := ransomed(m)
	r[id] = { "n": c + 1, "paid": p }
	m.story["ransom"] = r
	(m.story.flags as Dictionary)[flag(id)] = true
	return true

## Офеня left for good (§3.8): every captive not yet ransomed is freed for
## nothing (paid 0, flag ransom_<id>), and ransom_free is set. Returns the
## freed ids ([] when the ransom is not open or nobody is left).
static func free_rest(m: MetaState, t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not open(m, t):
		return out
	var r := ransomed(m)
	for id in ids(t):
		if r.has(id):
			continue
		r[id] = { "n": r.size() + 1, "paid": 0 }
		(m.story.flags as Dictionary)[flag(id)] = true
		out.append(id)
	if not out.is_empty():
		m.story["ransom"] = r
		(m.story.flags as Dictionary)["ransom_free"] = true
	return out

## The scene id of captive `id` in navi_scenes.json.
static func scene_id(id: String) -> String:
	return "rs_" + id

## The story flag of captive `id`.
static func flag(id: String) -> String:
	return "ransom_" + id

## Codex entries of the «Полоняне» tab: one per ransomed captive in ransom
## order (story.ransom[id].n), {title: name, known: true, text: codex}.
static func codex_entries(m: MetaState, t: Dictionary) -> Array[Dictionary]:
	var r := ransomed(m)
	var list: Array = ids(t).filter(func(id: String) -> bool: return r.has(id))
	list.sort_custom(func(a: String, b: String) -> bool:
		return int((r[a] as Dictionary).get("n", 0) if r[a] is Dictionary else 0) < int((r[b] as Dictionary).get("n", 0) if r[b] is Dictionary else 0))
	var out: Array[Dictionary] = []
	for id: String in list:
		var c := captive(id, t)
		out.append({ "title": String(c.get("name", id)), "known": true, "text": String(c.get("codex", "")) })
	return out
