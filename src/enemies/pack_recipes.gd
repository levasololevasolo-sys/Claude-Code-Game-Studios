## Рецепты стай (redesign plan У-3, level-designer §4): authored packs «front +
## ranged + nuisance» per location in assets/data/packs.json, with a formation
## (front row, back row, flyers high) and the `answers` the player reads. World
## asks pick() first and falls back to EnemyRoster's role quotas when no recipe
## fits. Pure logic: no nodes, every input passed in.
class_name PackRecipes
extends RefCounted

const TABLE: String = "packs"
## Slots a member may take.
const SLOTS: Array[String] = ["front", "back", "high"]
## Defaults of tuning.json "recipes".
const DEFAULTS: Dictionary = {
	"share": 0.85, "back_dx": 210.0, "high_dy": 170.0, "front_roles": ["bruiser", "fodder", "ambusher"],
	"answers": ["parry", "dodge", "punish"],
}

## tuning.json "recipes" over DEFAULTS (`t` = the tuning dictionary).
static func config(t: Dictionary) -> Dictionary:
	var c := DEFAULTS.duplicate(true)
	c.merge(t.get("recipes", {}), true)
	return c

## Pack role of `kind` (enemies.json pack_role; a reskin uses its base's role).
static func role_of(kind: String, table: Dictionary) -> String:
	var row: Dictionary = table.get(kind, {})
	if row.has("pack_role"):
		return String(row.pack_role)
	var base := String(row.get("base", ""))
	if base != "" and base != kind:
		return role_of(base, table)
	return "fodder"

## True when `kind` flies (own row or its base's).
static func flies(kind: String, table: Dictionary) -> bool:
	var row: Dictionary = table.get(kind, {})
	if row.has("flies"):
		return bool(row.flies)
	var base := String(row.get("base", ""))
	return base != "" and base != kind and flies(base, table)

## Recipes of location `tier` open in room `k`: every member kind is in `intro`
## with its room ≤ k, and the recipe has at most `size` members. Pure.
static func open_for(recipes: Array, tier: int, k: int, size: int, intro: Dictionary) -> Array:
	var out: Array = []
	for r: Dictionary in recipes:
		if int(r.get("loc", 0)) != tier or int(r.get("tier_min", 0)) > tier:
			continue
		var ms: Array = r.get("members", [])
		if ms.is_empty() or ms.size() > size:
			continue
		var ok := true
		for m: Dictionary in ms:
			var kd := String(m.kind)
			if not intro.has(kd) or int(intro[kd]) > k:
				ok = false
				break
		if ok:
			out.append(r)
	return out

## Picks a recipe for a pack of up to `size` members in room `k` of `tier`
## (recipes = packs.json "recipes"). Prefers the fullest recipes (size or
## size − 1 members), then by weight. Returns {id, name, kinds, slots, answers}
## or {} when none is open, or when the roll misses recipes.share (the old
## role quotas then build the pack, for variety). Pure given `rng`.
static func pick(rng: RandomNumberGenerator, recipes: Array, tier: int, k: int, size: int, intro: Dictionary, c: Dictionary) -> Dictionary:
	if rng.randf() >= float(c.get("share", 0.85)):
		return {}
	var open := open_for(recipes, tier, k, size, intro)
	if open.is_empty():
		return {}
	var full := open.filter(func(r: Dictionary) -> bool: return (r.members as Array).size() >= size - 1)
	var pool: Array = full if not full.is_empty() else open
	var total := 0.0
	for r: Dictionary in pool:
		total += maxf(0.0, float(r.get("weight", 1.0)))
	var roll := rng.randf() * total
	var chosen: Dictionary = pool[-1]
	for r: Dictionary in pool:
		roll -= maxf(0.0, float(r.get("weight", 1.0)))
		if roll <= 0.0:
			chosen = r
			break
	return unpack(chosen)

## The flat form of one recipe: {id, name, kinds, slots, answers}. Pure.
static func unpack(r: Dictionary) -> Dictionary:
	var kinds: Array[String] = []
	var slots: Array[String] = []
	for m: Dictionary in r.get("members", []):
		kinds.append(String(m.kind))
		slots.append(String(m.get("slot", "front")))
	return { "id": String(r.get("id", "")), "name": String(r.get("name", "")), "kinds": kinds, "slots": slots, "answers": r.get("answers", {}) }

## Spawn offset of member `j` from the pack's marker: the front row is centred
## on it, the back row stands back_dx behind it (`away` = +1 when the hero comes
## from the left, −1 from the right), flyers hover high_dy above the back row.
## `gap` = spacing inside a row. Pure.
static func slot_offset(slots: Array, j: int, away: int, gap: float, c: Dictionary) -> Vector2:
	var slot := String(slots[j])
	var same: Array[int] = []
	for i in slots.size():
		if String(slots[i]) == slot:
			same.append(i)
	var n := same.size()
	var at := same.find(j)
	var x := (at - (n - 1) / 2.0) * gap
	match slot:
		"back":
			return Vector2(x + away * float(c.back_dx), 0.0)
		"high":
			return Vector2(x + away * float(c.back_dx) * 0.5, -float(c.high_dy))
	return Vector2(x, 0.0)

## Problems of one recipe against the pack rules (enemies-and-elites §3.2 and
## tuning caps): slots, at most max_flyers_per_pack flyers, high = flyers only,
## role caps pack_role_max, support only from pack_support_min members, at most
## pack_kinds_max[tier] distinct kinds, a front-row member of a front role, one
## member off the front row (the ranged or nuisance part), the answers filled,
## no spot kinds. [] = valid. Pure.
static func problems(r: Dictionary, table: Dictionary, t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var c := config(t)
	var id := String(r.get("id", "?"))
	var ms: Array = r.get("members", [])
	var tier := int(r.get("loc", 1))
	var fly := 0
	var roles := {}
	var per_kind := {}
	var kinds := {}
	var front := false
	var off_front := false
	for m: Dictionary in ms:
		var kd := String(m.kind)
		var slot := String(m.get("slot", ""))
		if not table.has(kd):
			out.append("%s: unknown kind %s" % [id, kd])
			continue
		if not SLOTS.has(slot):
			out.append("%s: bad slot %s" % [id, slot])
		if String((table[kd] as Dictionary).get("spot", "")) != "":
			out.append("%s: spot kind %s" % [id, kd])
		var role := role_of(kd, table)
		var f := flies(kd, table)
		if f:
			fly += 1
		if slot == "high" and not f:
			out.append("%s: %s high but walks" % [id, kd])
		if slot == "front" and (c.front_roles as Array).has(role):
			front = true
		if slot != "front":
			off_front = true
		roles[role] = int(roles.get(role, 0)) + 1
		per_kind[kd] = int(per_kind.get(kd, 0)) + 1
		kinds[kd] = true
	if fly > int(t.get("max_flyers_per_pack", 2)):
		out.append("%s: %d flyers" % [id, fly])
	var caps: Dictionary = t.get("pack_role_max", {})
	var per_kind_roles: Array = t.get("pack_role_per_kind", [])
	for role: String in caps:
		if per_kind_roles.has(role):
			for kd: String in per_kind:
				if role_of(kd, table) == role and int(per_kind[kd]) > int(caps[role]):
					out.append("%s: %d %s %s" % [id, per_kind[kd], role, kd])
		elif int(roles.get(role, 0)) > int(caps[role]):
			out.append("%s: %d %s" % [id, roles[role], role])
	if roles.has("support") and ms.size() < int(t.get("pack_support_min", 3)):
		out.append("%s: support in a pack of %d" % [id, ms.size()])
	var kmax: Array = t.get("pack_kinds_max", [99])
	if kinds.size() > int(kmax[clampi(tier - 1, 0, kmax.size() - 1)]):
		out.append("%s: %d kinds" % [id, kinds.size()])
	if not front:
		out.append("%s: no front" % id)
	if not off_front:
		out.append("%s: no ranged or nuisance" % id)
	var ans: Dictionary = r.get("answers", {})
	for key: String in c.answers:
		if String(ans.get(key, "")).strip_edges() == "":
			out.append("%s: answers.%s empty" % [id, key])
	return out
