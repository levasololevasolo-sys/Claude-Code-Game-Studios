## Маршрут забега (TZ GD-01 + LD-4): which location row of locations.json each
## tier plays. Content of a location (lib, roster, boss, look, alt_boss,
## mini-boss, encounters, res, time of day) comes from route[tier-1]; difficulty
## (tier_hp, tier_dmg, threat budget, elite_from_tier, trail_combat_late, ...)
## stays keyed by RunState.tier. route = [] means the linear order 1..5.
## Tier slots listed in tuning `route_swap` (default [2, 3]) can take any of
## those locations in any order: the haven after tier route_swap[0]-1 shows one
## next_loc door per location still free.
## Opening rule (documented choice): the first runs stay linear; the choice
## opens once MetaState.runs >= route_from_runs AND bosses_beaten >= route_min_bosses.
## Pure except `active`, the route of the run being played, set by RunDirector
## (bind) so that readers holding only a tier (world, enemies, HUD, music) map it.
class_name RunRoute
extends RefCounted

## Route of the run in play (RunState.route); [] = linear. RunDirector.bind_route
## sets it on a new run, on a resume and on every route choice.
static var active: Array = []

## Points `active` at `run`'s route (null clears it).
static func bind(run: RunState) -> void:
	active = run.route if run != null else []

## Location key ("1".."5") played at `tier` on `route` ([] = linear). An entry
## out of range or empty falls back to str(tier). Pure.
static func key_in(route: Array, tier: int) -> String:
	if tier >= 1 and tier <= route.size():
		var k := str(route[tier - 1])
		if k != "" and k != "0":
			return k.trim_suffix(".0")
	return str(tier)

## Location key at `tier` on the active run's route.
static func key(tier: int) -> String:
	return key_in(active, tier)

## The locations.json row of `run` at its tier ({} when none). Pure given the table.
static func loc_row(run: RunState, locs: Dictionary = {}) -> Dictionary:
	var t: Dictionary = locs if not locs.is_empty() else Tune.table("locations")
	var tier := run.tier if run != null else 1
	var r: Variant = t.get(key_in(run.route if run != null else [], tier), {})
	return r if r is Dictionary else {}

## The row played at `tier` on the active route ({} when none).
static func row(tier: int, locs: Dictionary = {}) -> Dictionary:
	var t: Dictionary = locs if not locs.is_empty() else Tune.table("locations")
	var r: Variant = t.get(key(tier), {})
	return r if r is Dictionary else {}

## Tier where the location key `k` stands on `route`, 0 when it is not on it. Pure.
static func tier_of(route: Array, k: String, tiers: int = 5) -> int:
	for t in range(1, tiers + 1):
		if key_in(route, t) == k:
			return t
	return 0

## The linear route of `n` tiers: ["1", "2", ..., "n"]. Pure.
static func linear(n: int = 5) -> Array:
	var out: Array = []
	for i in range(1, n + 1):
		out.append(str(i))
	return out

## Swappable tier slots of tuning `t` (route_swap, default [2, 3]).
static func swap_slots(t: Dictionary) -> Array:
	var out: Array = []
	for x: Variant in t.get("route_swap", [2, 3]):
		out.append(int(x))
	return out

## True when this save may choose the route: finished runs >= route_from_runs
## and lair bosses beaten >= route_min_bosses (tuning). Pure.
static func unlocked(runs: int, bosses_beaten: int, t: Dictionary) -> bool:
	return runs >= int(t.get("route_from_runs", 2)) and bosses_beaten >= int(t.get("route_min_bosses", 1))

## Location keys the haven of `tier` offers for tier+1 on `route`: when tier+1
## is a swap slot and `open`, every swap-slot location not yet played on the
## route (tiers 1..tier), in route_swap order; otherwise the one the route
## already holds (key_in). Pure.
static func next_options(route: Array, tier: int, open: bool, t: Dictionary) -> Array:
	var nxt := tier + 1
	var slots := swap_slots(t)
	if not open or not slots.has(nxt):
		return [key_in(route, nxt)]
	var used := {}
	for i in range(1, nxt):
		used[key_in(route, i)] = true
	var out: Array = []
	for s: int in slots:
		var k := str(s)
		if not used.has(k):
			out.append(k)
	return out if not out.is_empty() else [key_in(route, nxt)]

## `route` with location `k` chosen for tier `tier`: the other swap-slot
## locations keep their relative order in the later swap slots (so choosing
## "3" at tier 2 gives ["1","3","2","4","5"]). A key outside the swap slots,
## or a tier outside them, leaves the route linear there. Pure.
static func pick(route: Array, tier: int, k: String, t: Dictionary, tiers: int = 5) -> Array:
	var out: Array = []
	for i in range(1, tiers + 1):
		out.append(key_in(route, i))
	var slots := swap_slots(t)
	if not slots.has(tier) or not slots.has(int(k)):
		return out
	var cur := tier_of(out, k, tiers)
	if cur < tier or cur == 0 or not slots.has(cur):
		return out
	# the swap-slot locations from `tier` on, in their order, without k
	var rest: Array = []
	for s: int in slots:
		if s >= tier and s <= tiers and out[s - 1] != k:
			rest.append(out[s - 1])
	for s: int in slots:
		if s == tier:
			out[s - 1] = k
		elif s > tier and s <= tiers and not rest.is_empty():
			out[s - 1] = rest.pop_front()
	return out

## Hp (or dmg) multiplier of a lair boss whose home tier is `home` fought at
## `tier`: 1 + k × (tier − home), never below 0.1. home <= 0 = 1.0. Pure.
static func boss_k(home: int, tier: int, k: float) -> float:
	if home <= 0:
		return 1.0
	return maxf(0.1, 1.0 + k * float(tier - home))
