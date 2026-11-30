## Ordinary chest grades and their gifts (design/gdd/loot-and-chests.md, data
## assets/data/loot.json). Pure: the tables and the random numbers are
## parameters. A grade only reshapes how the chest's embers and resource are
## dealt: norm_mult keeps the mean over grades at exactly 1.0 for every tier, so
## the economy (tuning chest_embers / chest_res, BalanceModel.location_income)
## is unchanged.
class_name ChestLoot
extends RefCounted

const PLAIN: String = "plain"
const STURDY: String = "sturdy"
const ORNATE: String = "ornate"

## Grade weights {plain, sturdy, ornate} at location `tier` (1-5) and Навь виток
## `navi` (0 = none): navi_shift × navi (≤ navi_cap) moves from plain to ornate.
static func weights(tier: int, navi: int, g: Dictionary) -> Dictionary:
	var by: Dictionary = g.get("w_by_tier", {})
	var key := str(clampi(tier, 1, 5))
	var w: Dictionary = (by.get(key, { PLAIN: 1, STURDY: 0, ORNATE: 0 }) as Dictionary).duplicate()
	var sh := minf(float(g.get("navi_shift", 0)) * maxi(navi, 0), float(g.get("navi_cap", 0)))
	sh = minf(sh, float(w.get(PLAIN, 0)))
	w[PLAIN] = float(w.get(PLAIN, 0)) - sh
	w[ORNATE] = float(w.get(ORNATE, 0)) + sh
	return w

## The grade for random `u` (0..1) at `tier` / `navi`.
static func roll_grade(u: float, tier: int, navi: int, g: Dictionary) -> String:
	var w := weights(tier, navi, g)
	var tot := 0.0
	for k: String in w:
		tot += float(w[k])
	var x := u * tot
	for k: String in [PLAIN, STURDY, ORNATE]:
		x -= float(w.get(k, 0))
		if x < 0.0:
			return k
	return PLAIN

## Multiplier of the chest's embers and resource for `grade`, scaled so the
## weighted mean over grades at this tier / виток is exactly 1.0.
static func norm_mult(grade: String, tier: int, navi: int, g: Dictionary) -> float:
	var w := weights(tier, navi, g)
	var m: Dictionary = g.get("mult", {})
	var tot := 0.0
	var ev := 0.0
	for k: String in w:
		tot += float(w[k])
		ev += float(w[k]) * float(m.get(k, 1.0))
	if ev <= 0.0 or tot <= 0.0:
		return 1.0
	return float(m.get(grade, 1.0)) / (ev / tot)

## A stable 0..1 number for a chest from the run seed and its spot, so the
## grade shows before opening without drawing from any game random stream.
static func spot_u(run_seed: int, at: Vector2) -> float:
	var h := hash([run_seed, roundi(at.x), roundi(at.y), "chest_grade"])
	return float(posmod(h, 100000)) / 100000.0

## In-run gifts of a chest kind (`grade`, or "cache" / "vault") for the random
## numbers `us` (one per extra, in the order light, heal, heart). Returns
## {light: amount, heal: amount, heart: n}, only the ones that fell.
static func extras(kind: String, us: Array, ex: Dictionary) -> Dictionary:
	var out := {}
	var i := 0
	for id: String in ["light", "heal", "heart"]:
		var row: Dictionary = ex.get(id, {})
		var ch := float((row.get("chance", {}) as Dictionary).get(kind, 0.0))
		var u := float(us[i]) if i < us.size() else 1.0
		i += 1
		if ch > 0.0 and u < ch:
			out[id] = row.get("amount", 1)
	return out

## Embers / resource count of a chest: `base` × the grade multiplier, rounded
## by random `u` (the fraction is the chance of +1) so the mean stays exact.
static func scaled(base: float, mult: float, u: float) -> int:
	var x := maxf(0.0, base * mult)
	var n := floori(x)
	return n + (1 if u < x - n else 0)
