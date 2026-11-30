## Pure rules of the own mechanics of the location 4-5 kinds (design/gdd/bestiary.md
## §3.5, package 17 of the 2026-11-30 plan): Полкан's rear kick, Анчутка's heal
## thread, Шуликун's hook, Кладовик's debt, the Истукан that moves only unseen,
## Костник's reassembly, the ricochet arrow and the homing ember. No nodes, no
## randomness: the enemy scripts pass the numbers (enemies.json rows).
class_name BridgeKoscheiRules
extends RefCounted

## True when the hero at `hero_x` stands behind a body at `x` facing `face`
## (-1/1) and within `reach` px of it: Полкан kicks without turning. Pure.
static func behind(x: float, face: int, hero_x: float, reach: float) -> bool:
	var dx := hero_x - x
	return dx != 0.0 and int(signf(dx)) != face and absf(dx) <= reach

## True when the hero at `hero_x` stands in front of a body at `x` facing `face`
## within `reach` px. Pure.
static func in_front(x: float, face: int, hero_x: float, reach: float) -> bool:
	var dx := hero_x - x
	return (dx == 0.0 or int(signf(dx)) == face) and absf(dx) <= reach

## Index in `allies` of the one Анчутка threads: alive, hurt (hp < max), not
## another Анчутка, within `r` px of `from`; the lowest hp fraction wins, -1 =
## none. Each ally: {pos: Vector2, hp, max_hp, kind: String, dead: bool}. Pure.
static func link_pick(from: Vector2, allies: Array, r: float, self_kind: String) -> int:
	var best := -1
	var best_f := 1.0
	for i in allies.size():
		var a: Dictionary = allies[i]
		if bool(a.get("dead", false)) or String(a.get("kind", "")) == self_kind:
			continue
		var mx := float(a.get("max_hp", 0.0))
		if mx <= 0.0:
			continue
		var f := float(a.get("hp", 0.0)) / mx
		if f >= 1.0 or (a.pos as Vector2).distance_to(from) > r:
			continue
		if f < best_f:
			best_f = f
			best = i
	return best

## True when the thread from `a` to `b` is cut by the hero's body `hero` (a rect)
## standing on it, or the ally went farther than `r`. Pure.
static func link_broken(a: Vector2, b: Vector2, hero: Rect2, r: float) -> bool:
	if a.distance_to(b) > r:
		return true
	return segment_hits_rect(a, b, hero)

## True when segment a-b crosses rect `rc` (sampled every 8 px; the thread is
## thin and the hero box is wide, so sampling is exact enough). Pure.
static func segment_hits_rect(a: Vector2, b: Vector2, rc: Rect2) -> bool:
	var n := maxi(2, int(ceilf(a.distance_to(b) / 8.0)))
	for i in n + 1:
		if rc.has_point(a.lerp(b, float(i) / float(n))):
			return true
	return false

## Heal of one thread tick: `frac` of the ally's max hp, never above its max. Pure.
static func link_heal(hp: float, max_hp: float, frac: float) -> float:
	return minf(max_hp, hp + max_hp * frac) - hp

## Hook tip x after `t` s of flight from `x0` toward `face` at `speed`, never
## past `reach` px. Pure.
static func hook_tip(x0: float, face: int, t: float, speed: float, reach: float) -> float:
	return x0 + float(face) * minf(t * speed, reach)

## True when the hook tip at `tip_x` (height band `y`, ±`band`) caught the hero
## box `hero`. Pure.
static func hook_caught(tip_x: float, y: float, band: float, hero: Rect2) -> bool:
	return hero.grow_individual(4.0, band, 4.0, band).has_point(Vector2(tip_x, clampf(y, hero.position.y, hero.end.y)))

## Hero x after one pull tick: toward `to_x` by `speed`·dt, stopping `stop` px
## short of it. Pure.
static func pull_step(hero_x: float, to_x: float, speed: float, dt: float, stop: float) -> float:
	var d := to_x - hero_x
	if absf(d) <= stop:
		return hero_x
	return hero_x + signf(d) * minf(speed * dt, absf(d) - stop)

## True when the hero (at `hero_x`, facing `hero_face`) looks at a body at `x`:
## the Истукан freezes. A hero standing exactly on it counts as looking. Pure.
static func watched(x: float, hero_x: float, hero_face: int) -> bool:
	var dx := x - hero_x
	return dx == 0.0 or int(signf(dx)) == hero_face

## True when a hit finishes Костник's bone pile (no reassembly): a down strike,
## a slam, the Вспышка, a wall blow or the combo finisher. Pure.
static func pile_breaks(kind: Hit.Kind, finisher: bool, down: bool) -> bool:
	return finisher or down or kind == Hit.Kind.SLAM or kind == Hit.Kind.FLARE or kind == Hit.Kind.WALL

## True when Костник lies down as a pile instead of dying: reassemblies left
## and the killing hit was no breaker. Pure.
static func reassembles(done: int, max_n: int, breaker: bool) -> bool:
	return not breaker and done < max_n

## Hit points Костник gets up with. Pure.
static func reassemble_hp(max_hp: float, frac: float) -> float:
	return maxf(1.0, max_hp * frac)

## Velocity after a ricochet off a wall cell: `wall_x` = the move along x hit
## the wall (flip x), else the floor or ceiling (flip y). Pure.
static func ricochet(v: Vector2, wall_x: bool) -> Vector2:
	return Vector2(-v.x, v.y) if wall_x else Vector2(v.x, -v.y)

## Path of a ricochet arrow for the aim line: points from `from` along `v`,
## bouncing `bounces` times off `blocked` (Callable(Vector2) -> bool), at most
## `length` px, sampled every `step` px. The first point is `from`. Pure when
## `blocked` is.
static func ricochet_path(from: Vector2, v: Vector2, bounces: int, length: float, step: float, blocked: Callable) -> PackedVector2Array:
	var out := PackedVector2Array([from])
	if v.length_squared() <= 0.0:
		return out
	var dir := v.normalized()
	var p := from
	var left := bounces
	var run := 0.0
	while run < length:
		var q := p + dir * step
		if bool(blocked.call(q)):
			if left <= 0:
				out.append(q)
				return out
			left -= 1
			dir = ricochet(dir, bool(blocked.call(Vector2(q.x, p.y))))
			out.append(p)
			continue
		p = q
		run += step
	out.append(p)
	return out

## New heading of a homing ember: `v` turned toward `to` (from `at`) by at most
## `turn` rad/s · dt, same speed. Pure.
static func home(v: Vector2, at: Vector2, to: Vector2, turn: float, dt: float) -> Vector2:
	if v.length_squared() <= 0.0 or at == to:
		return v
	var want := (to - at).angle()
	var a := rotate_toward(v.angle(), want, turn * dt)
	return Vector2.from_angle(a) * v.length()

## Embers a Вран steals from `bank`: `frac` of it, between `lo` and `hi`, never
## more than the bank. Pure.
static func steal_amount(bank: int, frac: float, lo: int, hi: int) -> int:
	if bank <= 0:
		return 0
	return mini(bank, clampi(roundi(float(bank) * frac), lo, hi))

## Embers a dead Вран gives back: what it carried × `bonus` (1.5 = +50%). Pure.
static func steal_return(carried: int, bonus: float) -> int:
	return roundi(float(carried) * bonus) if carried > 0 else 0
