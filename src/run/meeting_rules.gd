## Дверь «Встреча» (redesign-plan У-11) and the freed Хозяева (БС-5): pure
## rules. A meeting door {type: "meet"} replaces a plain door of a fork at most
## once per location; behind it one event of meetings.json is drawn, the hero
## picks an option and its effects resolve into plain deltas (hp, embers, res,
## charge) and actions (rune, arms, curse, cleanse) that the RunDirector applies
## through the systems that already exist. Tables, rolls and run values come in
## as parameters. Data: assets/data/meetings.json.
class_name MeetingRules
extends RefCounted

const TYPE: String = "meet"
## Door types a meeting never replaces.
const KEEP: Array[String] = ["god", "svarog", "crossroads"]
## Effect types that are actions, not numbers.
const ACTIONS: Array[String] = ["rune", "arms", "curse", "cleanse"]
## Story flag prefix set on the first kill of a boss (БС-5 boss_freed).
const FREED_PREFIX: String = "boss_freed_"

## The door settings (meetings.json "door").
static func door_cfg(tbl: Dictionary) -> Dictionary:
	return tbl.get("door", {})

## May a meeting door show now: run number `runs` ≥ door.min_runs, location
## `tier` ≥ door.min_loc, and none showed in this location yet (`tiers_seen`).
static func door_ok(runs: int, tier: int, tiers_seen: Array, cfg: Dictionary) -> bool:
	return runs >= int(cfg.get("min_runs", 1)) and tier >= int(cfg.get("min_loc", 1)) and not tier in tiers_seen

## Rolls door.chance; on success replaces the last door of `doors` that is not a
## god, forge or crossroads door. Returns true when placed. One roll consumed.
static func place(doors: Array[Dictionary], rng: RandomNumberGenerator, cfg: Dictionary) -> bool:
	if rng.randf() >= float(cfg.get("chance", 0.3)):
		return false
	for i in range(doors.size() - 1, -1, -1):
		if not String(doors[i].get("type", "")) in KEEP:
			doors[i] = { "type": TYPE, "god": "" }
			return true
	return false

## The БС-5 flag of boss `id`.
static func freed_flag(id: String) -> String:
	return FREED_PREFIX + id

## Boss ids freed in story `flags` (sorted).
static func freed_ids(flags: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for f: Variant in flags:
		var s := String(f)
		if s.begins_with(FREED_PREFIX) and bool(flags[f]):
			out.append(s.trim_prefix(FREED_PREFIX))
	out.sort()
	return out

## Event ids that may show in location `tier`: tiers empty or holding it, the
## needs_freed boss is in `freed`, not in `met` (this run). Sorted.
static func pool(tbl: Dictionary, tier: int, freed: Array, met: Array) -> Array[String]:
	var out: Array[String] = []
	var ev: Dictionary = tbl.get("events", {})
	for id: String in ev:
		var e: Dictionary = ev[id]
		var tiers: Array = e.get("tiers", [])
		if id in met or (not tiers.is_empty() and not tier in tiers and not float(tier) in tiers):
			continue
		var need := String(e.get("needs_freed", ""))
		if need != "" and not need in freed:
			continue
		out.append(id)
	out.sort()
	return out

## Weight of event `e`: weight, × door.freed_weight_mult for a freed-boss event.
static func weight(e: Dictionary, cfg: Dictionary) -> float:
	var w := maxf(0.0, float(e.get("weight", 1.0)))
	return w * float(cfg.get("freed_weight_mult", 1.0)) if String(e.get("needs_freed", "")) != "" else w

## Draws an event id of pool() by weight ("" when none). One roll consumed.
static func pick(rng: RandomNumberGenerator, tbl: Dictionary, tier: int, freed: Array, met: Array) -> String:
	var ids := pool(tbl, tier, freed, met)
	if ids.is_empty():
		return ""
	var ev: Dictionary = tbl.get("events", {})
	var cfg := door_cfg(tbl)
	var total := 0.0
	for id in ids:
		total += weight(ev[id], cfg)
	var r := rng.randf() * total
	for id in ids:
		r -= weight(ev[id], cfg)
		if r < 0.0:
			return id
	return ids[ids.size() - 1]

## True when the hero with `embers` run embers can pay option `opt`.
static func affordable(opt: Dictionary, embers: int) -> bool:
	return embers >= int((opt.get("cost", {}) as Dictionary).get("embers", 0))

## Resolves option `opt` with roll `roll` (0..1, used by gamble effects):
## {effects: flat list without gambles, text: outcome line}. The cost is put
## in front as an embers effect.
static func resolve(opt: Dictionary, roll: float) -> Dictionary:
	var out: Array = []
	var text := String(opt.get("out", ""))
	var cost := int((opt.get("cost", {}) as Dictionary).get("embers", 0))
	if cost > 0:
		out.append({ "t": "embers", "n": -cost })
	for e: Dictionary in opt.get("effects", []):
		if String(e.get("t", "")) == "gamble":
			var win := roll < float(e.get("chance", 0.5))
			out.append_array(e.get("win" if win else "lose", []))
			var t := String(e.get("win_text" if win else "lose_text", ""))
			if t != "":
				text = t if text == "" else text + " " + t
		else:
			out.append(e)
	return { "effects": out, "text": text }

## Sums the numeric effects for a hero at `hp` of `max_hp`: {hp, embers, res,
## charge, actions: [action types in order]}. hp frac × max_hp, rounded; the hp
## delta never takes the hero below 1 hp nor above max_hp.
static func deltas(effects: Array, hp: float, max_hp: float) -> Dictionary:
	var d := { "hp": 0.0, "embers": 0, "res": 0, "charge": 0.0, "actions": [] }
	var h := 0.0
	for e: Dictionary in effects:
		var t := String(e.get("t", ""))
		match t:
			"hp":
				h += roundf(max_hp * float(e.get("frac", 0.0)))
			"embers":
				d.embers += int(e.get("n", 0))
			"res":
				d.res += int(e.get("n", 0))
			"charge":
				d.charge += float(e.get("n", 0))
			_:
				if t in ACTIONS:
					(d.actions as Array).append(t)
	d.hp = clampf(hp + h, minf(hp, 1.0), maxf(max_hp, hp)) - hp
	return d

## Embers left after `delta` (never below 0).
static func embers_after(embers: int, delta: int) -> int:
	return maxi(0, embers + delta)
