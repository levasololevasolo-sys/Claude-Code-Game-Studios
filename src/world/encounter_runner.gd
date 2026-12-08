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
## stands; broken nest = won), lamp (a defend whose чур is a lamp: drained, it
## goes out — the room goes dark — and the hold goes on), hunt (an elite quarry
## that leaves at time_max; killed = won), guard (клад: win the waves while
## the enemies carry off at most items - keep_min of the items). Not won by
## time_max = failed (roots open).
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
## Why it failed ("time", "chur", "fled", "carried"), "" otherwise.
var why: String = ""
## Lamp kind: the lamp went out (the room is dark until the fight ends).
var lamp_out: bool = false

## Win rules that keep the hold going when the чур is drained.
const LAMP_KEY: String = "lamp"

## Runner of encounter `row` with the kinds table `kinds` (encounters.json "kinds").
static func make(row: Dictionary, kinds: Dictionary) -> EncounterRunner:
	var r := EncounterRunner.new()
	r.def = row
	r.kind_row = (kinds.get(String(row.get("kind", "")), {}) as Dictionary).duplicate()
	# A row's "tune" overrides its kind's numbers (drake_nest nest_hits, kladovaya time_max).
	r.kind_row.merge(row.get("tune", {}) as Dictionary, true)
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

## The kind's win rule: "waves", "survive", "nest", "hunt" or "keep".
func win_rule() -> String:
	return String(kind_row.get("win", "waves"))

## Waves of the encounter.
func waves() -> Array:
	return def.get("waves", [])

## One tick of `dt` s. ctx: alive (encounter enemies alive), attackers (alive
## enemies within chur_r of the чур), nest_broken (bool), quarry_dead (hunt;
## absent = every spawned enemy dead), lost (guard: items carried off).
## Returns the events in order: {ev: "spawn", wave: i}, {ev: "brood"},
## {ev: "lamp_out"}, {ev: "won"}, {ev: "failed", why}. Pure apart from the
## runner's own state.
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
			if chur_hp <= 0.0 and bool(kind_row.get(LAMP_KEY, false)):
				# Lamp: out, the room goes dark, the hold goes on (no fail).
				chur_hp = 0.0
				if not lamp_out:
					lamp_out = true
					out.append({ "ev": "lamp_out" })
			elif chur_hp <= 0.0:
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
		"hunt":
			var dead_q := bool(ctx.get("quarry_dead", int(ctx.get("alive", 0)) == 0))
			if next_wave >= ws.size() and dead_q and out.is_empty():
				_go("won")
				out.append({ "ev": "won" })
				return out
			if t >= float(kind_row.get("time_max", 20.0)):
				why = "fled"
				_go("failed")
				out.append({ "ev": "failed", "why": why })
				return out
		"keep":
			if int(ctx.get("lost", 0)) > int(kind_row.get("items", 3)) - int(kind_row.get("keep_min", 2)):
				why = "carried"
				_go("failed")
				out.append({ "ev": "failed", "why": why })
				return out
			if next_wave >= ws.size() and int(ctx.get("alive", 0)) == 0 and out.is_empty():
				_go("won")
				out.append({ "ev": "won" })
				return out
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

## Location id (locations.json key: 1 swamp, 2 forest, 3 frost, 4 bridge,
## 5 koschei) played at route position `tier` on the active route
## (RunRoute.key; locations 2 and 3 swap places on a chosen route). Pure given
## RunRoute.active.
static func location_id(tier: int) -> int:
	var k := RunRoute.key(tier)
	return int(k) if k.is_valid_int() else tier

## The land (locations.json "land") of location id `lid`; "" when unknown.
static func land_of(lid: int) -> String:
	return String((Tune.table("locations").get(str(lid), {}) as Dictionary).get("land", ""))

## The location id (locations.json key) whose home land is `land`; 0 when
## unknown. Used to index per-location tables such as generic_weight.
static func land_id(land: String) -> int:
	for k: String in Tune.table("locations").keys():
		var row: Variant = Tune.table("locations")[k]
		if row is Dictionary and String((row as Dictionary).get("land", "")) == land and k.is_valid_int():
			return int(k)
	return 0

## Encounters of the table (`enc` = encounters.json) open for `tier` at stage
## role `stage` (zaslon / elite) in the location of land `land` ("" = the
## land of `tier` on the linear route). A row's `loc` lists location lands
## (locations.json "land": swamp, forest, frost, bridge, koschei; LD-4: the
## route moves a land between tiers); a number in it is still read as a tier
## for old rows. Rows with loc [] are generic: in a land whose
## per_tier.generic_weight entry (indexed by the land's home location id) is
## > 0 they come with that weight instead of their own (LD-6: local encounters
## show more often in Л4/Л5). Pure; rows are copied when reweighted.
## `lid` = land_id(land) when the caller already knows it (the level builder on a
## worker thread passes it, so it never reads Tune there); -1 looks it up.
static func candidates(enc: Dictionary, tier: int, stage: String, land: String = "", lid: int = -1) -> Array:
	var out: Array = []
	var ld := land if land != "" else land_of(tier)
	if lid < 0:
		lid = land_id(ld)
	var gw: Array = (enc.get("per_tier", {}) as Dictionary).get("generic_weight", [])
	var g := float(gw[clampi(lid - 1, 0, gw.size() - 1)]) if not gw.is_empty() else 0.0
	for row: Dictionary in enc.get("list", []):
		if int(row.get("tier_min", 1)) > tier:
			continue
		var locs: Array = row.get("loc", [])
		if not loc_ok(locs, tier, ld):
			continue
		if (row.get("stages", []) as Array).has(stage):
			if locs.is_empty() and g > 0.0:
				var r2 := row.duplicate()
				r2["weight"] = g
				out.append(r2)
			else:
				out.append(row)
	return out

## `enc` with per_tier.trail_chance cut for a save of `runs` finished runs
## (GD-08): the first location's trails hold encounters only from
## per_tier.trail_l1_runs runs on. Returns `enc` itself when nothing changes,
## else a copy. Pure.
static func for_runs(enc: Dictionary, runs: int) -> Dictionary:
	var pt: Dictionary = enc.get("per_tier", {})
	var ch: Array = pt.get("trail_chance", [])
	if ch.is_empty() or runs >= int(pt.get("trail_l1_runs", 0)) or float(ch[0]) == 0.0:
		return enc
	var o := enc.duplicate()
	var pt2 := pt.duplicate()
	var ch2 := ch.duplicate()
	ch2[0] = 0.0
	pt2["trail_chance"] = ch2
	o["per_tier"] = pt2
	return o

## Guard (клад) item carry step: `progress` s an enemy has stood at an item
## grows by `dt` while `near` > 0 enemies are within grab_r, and falls back
## at the same rate otherwise; returns the new progress (>= grab_t = carried
## off). Pure.
static func carry_step(progress: float, near: int, dt: float) -> float:
	return progress + dt if near > 0 else maxf(0.0, progress - dt)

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
## recipes; "fodder": fodder and flyers; "flyer": flyers), without spot kinds. Pure.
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
			"flyer":
				ok = role == "flyer"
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
	var max_n := mini(int(tune.get("encounter_wave_max", 6)), int(wave.get("max", 99)))
	var only: Array[String] = []
	for id: Variant in wave.get("kinds", []):
		if intro.has(String(id)) and int(intro[String(id)]) <= k and table.has(String(id)):
			only.append(String(id))
	if not only.is_empty():
		pool = "only"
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
		var ids := only if pool == "only" else pool_kinds(pool, k, intro, table, rc)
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
