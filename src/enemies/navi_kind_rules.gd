## Pure rule helpers of the six Navi kinds' own behaviours (design/gdd/navi-turns.md
## §3.3 rows charge_leap, behind_hop, fan_needles, double_call, swoop_spit,
## shield_wall). The base scripts (crawler, wolf, snezhnitsa, ringer, bat, sentry)
## call these from their flag-gated branches; all numbers come from
## assets/data/navi.json "behaviours" through Navi.behaviour(id). Pure (tested).
class_name NaviKindRules
extends RefCounted

## True when a charge of a Багник ends in a leap: `roll` in [0, 1) below the
## behaviour's chance.
static func charge_leaps(roll: float, chance: float) -> bool:
	return roll < chance

## Landing x of the hop over the hero: `dx` px past the hero on the far side from
## `from_x`, kept `margin` px inside a room of width `room_w` (0 = no walls); in
## a corner it lands on the near side instead.
static func over_x(from_x: float, hero_x: float, dx: float, room_w: float, margin: float) -> float:
	var side := 1.0 if from_x <= hero_x else -1.0
	var x := hero_x + side * dx
	if room_w > 0.0:
		if x < margin or x > room_w - margin:
			x = hero_x - side * dx
		x = clampf(x, margin, maxf(margin, room_w - margin))
	return x

## Horizontal speed that carries a jump of upward speed `up` (px/s) under
## `gravity` (px/s²) over `dist` px, landing at the take-off height.
static func hop_vx(dist: float, up: float, gravity: float) -> float:
	var air := 2.0 * up / maxf(gravity, 0.001)
	return dist / maxf(air, 0.001)

## Angles of a fan of `n` shots around `base` (rad), `spread` rad apart.
static func fan_angles(base: float, n: int, spread: float) -> Array[float]:
	var out: Array[float] = []
	for i in n:
		out.append(base + (float(i) - float(n - 1) / 2.0) * spread)
	return out

## Indices of the «stop-needles» in a fan of `n`: `stops` of them from the
## middle outward (the middle one first).
static func stop_indices(n: int, stops: int) -> Array[int]:
	var out: Array[int] = []
	var mid := (n - 1) / 2
	var step := 0
	while out.size() < mini(stops, n):
		var i := mid + (step + 1) / 2 * (1 if step % 2 == 1 else -1)
		if i >= 0 and i < n and not out.has(i):
			out.append(i)
		step += 1
	return out

## Seconds a stop-needle flies before it hangs: `at` (0..1) of the way to a
## target `dist` px away at `speed` px/s.
static func stop_delay(dist: float, speed: float, at: float) -> float:
	return dist * clampf(at, 0.0, 1.0) / maxf(speed, 0.001)

## The second exit of Блуд (double_call): `side` "front" = between the ringer's
## first exit `first_x` and the hero, on the hero's other side, `dx` px off;
## anything else = the same side again. Kept `margin` inside `room_w` (0 = none).
static func second_x(first_x: float, hero_x: float, dx: float, side: String, room_w: float, margin: float) -> float:
	var behind := 1.0 if first_x >= hero_x else -1.0
	var x := hero_x - behind * dx if side == "front" else hero_x + behind * dx
	if room_w > 0.0:
		x = clampf(x, margin, maxf(margin, room_w - margin))
	return x

## True when the echo mark of the second exit shows: `left` s before it.
static func echo_shows(left: float, mark_time: float) -> bool:
	return left <= mark_time

## True when a swooping Вештица is low enough to spit: within `dy` px of the floor.
static func at_swoop_bottom(y: float, floor_y: float, dy: float) -> bool:
	return y >= floor_y - dy

## What a Знаменосец at `at` does to an ally at `ally`: "wall" (a shield-bearer
## within link_r walks with it), "haste" (anyone else within haste_r), or "".
static func banner_effect(at: Vector2, ally: Vector2, shield: bool, link_r: float, haste_r: float) -> String:
	var d := at.distance_to(ally)
	if shield and d <= link_r:
		return "wall"
	if d <= haste_r:
		return "haste"
	return ""
