## Crit by condition (overhaul plan Б-3): every weapon body crits when one
## situation holds, so each weapon asks for its own play. weapon_bodies.json
## "crit": {"when": <predicate>, "mult": m}; a weapons.json row may override it.
## Predicates (ctx keys from the hero's strike):
## windup   — the enemy is winding up an attack;
## behind   — the hero strikes the enemy's back;
## after_dash — within window s of the hero's dash;
## stunned  — the enemy is stunned or rooted;
## airborne — the enemy is in the air;
## low_hp   — the enemy is below below (0.3) of its max hp;
## broken   — the enemy is under Надлом;
## hero_air — the hero strikes from the air;
## frozen   — the enemy is held fast (roots, ice, a trap: StatusSet.rooted());
## wall     — within window (0.8) s after the enemy hit a wall (Enemy.since_wall).
class_name CritRules
extends RefCounted

const WHENS: Array[String] = ["windup", "behind", "after_dash", "stunned", "airborne", "low_hp", "broken", "hero_air", "frozen", "wall"]

## True when `crit` (the body's crit row) holds for `ctx`. Pure.
static func holds(crit: Dictionary, ctx: Dictionary) -> bool:
	match String(crit.get("when", "")):
		"windup":
			return bool(ctx.get("winding", false))
		"behind":
			return bool(ctx.get("behind", false))
		"after_dash":
			return float(ctx.get("since_dash", 99.0)) <= float(crit.get("window", 0.4))
		"stunned":
			return bool(ctx.get("stunned", false))
		"airborne":
			return bool(ctx.get("airborne", false))
		"low_hp":
			return float(ctx.get("hp_k", 1.0)) < float(crit.get("below", 0.3))
		"broken":
			return bool(ctx.get("broken", false))
		"hero_air":
			return bool(ctx.get("hero_air", false))
		"frozen":
			return bool(ctx.get("frozen", false))
		"wall":
			return float(ctx.get("since_wall", 99.0)) <= float(crit.get("window", 0.8))
	return false

## Damage multiplier: crit.mult when it holds, else 1. Pure.
static func mult(crit: Dictionary, ctx: Dictionary) -> float:
	return float(crit.get("mult", 1.6)) if holds(crit, ctx) else 1.0

## Weapon mechs that already pay for a crit's situation: the crit is off on
## them, so a Сулица (after_dash) does not take 1.8 x 1.6.
const MECH_SAME: Dictionary = { "after_dash": "after_dash", "juggle": "airborne", "vs_held": "stunned", "execute": "low_hp", "wall_boost": "wall" }

## The crit row a weapon with `mech` really uses: {} when the mech already
## covers the same situation. Pure.
static func effective(crit: Dictionary, mech: String) -> Dictionary:
	if MECH_SAME.get(mech, "") == String(crit.get("when", "")):
		return {}
	return crit

## True when the hero is behind an enemy at `ex` facing `eface`. Pure.
static func is_behind(hero_x: float, ex: float, eface: int) -> bool:
	return signf(hero_x - ex) == -float(eface) and absf(hero_x - ex) > 1.0

## Russian line for the predicate (weapon tooltip).
static func describe(crit: Dictionary) -> String:
	var k := "×%.1f" % float(crit.get("mult", 1.6))
	match String(crit.get("when", "")):
		"windup": return "Крит %s: враг в замахе" % k
		"behind": return "Крит %s: со спины" % k
		"after_dash": return "Крит %s: после рывка" % k
		"stunned": return "Крит %s: враг оглушён" % k
		"airborne": return "Крит %s: враг в воздухе" % k
		"low_hp": return "Крит %s: враг ниже %d%%" % [k, int(float(crit.get("below", 0.3)) * 100.0)]
		"broken": return "Крит %s: надлом" % k
		"hero_air": return "Крит %s: в прыжке" % k
		"frozen": return "Крит %s: враг скован" % k
		"wall": return "Крит %s: после удара о стену" % k
	return ""
