## Бюджет угрозы на комнату (redesign plan БЛ-1): every fighting room gets a
## threat budget B(l,k) = B0 · L^(l−1) · (1 + ρ(k−1)) · N(r), capped so it never
## jumps more than σ over the room before. The room's packs are cut to fit it;
## traps in the room spend part of it. Enemies and traps carry a `threat`
## (assets/data/threat.json). Pure: World asks fit() with the pack's kinds.
class_name ThreatBudget
extends RefCounted

const TABLE: String = "threat"
const DEFAULTS: Dictionary = {
	"B0": 7.0, "L": 1.35, "rho": 0.08, "sigma": 1.25,
	"novice_start": 0.6, "novice_runs": 4, "min_pack": 1, "trap_floor": 0.5,
	"elite_mult": 1.75, "default_enemy": 1.0, "enemy": {}, "trap": {},
}

## threat.json over the defaults (`t` = a table instead of the file, tests).
## rooms_per_loc has one source (LD-7): tuning.json "rooms_per_loc", unless `t`
## gives its own.
static func config(t: Dictionary = {}) -> Dictionary:
	var c := DEFAULTS.duplicate(true)
	c.merge(t if not t.is_empty() else Tune.table(TABLE), true)
	if not c.has("rooms_per_loc"):
		c["rooms_per_loc"] = int(Tune.data.get("rooms_per_loc", 1))
	return c

## Lair-boss hp multiplier for a novice (balance pass 4): novice_boss in the
## first run (runs = 0) on locations 1..novice_boss_tiers, 1.0 from
## novice_runs on, linear between; 1.0 elsewhere or with runs < 0 (unknown).
## Pure.
static func novice_boss(runs: int, tier: int, c: Dictionary) -> float:
	if tier > int(c.get("novice_boss_tiers", 0)) or runs < 0:
		return 1.0
	var n := maxi(1, int(c.get("novice_runs", 4)))
	return lerpf(float(c.get("novice_boss", 1.0)), 1.0, clampf(float(runs) / float(n), 0.0, 1.0))

## Novice multiplier N(r): novice_start with r = 0 finished runs, 1.0 from
## r = novice_runs (the fifth run), linear between. Pure.
static func novice(runs: int, c: Dictionary) -> float:
	var n := maxi(1, int(c.novice_runs))
	return lerpf(float(c.novice_start), 1.0, clampf(float(runs) / float(n), 0.0, 1.0))

## The formula without the jump cap (N = 1). Pure.
static func raw(l: int, k: int, c: Dictionary) -> float:
	return float(c.B0) * pow(float(c.L), float(maxi(1, l) - 1)) * (1.0 + float(c.rho) * float(maxi(1, k) - 1))

## B(l, k) for `runs` finished runs, the σ cap applied along the run's rooms
## (room 1 of a location follows room rooms_per_loc of the one before). Pure.
## Example: budget(1, 1, 0, c) = 7 · 0.6 = 4.2 with the shipped table.
static func budget(l: int, k: int, runs: int, c: Dictionary) -> float:
	var per := maxi(1, int(c.rooms_per_loc))
	var prev := -1.0
	var b := 0.0
	for li in range(1, maxi(1, l) + 1):
		var last := maxi(1, k) if li == maxi(1, l) else per
		for ki in range(1, last + 1):
			b = raw(li, ki, c)
			if prev > 0.0:
				b = minf(b, prev * float(c.sigma))
			prev = b
	return b * novice(runs, c)

## Threat of an enemy kind (`table` = enemies.json rows; a reskin falls back to
## its base's value). Elites ×elite_mult. Pure.
static func enemy_threat(kind: String, elite: bool, table: Dictionary, c: Dictionary) -> float:
	var ev: Dictionary = c.enemy
	var v := float(c.default_enemy)
	if ev.has(kind):
		v = float(ev[kind])
	else:
		var base := String((table.get(kind, {}) as Dictionary).get("base", ""))
		if ev.has(base):
			v = float(ev[base])
	return v * (float(c.elite_mult) if elite else 1.0)

## Threat of the traps of a room (kinds). Pure.
static func traps_threat(kinds: Array, c: Dictionary) -> float:
	var s := 0.0
	for k: Variant in kinds:
		s += float((c.trap as Dictionary).get(String(k), 0.0))
	return s

## What a room may still spend on packs after its traps: never under
## trap_floor of the budget. Pure.
static func after_traps(b: float, trap_threat: float, c: Dictionary) -> float:
	return maxf(b - trap_threat, b * float(c.trap_floor))

## How many of a pack's members (in spawn order) fit in `left` of the room's
## budget. `first` = the room's first pack, which keeps at least min_pack.
## Returns {n, spent}. Pure.
static func fit(kinds: Array, elites: Array, left: float, first: bool, table: Dictionary, c: Dictionary) -> Dictionary:
	var spent := 0.0
	var n := 0
	for j in kinds.size():
		var th := enemy_threat(String(kinds[j]), elites.has(j), table, c)
		if spent + th > left + 0.0001 and not (first and n < int(c.min_pack)):
			break
		spent += th
		n += 1
	return { "n": n, "spent": spent }
