## Приметы (redesign plan /mnt/project-files/last-lumen/redesign-9/redesign-plan.md
## У-8): one location modifier per run, rolled from the level seed, read by the
## level features (mutators, the ward's Навь, enemy hp, the biome event, secrets).
## Data: assets/data/omens.json. Pure static rules, no nodes.
class_name Omens
extends RefCounted

const TABLE: String = "omens"

## The omen row of location `tier` for level seed `lseed` ({} = a quiet day):
## none_chance first, then a weighted pick among the omens whose tiers hold
## `tier`. Same seed and tier, same omen.
static func pick(tbl: Dictionary, lseed: int, tier: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = lseed * 6151 + tier * 389 + 3
	if rng.randf() < float(tbl.get("none_chance", 0.0)):
		return {}
	var rows: Array = []
	var total := 0.0
	for o: Dictionary in tbl.get("omens", []):
		if in_tier(o, tier) and float(o.get("weight", 1.0)) > 0.0:
			rows.append(o)
			total += float(o.get("weight", 1.0))
	if rows.is_empty():
		return {}
	var r := rng.randf() * total
	for o: Dictionary in rows:
		r -= float(o.get("weight", 1.0))
		if r < 0.0:
			return o
	return rows[-1]

## True when omen `o` may come in location `tier` (JSON numbers are floats).
static func in_tier(o: Dictionary, tier: int) -> bool:
	for t: Variant in o.get("tiers", [1, 2, 3, 4, 5]):
		if int(t) == tier:
			return true
	return false

## Weight multiplier the omen gives mutator `id` (1 without one).
static func mut_w(omen: Dictionary, id: String) -> float:
	return float((omen.get("mut_w", {}) as Dictionary).get(id, 1.0))

## A numeric effect of the omen (`def` when it has none).
static func num(omen: Dictionary, key: String, def: float) -> float:
	return float(omen.get(key, def))

## True when the omen sets flag `key` (hint_all, cursed_force).
static func flag(omen: Dictionary, key: String) -> bool:
	return bool(omen.get(key, false))

## Banner text of the omen: «Примета: <name>» and its line; "" on a quiet day.
static func banner(omen: Dictionary) -> String:
	if omen.is_empty():
		return ""
	return Loc.t("Примета: %s\n%s") % [Loc.t(String(omen.get("name", ""))), Loc.t(String(omen.get("line", "")))]
