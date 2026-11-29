## Встреча-задача (redesign plan У-2, level-designer §3): the pure state machine
## of one encounter of assets/data/encounters.json, plus the static helpers that
## choose encounters for a level and resolve a wave into enemy kinds under the
## room's threat budget (src/run/threat_budget.gd). EncounterSite is the node
## that executes it in the level (spawns, roots, the чур, the nest).
##
## States and transitions (explicit table TRANSITIONS):
##   idle → active (the hero walks in) → won | failed.
## Kinds: ambush (waves, win when every wave is out and dead), defend (hold
## the чур `survive` s while nearby enemies drain it; drained = failed),
## bombard (ranged waves on the high ledge), nest (broods while the nest
## stands; broken nest = won). Not won by time_max = failed (roots open).
class_name EncounterRunner
extends RefCounted

const TABLE: String = "encounters"
const TRANSITIONS: Dictionary = { "idle": ["active"], "active": ["won", "failed"], "won": [], "failed": [] }

## The encounter row (encounters.json list entry) and its kind row merged.
var def: Dictionary = {}
var kind_row: Dictionary = {}
var state: String = "idle"
## Seconds since the start.
var t: float = 0.0
## Waves spawned so far (index of the next wave).
var next_wave: int = 0
## Seconds since the last wave was cleared (for `at: clear` waves).
var clear_t: float = 0.0
var chur_hp: float = 0.0
var brood_t: float = 0.0
## Why it failed ("time", "chur"), "" otherwise.
var why: String = ""

## Runner of encounter `row` with the kinds table `kinds` (encounters.json "kinds").
static func make(row: Dictionary, kinds: Dictionary) -> EncounterRunner:
	var r := EncounterRunner.new()
	r.def = row
	r.kind_row = kinds.get(String(row.get("kind", "")), {})
	r.chur_hp = float(r.kind_row.get("chur_hp", 0.0))
	return r

## True when `from` → `to` is in TRANSITIONS.
static func can_go(from: String, to: String) -> bool:
	return (TRANSITIONS.get(from, []) as Array).has(to)

func _go(to: String) -> bool:
	if not can_go(state, to):
		return false
	state = to
	return true

## Starts the encounter (idle → active). False when already started.
func start() -> bool:
	return _go("active")

## The kind's win rule: "waves", "survive" or "nest".
func win_rule() -> String:
	return String(kind_row.get("win", "waves"))

## Waves of the encounter.
func waves() -> Array:
	return def.get("waves", [])

## One tick of `dt` s. ctx: alive (encounter enemies alive), attackers (alive
## enemies within chur_r of the чур), nest_broken (bool). Returns the events
## in order: {ev: "spawn", wave: i}, {ev: "brood"}, {ev: "won"},
## {ev: "failed", why}. Pure apart from the runner's own state.
func tick(dt: float, ctx: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state != "active":
		return out
	t += dt
	var alive := int(ctx.get("alive", 0))
	var ws := waves()
	# Waves: a timed wave at its second, a `start` wave at once, a `clear` wave
	# `gap` s after everything before it is out and dead.
	if alive == 0 and next_wave > 0:
		clear_t += dt
	else:
		clear_t = 0.0
	while next_wave < ws.size():
		var at: Variant = (ws[next_wave] as Dictionary).get("at", "start")
		var go := false
		if at is String and String(at) == "start":
			go = true
		elif at is String and String(at) == "clear":
			go = next_wave == 0 or (alive == 0 and clear_t >= float(kind_row.get("gap", 1.0)))
		else:
			go = t >= float(at)
		if not go:
			break
		out.append({ "ev": "spawn", "wave": next_wave })
		next_wave += 1
		clear_t = 0.0
		alive += 1  # the new wave is alive until the next tick says otherwise
	match win_rule():
		"survive":
			chur_hp -= float(ctx.get("attackers", 0)) * float(kind_row.get("chur_dps", 0.0)) * dt
			if chur_hp <= 0.0:
				chur_hp = 0.0
				why = "chur"
				_go("failed")
				out.append({ "ev": "failed", "why": why })
				return out
			if t >= float(kind_row.get("survive", 30.0)):
				_go("won")
				out.append({ "ev": "won" })
				return out
		"nest":
			if bool(ctx.get("nest_broken", false)):
				_go("won")
				out.append({ "ev": "won" })
				return out
			brood_t += dt
			if brood_t >= float(kind_row.get("brood_t", 7.0)):
				brood_t = 0.0
				if int(ctx.get("alive", 0)) < int(kind_row.get("brood_max", 5)):
					out.append({ "ev": "brood" })
		_:
			if next_wave >= ws.size() and int(ctx.get("alive", 0)) == 0 and out.is_empty():
				_go("won")
				out.append({ "ev": "won" })
				return out
	if t >= float(kind_row.get("time_max", 150.0)):
		why = "time"
		_go("failed")
		out.append({ "ev": "failed", "why": why })
	return out

## True once won or failed.
func done() -> bool:
	return state == "won" or state == "failed"

# ------------------------------------------------------------- level helpers

## Encounters of the table (`enc` = encounters.json) open for `tier` at stage
## role `stage` (zaslon / elite). A row's `loc` lists location lands
## (locations.json "land": swamp, forest, frost, bridge, koschei) and is matched
## against `land` (LD-4: the route moves a land between tiers); a number in it
## is still read as a tier for old rows. [] = every location. Pure.
static func candidates(enc: Dictionary, tier: int, stage: String, land: String = "") -> Array:
	var out: Array = []
	for row: Dictionary in enc.get("list", []):
		if int(row.get("tier_min", 1)) > tier:
			continue
		if not loc_ok(row.get("loc", []), tier, land):
			continue
		if (row.get("stages", []) as Array).has(stage):
			out.append(row)
	return out

## True when an encounter `loc` list admits the location of land `land` at
## `tier`: empty, or it holds `land`, or (old rows) the tier number. Pure.
static func loc_ok(locs: Array, tier: int, land: String) -> bool:
	if locs.is_empty():
		return true
	for x: Variant in locs:
		if x is String and String(x) != "" and String(x) == land:
			return true
		if (x is int or x is float) and int(x) == tier:
			return true
	return false

## Weighted pick of one encounter id among `rows`; "" when empty. Pure given `rng`.
static func pick_id(rng: RandomNumberGenerator, rows: Array) -> String:
	if rows.is_empty():
		return ""
	var total := 0.0
	for r: Dictionary in rows:
		total += maxf(0.0, float(r.get("weight", 1.0)))
	var roll := rng.randf() * total
	for r: Dictionary in rows:
		roll -= maxf(0.0, float(r.get("weight", 1.0)))
		if roll <= 0.0:
			return String(r.id)
	return String((rows[-1] as Dictionary).id)

## Row of encounter `id` in `enc`, {} when missing.
static func row(enc: Dictionary, id: String) -> Dictionary:
	for r: Dictionary in enc.get("list", []):
		if String(r.get("id", "")) == id:
			return r
	return {}

## Kinds of the roster open in room `k` (`intro` = locations.json intro) whose
## pack role passes `pool` ("ranged": ranged; "front": front roles of
## recipes; "fodder": fodder and flyers), without spot kinds. Pure.
static func pool_kinds(pool: String, k: int, intro: Dictionary, table: Dictionary, rc: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in intro:
		if int(intro[id]) > k or String((table.get(id, {}) as Dictionary).get("spot", "")) != "":
			continue
		var role := PackRecipes.role_of(id, table)
		var ok := false
		match pool:
			"ranged":
				ok = role == "ranged"
			"front":
				ok = (rc.get("front_roles", []) as Array).has(role)
			"fodder":
				ok = role == "fodder" or role == "flyer"
		if ok:
			out.append(id)
	return out

## Kinds (and slots, elites) of `wave` in room k of `tier`, cut to
## wave.budget × B(tier, k) (budget share clamped to 1, ThreatBudget.fit; the
## first member always stays). recipes = packs.json "recipes", tune = the
## tuning dictionary, tc = ThreatBudget.config(), runs = finished runs.
## A role pool without its role open falls back to the whole open roster.
## Returns {kinds, slots, elites, budget, spent}. Pure given `rng`.
static func wave_kinds(rng: RandomNumberGenerator, wave: Dictionary, tier: int, k: int, runs: int, recipes: Array,
		intro: Dictionary, table: Dictionary, tune: Dictionary, tc: Dictionary) -> Dictionary:
	var rc := PackRecipes.config(tune)
	var b := ThreatBudget.budget(tier, k, runs, tc) * clampf(float(wave.get("budget", 1.0)), 0.05, 1.0)
	var kinds: Array[String] = []
	var slots: Array[String] = []
	var pool := String(wave.get("pack", "recipe"))
	var max_n := int(tune.get("encounter_wave_max", 6))
	if pool == "recipe":
		var always := rc.duplicate()
		always["share"] = 1.0
		var r := PackRecipes.pick(rng, recipes, tier, k, max_n, intro, always)
		if not r.is_empty():
			kinds = r.kinds
			slots = r.slots
		else:
			pool = "front"
	if kinds.is_empty():
		var ids := pool_kinds(pool, k, intro, table, rc)
		if ids.is_empty():
			ids = pool_kinds("front", k, intro, table, rc)
		if ids.is_empty():
			ids = pool_kinds("fodder", k, intro, table, rc)
		var guard := 0
		var spent := 0.0
		while not ids.is_empty() and kinds.size() < max_n and guard < 32:
			guard += 1
			var id: String = ids[rng.randi_range(0, ids.size() - 1)]
			var th := ThreatBudget.enemy_threat(id, false, table, tc)
			if not kinds.is_empty() and spent + th > b + 0.0001:
				break
			kinds.append(id)
			slots.append("high" if String(wave.get("spawn", "E")) == "high" else "front")
			spent += th
	var elites: Array = []
	for j in mini(int(wave.get("elite", 0)), kinds.size()):
		elites.append(j)
	var f := ThreatBudget.fit(kinds, elites, b, true, table, tc)
	kinds.resize(int(f.n))
	slots.resize(int(f.n))
	elites = elites.filter(func(j: int) -> bool: return j < int(f.n))
	return { "kinds": kinds, "slots": slots, "elites": elites, "budget": b, "spent": float(f.spent) }
