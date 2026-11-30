## Door forks and rune pacing (GDD room-generation-and-doors §3.8, §3.9, §3.14,
## §3.16, F4.4, F4.6, edge cases 2, 3, 15). Pure: the random stream and the
## tuning are parameters (ADR-0003). A door is {type, god} where god is "" except
## for "god" doors. Not yet: cache, yaga, knight helmets (later steps).
class_name DoorRules
extends RefCounted

## Rewards that reset sinceGod.
const GOD_TYPES: Array[String] = ["god", "rod", "surica", "svarog"]
## Ordinary door types implemented now, with their tuning weight keys.
const ORDINARY: Array[String] = ["arms", "loot", "heal"]

## F4.4: is it time for a god?
static func god_time(since_god: int, gap_need: int) -> bool:
	return since_god >= gap_need

## gapNeed ∈ gap_need [lo, hi] (default {1, 2}, 50/50).
static func roll_gap(rng: RandomNumberGenerator, t: Dictionary) -> int:
	var g: Array = t.get("gap_need", [1, 2])
	return rng.randi_range(int(g[0]), int(g[1]))

## After a reward of `type`: god / rod / surica reset sinceGod and reroll gapNeed,
## anything else adds 1.
static func apply_pacing(run: RunState, type: String, rng: RandomNumberGenerator, t: Dictionary) -> void:
	if type in GOD_TYPES:
		run.since_god = 0
		run.gap_need = roll_gap(rng, t)
	else:
		run.since_god += 1

## Staged unlocks (§3.14, gods-and-runes §3.13): {gods, types}. `runs_done` =
## finished runs before this one, `bosses` = bosses ever beaten.
static func unlocks(runs_done: int, bosses: int, all_gods: Array[String], t: Dictionary) -> Dictionary:
	var gods: Array[String] = []
	var types: Array[String] = ["god", "loot", "heal"]
	if runs_done < int(t.get("unlock_all_gods_runs", 1)):
		gods.append(String(t.get("first_run_god", "kupala")))
	else:
		gods.assign(all_gods)
		types.append_array(["rod", "arms"])
	if bosses >= int(t.get("surica_min_bosses", 1)):  # balance pass 3: 0 = from the first run
		types.append("surica")
	return { "gods": gods, "types": types }

## Builds a fork. ctx: god_time (bool), gods (open gods), types (open types),
## can_surica (the hero holds a rune below max level).
## ctx also: held (gods the hero holds: their doors are god_held_w times more
## likely, gods-expansion §3.6 balance note), svarog_ok (the forge may show),
## svarog_due (redesign-plan С-4: the guaranteed forge of this location, no roll).
static func make_fork(rng: RandomNumberGenerator, ctx: Dictionary, t: Dictionary) -> Array[Dictionary]:
	var n := 3 if rng.randf() < float(t.get("fork_three", 0.45)) else 2
	var doors: Array[Dictionary] = []
	var types: Array = ctx.get("types", [])
	var gods: Array = ctx.get("gods", [])
	var held: Array = ctx.get("held", [])
	var hw := float(t.get("god_held_w", 1.0))
	if bool(ctx.get("god_time", false)) and "god" in types and not gods.is_empty():
		doors.append(_god_door(rng, gods, doors, held, hw))
		while doors.size() < n:
			if _free_gods(gods, doors).size() > 0 and rng.randf() < float(t.get("god_other_chance", 0.5)):
				doors.append(_god_door(rng, gods, doors, held, hw))
			elif "surica" in types and bool(ctx.get("can_surica", false)) and not _has(doors, "surica") \
					and rng.randf() < float(t.get("surica_chance", 0.35)):
				doors.append({ "type": "surica", "god": "" })
			elif "rod" in types and not _has(doors, "rod") and rng.randf() < float(t.get("rod_chance", 0.4)):
				doors.append({ "type": "rod", "god": "" })
			else:
				doors.append(ordinary(rng, doors, types, t))
	else:
		while doors.size() < n:
			doors.append(ordinary(rng, doors, types, t))
	if bool(ctx.get("svarog_ok", false)) and (bool(ctx.get("svarog_due", false)) or svarog_roll(rng, int(ctx.get("svarog_dry", 0)), t)):
		var at := doors.size() - 1
		for i in range(doors.size() - 1, -1, -1):
			if doors[i].type != "god":
				at = i
				break
		doors[at] = { "type": "svarog", "god": "svarog" }
	ensure_surica(doors, ctx, types)
	# Перекрёсток (redesign С-9): ctx.crossroads = crossroads.json "door" when it may show.
	if ctx.get("crossroads") is Dictionary and not (ctx.crossroads as Dictionary).is_empty():
		CrossroadsRules.place(doors, rng, ctx.crossroads)
	# «Встреча» (redesign У-11): ctx.meet = meetings.json "door" when it may show.
	if ctx.get("meet") is Dictionary and not (ctx.meet as Dictionary).is_empty():
		MeetingRules.place(doors, rng, ctx.meet)
	return doors

## Горн Сварога roll (gods-expansion §3.12, F): svarog_chance, × svarog_dry_mult
## after svarog_dry_runs runs in a row without one.
static func svarog_roll(rng: RandomNumberGenerator, dry: int, t: Dictionary) -> bool:
	var c := float(t.get("svarog_chance", 0.05))
	if dry >= int(t.get("svarog_dry_runs", 3)):
		c *= float(t.get("svarog_dry_mult", 2.0))
	return rng.randf() < c

## Puts the guaranteed Сурица of this location (balance pass 4, ctx.surica_due)
## on `doors` when the hero holds a rune to raise and none shows yet: on the
## first door from the end that is no god, forge, mini-boss, crossroads or
## meeting door, else on the last god door but the first; none such = left out. The caller runs it again after it cuts
## the fork to its gates. Returns true when a Сурица door is on `doors`.
static func ensure_surica(doors: Array, ctx: Dictionary, types: Array) -> bool:
	if _has(doors, "surica"):
		return true
	if not (bool(ctx.get("surica_due", false)) and "surica" in types and bool(ctx.get("can_surica", false))):
		return false
	for i in range(doors.size() - 1, -1, -1):
		if not (String(doors[i].type) in KEEP_OVER_SURICA):
			doors[i] = { "type": "surica", "god": "" }
			return true
	# Only gods and kept doors: the last god door but the first takes it.
	for i in range(doors.size() - 1, 0, -1):
		if String(doors[i].type) == "god":
			doors[i] = { "type": "surica", "god": "" }
			return true
	return false

## Doors of "power" (GD-03): a fork of three at god time holds at least one.
const POWER_TYPES: Array[String] = ["surica", "svarog", "arms", "rod"]
## GD-03: a fork of exactly three gates at god time (ctx.god_time, a god open)
## gets exactly one god door, at least one power door (POWER_TYPES) and at most
## one heal, rewriting loot / heal / extra god / arms / rod doors in place
## (never surica, svarog, miniboss, crossroads or meet: they carry their own
## pacing). Other forks are left as they are. `rng` only picks a god when one
## has to be added. Pure.
static func three_door(doors: Array, ctx: Dictionary, rng: RandomNumberGenerator, t: Dictionary) -> void:
	var types: Array = ctx.get("types", [])
	var gods: Array = ctx.get("gods", [])
	if doors.size() != 3 or not bool(ctx.get("god_time", false)) or not "god" in types or gods.is_empty():
		return
	# 1. Exactly one god door: extra gods become loot (step 3 may make them power).
	var first_god := -1
	for i in doors.size():
		if String(doors[i].type) == "god":
			if first_god < 0:
				first_god = i
			else:
				doors[i] = { "type": "loot", "god": "" }
	if first_god < 0:
		var at := _slot(doors, ["loot", "heal", "arms", "rod"])
		if at < 0:
			return
		doors[at] = _god_door(rng, gods, doors, ctx.get("held", []), float(t.get("god_held_w", 1.0)))
	# 2. At most one heal.
	var heal_seen := false
	for i in doors.size():
		if String(doors[i].type) == "heal":
			if heal_seen:
				doors[i] = { "type": "loot", "god": "" }
			heal_seen = true
	# 3. At least one power door, on a loot (else heal) door.
	if doors.any(func(d: Dictionary) -> bool: return String(d.type) in POWER_TYPES):
		return
	var pw := ""
	if "surica" in types and bool(ctx.get("can_surica", false)):
		pw = "surica"
	elif "rod" in types:
		pw = "rod"
	elif "arms" in types:
		pw = "arms"
	var at := _slot(doors, ["loot", "heal"])
	if pw != "" and at >= 0:
		doors[at] = { "type": pw, "god": "" }

## Index of the last door whose type is the first of `order` found, -1 when none.
static func _slot(doors: Array, order: Array) -> int:
	for ty: String in order:
		for i in range(doors.size() - 1, -1, -1):
			if String(doors[i].type) == ty:
				return i
	return -1

## Door types the guaranteed Сурица never replaces.
const KEEP_OVER_SURICA: Array[String] = ["god", "svarog", "miniboss", "crossroads", "meet"]

## Is the guaranteed Сурица of location `tier` still to show (balance pass 4)?
## True from tuning surica_due_from (0 = never) while fewer than `need`
## Сурица doors were put in forks of `tier` (`shown` = RunState.surica_shown,
## one entry a door; GD-05 «Тёмная тропа» needs 2). Pure.
static func surica_due(tier: int, shown: Array, t: Dictionary, need: int = 1) -> bool:
	var from := int(t.get("surica_due_from", 0))
	return from > 0 and tier >= from and shown_count(tier, shown) < need

## How many entries of `shown` are location `tier` (save floats count). Pure.
static func shown_count(tier: int, shown: Array) -> int:
	return shown.filter(func(x: Variant) -> bool: return int(x) == tier).size()

## Is the guaranteed forge of location `tier` still to show (redesign-plan С-4)?
## True when `tier` is in svarog_locs and no forge door was put in a fork of it
## yet (`shown` = RunState.forge_shown).
static func svarog_due(tier: int, shown: Array, t: Dictionary) -> bool:
	var locs: Array = t.get("svarog_locs", [])
	return locs.any(func(x: Variant) -> bool: return int(x) == tier) \
		and not shown.any(func(x: Variant) -> bool: return int(x) == tier)

## May the forge offer one more, paid upgrade (С-4 «третья перековка»): the
## free ones (svarog_per_run) are all taken, the paid one is not used, and
## svarog_third_hp > 0.
static func svarog_third_ok(taken: int, paid: bool, t: Dictionary) -> bool:
	return not paid and float(t.get("svarog_third_hp", 0.0)) > 0.0 and taken == int(t.get("svarog_per_run", 2))

## Health the third reforge costs: svarog_third_hp of the hero's max hp, rounded.
## The hero never drops below 1 hp from it (the caller clamps).
static func svarog_third_cost(max_hp: float, t: Dictionary) -> int:
	return roundi(maxf(0.0, max_hp) * float(t.get("svarog_third_hp", 0.25)))

## May a forge door show now: open, location ≥ svarog_min_loc, none yet in this
## location, fewer than svarog_per_run upgrades, and something left to offer.
static func svarog_ok(open: bool, tier: int, tiers_seen: Array, taken: int, offer_left: int, t: Dictionary) -> bool:
	return open and tier >= int(t.get("svarog_min_loc", 2)) and not tier in tiers_seen \
		and taken < int(t.get("svarog_per_run", 2)) and offer_left > 0

## Rune gods open for these stats (gods-expansion §3.14): rows of `gods_tbl`
## of kind "runes" (not Rod) whose `unlock` minimums are all met. stats: runs,
## bosses, boss_kinds, wins. Sorted.
static func gods_open(gods_tbl: Dictionary, stats: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in gods_tbl:
		var r: Variant = gods_tbl[id]
		if id.begins_with("_") or not r is Dictionary or id == "rod":
			continue
		if String((r as Dictionary).get("kind", "runes")) != "runes":
			continue
		var need: Dictionary = (r as Dictionary).get("unlock", {})
		var ok := true
		for k: String in need:
			ok = ok and int(stats.get(k, 0)) >= int(need[k])
		if ok:
			out.append(id)
	out.sort()
	return out

## The Prophet's choice (§3.13): `open` minus `off` (only gods with toggle);
## fewer than `min_on` left -> every open god.
static func enabled_gods(open: Array[String], off: Array[String], gods_tbl: Dictionary, min_on: int) -> Array[String]:
	var out: Array[String] = []
	for g in open:
		var tog := bool((gods_tbl.get(g, {}) as Dictionary).get("toggle", true))
		if not tog or not g in off:
			out.append(g)
	if out.size() < mini(min_on, open.size()):
		return open.duplicate()
	return out

## F4.6: weighted ordinary door not yet in the fork; empty pool -> loot (edge 2).
static func ordinary(rng: RandomNumberGenerator, doors: Array[Dictionary], types: Array, t: Dictionary) -> Dictionary:
	var pool: Array[String] = []
	var total := 0.0
	for ty in ORDINARY:
		if ty in types and not _has(doors, ty) and float(t.get(ty + "_w", 0.0)) > 0.0:
			pool.append(ty)
			total += float(t.get(ty + "_w", 0.0))
	if pool.is_empty():
		return { "type": "loot", "god": "" }
	var roll := rng.randf() * total
	for ty in pool:
		roll -= float(t.get(ty + "_w", 0.0))
		if roll < 0.0:
			return { "type": ty, "god": "" }
	return { "type": pool[-1], "god": "" }

## Room 1 of a location (§3.8 last line): a random god's rune if it is god time, else ordinary.
static func first_room_reward(rng: RandomNumberGenerator, ctx: Dictionary, t: Dictionary) -> Dictionary:
	var gods: Array = ctx.get("gods", [])
	if bool(ctx.get("god_time", false)) and not gods.is_empty():
		return _god_door(rng, gods, [])
	return ordinary(rng, [], ctx.get("types", []), t)

## Lair reward (§3.16, gods-and-runes §3.3): up to `count` different open gods;
## if the hero lacks some open god, at least one card is such a god.
static func lair_gods(rng: RandomNumberGenerator, open_gods: Array, held: Array, count: int) -> Array[String]:
	var pool: Array[String] = []
	pool.assign(open_gods)
	pool.sort()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var out: Array[String] = []
	out.assign(pool.slice(0, mini(count, pool.size())))
	var fresh: Array[String] = []
	fresh.assign(pool.filter(func(g: String) -> bool: return not g in held))
	if not fresh.is_empty() and out.all(func(g: String) -> bool: return g in held):
		out[out.size() - 1] = fresh[rng.randi_range(0, fresh.size() - 1)]
	return out

static func _god_door(rng: RandomNumberGenerator, gods: Array, doors: Array, held: Array = [], hw: float = 1.0) -> Dictionary:
	var free := _free_gods(gods, doors)
	if held.is_empty() or hw == 1.0:
		return { "type": "god", "god": free[rng.randi_range(0, free.size() - 1)] }
	var total := 0.0
	for g in free:
		total += hw if g in held else 1.0
	var roll := rng.randf() * total
	for g in free:
		roll -= hw if g in held else 1.0
		if roll < 0.0:
			return { "type": "god", "god": g }
	return { "type": "god", "god": free[-1] }

static func _free_gods(gods: Array, doors: Array) -> Array[String]:
	var out: Array[String] = []
	for g: String in gods:
		if not doors.any(func(d: Dictionary) -> bool: return d.type == "god" and d.god == g):
			out.append(g)
	out.sort()
	return out

static func _has(doors: Array, type: String) -> bool:
	return doors.any(func(d: Dictionary) -> bool: return d.type == type)
