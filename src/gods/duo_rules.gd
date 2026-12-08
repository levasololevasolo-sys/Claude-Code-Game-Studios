## Pure rules of the six behaviour duos (ТЗ SD-01): Буря, Чёрная молния,
## Красное солнышко, Купальская ночь, Белбог и Чернобог, Тьма и Навь. Each one
## changes the shape of an effect instead of a number. The node code that runs
## them lives in Enemy (slam, discharge, steam, gloom burst), GodPowers (disk
## ricochet) and KupalaFire; the decisions are here so they are unit-testable.
## `duos` is the RunBuild.ctx "duos" dictionary {duo id: runes.json row}.
class_name DuoRules
extends RefCounted

## Буря: jumps of the discharge a slammed enemy (wall or «кегли») lets out, or
## -1 when there is none (no duo, or fewer than min_shock charges on it).
static func storm_slam_jumps(duos: Dictionary, shock: int) -> int:
	var row: Dictionary = duos.get("duo_storm", {})
	if row.is_empty() or shock < int(row.get("min_shock", 1)):
		return -1
	return int(row.get("jumps", 1))

## Чёрная молния: jumps of the corpse bolt of an enemy killed by a bolt, or -1.
## `was_cursed` = cursed before the bolt, `remaining` = jumps of the bolt still
## to go after it, `depth` = corpse bolts this bolt already descends from.
static func corpse_bolt_jumps(duos: Dictionary, was_cursed: bool, killed: bool, depth: int, remaining: int) -> int:
	var row: Dictionary = duos.get("duo_black", {})
	if row.is_empty() or not was_cursed or not killed or depth >= int(row.get("corpse_depth", 1)):
		return -1
	return maxi(remaining, 0) + 1

## Чёрная молния: damage factor of a corpse bolt (corpse_k).
static func corpse_k(duos: Dictionary) -> float:
	return float((duos.get("duo_black", {}) as Dictionary).get("corpse_k", 0.6))

## Красное солнышко: ricochets of a disk that hit an enemy blind BEFORE the hit
## (0 without the duo).
static func dawn_bounces(duos: Dictionary, target_blind: bool) -> int:
	var row: Dictionary = duos.get("duo_dawn", {})
	if row.is_empty() or not target_blind:
		return 0
	return int(row.get("bounce", 2))

## Красное солнышко: indices of `points` the ricochets go to, in order: each
## one to the nearest not yet struck point within bounce_r of the last.
static func dawn_chain(duos: Dictionary, target_blind: bool, from: Vector2, points: Array[Vector2]) -> Array[int]:
	var n := dawn_bounces(duos, target_blind)
	if n <= 0:
		return []
	return StatusSet.chain(from, points, n, float((duos["duo_dawn"] as Dictionary).get("bounce_r", 260.0)))

## Купальская ночь: does a steam leave a Kupala bonfire (hero below `below` of max hp).
static func night_fire(duos: Dictionary, hp: float, max_hp: float) -> bool:
	var row: Dictionary = duos.get("duo_kupala_night", {})
	return not row.is_empty() and hp < max_hp * float(row.get("below", 0.5))

## A heal of `v` capped per room: the part of `v` that still fits under `cap`
## after `so_far` was already given this room (≥ 0).
static func capped_heal(v: float, cap: float, so_far: float) -> float:
	return clampf(v, 0.0, maxf(cap - so_far, 0.0))

## Chernobog's gloom burst on a death: a gloomed enemy, or (Белбог и Чернобог,
## blind_death_burst) a blind one, never a boss, `depth` below `max_depth`.
static func death_bursts(duos: Dictionary, gloomed: bool, blind: bool, boss: bool, depth: int, max_depth: int) -> bool:
	if boss or depth >= max_depth:
		return false
	if gloomed:
		return true
	return blind and bool((duos.get("duo_white_black", {}) as Dictionary).get("blind_death_burst", false))

## Белбог и Чернобог: blind seconds a gloom burst puts on each enemy it hits (0 = none).
static func burst_blind(duos: Dictionary, blind_time: float) -> float:
	return blind_time * float((duos.get("duo_white_black", {}) as Dictionary).get("burst_blind", 0.0))

## Тьма и Навь: horizontal impulse (px/s) pulling an enemy at `x` toward the
## burst centre `cx` (0 without the duo or right at the centre).
static func pull_kb(duos: Dictionary, cx: float, x: float) -> float:
	var row: Dictionary = duos.get("duo_dark_navi", {})
	if row.is_empty() or is_equal_approx(cx, x):
		return 0.0
	return signf(cx - x) * float(row.get("pull", 260.0))

## Тьма и Навь: gloom seconds a burst puts on an enemy that was cursed before
## it (0 = none), so the chain of bursts goes on through the cursed.
static func gloom_on_cursed(duos: Dictionary, was_cursed: bool, gloom_time: float) -> float:
	var row: Dictionary = duos.get("duo_dark_navi", {})
	if row.is_empty() or not was_cursed:
		return 0.0
	return gloom_time * float(row.get("gloom_on_cursed", 1.0))
