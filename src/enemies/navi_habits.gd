## Pure decision maths of the Витки Нави habits of the existing enemy kinds
## (design/gdd/navi-turns.md §3.3, F6; numbers: assets/data/navi.json
## "behaviours"). No nodes, no randomness: the caller passes the roll. The
## enemy scripts gate every branch with Navi.has(kind, id), so at виток 0 none
## of these is ever called.
class_name NaviHabits
extends RefCounted

## Wind-up time under a speed-up `mult` with the readability floor: never below
## `floor_t`, and a wind-up already shorter than the floor is left as it is
## (the floor never makes an attack slower). Pure.
static func floored_wind(base: float, mult: float, floor_t: float) -> float:
	return maxf(minf(base, floor_t), base * mult)

# ---------------- feint (виток 1) ----------------

## True when a wind-up becomes a feint: `roll` in [0, 1) under `chance` and the
## own feint cooldown `cd_left` run out. Pure.
static func feint_rolls(roll: float, chance: float, cd_left: float) -> bool:
	return cd_left <= 0.0 and roll < chance

## The feint plan for a wind-up of `wind` s (p = navi.json feint row): the
## false wind-up runs to stop_at of it, holds `pause` s, then a new wind-up of
## `rewind` s (never under min_windup) leads to the real blow.
## Returns {total, flash_at: [t left at flash 1, t left at flash 2]}: the club
## flashes when the false wind-up stops and when the new one begins. Pure.
static func feint_plan(wind: float, p: Dictionary) -> Dictionary:
	var re := maxf(float(p.get("rewind", 0.45)), float(p.get("min_windup", 0.0)))
	var pause := float(p.get("pause", 0.25))
	var first := wind * float(p.get("stop_at", 0.5))
	return { "total": first + pause + re, "flash_at": [pause + re, re] }

## Parry stun `s` of the real blow after a feint (balance pass 4): times
## parry_stun_mult of the feint row when `feinted`, else `s`. Pure.
static func feint_parry_stun(s: float, feinted: bool, p: Dictionary) -> float:
	return s * float(p.get("parry_stun_mult", 1.0)) if feinted else s

# ---------------- chain_leap (виток 2) ----------------

## Extra delays of a leap chain of `n` imps, `gap` s apart: [0, gap, 2·gap...].
static func chain_delays(n: int, gap: float) -> Array[float]:
	var out: Array[float] = []
	for i in maxi(n, 0):
		out.append(gap * i)
	return out

## Indices of `xs` (other imps' x) that join a chain led from `x0`: within
## `r` px, nearest first, at most `max_chain - 1` of them (the leader is one).
static func chain_pick(x0: float, xs: Array[float], r: float, max_chain: int) -> Array[int]:
	var idx: Array[int] = []
	for i in xs.size():
		if absf(xs[i] - x0) <= r:
			idx.append(i)
	idx.sort_custom(func(a: int, b: int) -> bool: return absf(xs[a] - x0) < absf(xs[b] - x0))
	return idx.slice(0, maxi(max_chain - 1, 0))

# ---------------- flank (виток 2) ----------------

## Sides (-1 left / 1 right of the hero) for a pair at `ax`, `bx` around a hero
## at `hx`: each keeps the side it stands on; when both stand on one side the
## nearer keeps it and the other goes round. Returns Vector2i(side_a, side_b).
static func flank_sides(ax: float, bx: float, hx: float) -> Vector2i:
	var sa := 1 if ax >= hx else -1
	var sb := 1 if bx >= hx else -1
	if sa != sb:
		return Vector2i(sa, sb)
	if absf(ax - hx) <= absf(bx - hx):
		return Vector2i(sa, -sa)
	return Vector2i(-sb, sb)

## The x a flanker runs to: `side_dx` px on `side` of the hero, kept inside
## [lo, hi] (the room or the floor span). Pure.
static func flank_x(hx: float, side: int, side_dx: float, lo: float, hi: float) -> float:
	return clampf(hx + side * side_dx, lo, maxf(lo, hi))

# ---------------- lead_aim (виток 4, F6) ----------------

## F6: the point a shooter aims at. With `use_lead` it is the hero's point `p`
## plus his velocity `v` × `lead` s, the offset no longer than `max_px`;
## otherwise `p` itself (the mix of led and straight shots). Pure.
static func lead_point(p: Vector2, v: Vector2, lead: float, max_px: float, use_lead: bool) -> Vector2:
	if not use_lead:
		return p
	return p + (v * lead).limit_length(max_px)

# ---------------- dodge (виток 10) ----------------

## True when a hop of `hop_dx` px from `x` in `dir` stays inside [lo, hi]
## (no dodge into a wall or off its floor: no_when_cornered). Pure.
static func dodge_room(x: float, dir: int, hop_dx: float, lo: float, hi: float) -> bool:
	var to := x + dir * hop_dx
	return to >= lo and to <= hi

## True when a hero swing at `hero_x` (facing `hero_face`) is answered by a
## dodge of an enemy at `x`: the hero faces it within `reach` px, the enemy is
## not winding up and not on cooldown, and `roll` < `chance`. Pure.
static func dodge_wants(x: float, hero_x: float, hero_face: int, reach: float, winding: bool, cd_left: float, roll: float, chance: float) -> bool:
	if winding or cd_left > 0.0 or absf(x - hero_x) > reach:
		return false
	var side := 1 if x >= hero_x else -1
	return side == hero_face and roll < chance

# ---------------- last_rage (виток 13) ----------------

## True when the rage starts: this enemy is the only one left alive (`alive`
## counts it) of a group that once held at least `min_n`. Pure.
## Damage multiplier on an enemy `open_left` s into its opening after a
## dodge hop (balance pass 4): open_mult of the dodge row while it lasts. Pure.
static func open_mult(open_left: float, p: Dictionary) -> float:
	return float(p.get("open_mult", 1.0)) if open_left > 0.0 else 1.0

static func rage_due(alive: int, peak: int, min_n: int) -> bool:
	return alive == 1 and peak >= min_n
