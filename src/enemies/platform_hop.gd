## Platform chase of an ordinary walker (design/gdd/enemy-platform-chase.md).
## Without it a walker never leaves the floor span it spawned on (LevelRoom.fit_enemy),
## so a pack on a ledge just stood there while the hero fought below.
##
## With the hero awake-near and on another floor, the walker:
##   1. walks to the take-off point of its own span (state "edge"),
##   2. crouches for tell_s (the read: squash + dust + chevrons, state "tell"),
##   3. flies a fixed arc to the chosen floor (state "air"; not physics, so it
##      always lands where the path was checked),
##   4. lands (squash, state "land"), takes the new floor and span, cools down.
## Modes per kind (enemy_chase.json): full / drop (heavy: only down) / ranged
## (closes in only when the hero is past ranged_engage) / none.
## The pick is pure over a LevelRoom grid (pick(), tested); the enemy only
## calls tick() and reads busy()/squash().
class_name PlatformHop
extends RefCounted

const TABLE: String = "enemy_chase"

## "" (free) | "edge" | "tell" | "air" | "land".
var phase: String = ""
## Seconds in the current phase.
var t: float = 0.0
## Cooldown before the next pick.
var cd: float = 0.0
## Seconds the hero has stood on another floor (hero_settle_s gate: a hero
## mid-jump over the walker does not make it leap).
var away_t: float = 0.0
var takeoff: Vector2 = Vector2.ZERO
var land: Vector2 = Vector2.ZERO
var air_s: float = 0.0
var apex: float = 0.0
## "drop" | "jump" of the current hop.
var kind: String = ""
## The mode of this enemy (resolved once).
var mode: String = ""

## The chase table, or {} when the file is missing.
static func cfg() -> Dictionary:
	return Tune.table(TABLE)

## The chase numbers of a mini-boss: the table with its "boss" block laid over
## (bigger reach, longer tell, slower re-pick, room-wide range). Pure on `c`.
static func boss_cfg_of(c: Dictionary) -> Dictionary:
	var out := c.duplicate()
	var b: Dictionary = c.get("boss", {})
	for k: Variant in b:
		out[k] = b[k]
	return out

## The chase numbers of a mini-boss from the shipped table.
static func boss_cfg() -> Dictionary:
	return boss_cfg_of(cfg())

## Mode of a mini-boss (Хозяин места) `id`: none when the table or its "boss"
## block is off, else the block's per-id entry in "kinds", else its "mode". Pure.
static func boss_mode_of(id: String, bc: Dictionary) -> String:
	if not bool(bc.get("enabled", false)) or not bool(bc.get("boss_enabled", false)):
		return "none"
	var per: Dictionary = bc.get("boss_kinds", {})
	if per.has(id):
		return String(per[id])
	return String(bc.get("mode", "full"))

## True when a body `bw` wide and `bh` tall fits standing with its feet at
## `to` on floor `sp` (LevelRoom.span_at): the floor is at least
## min_floor_k x bw long and every column under the body has room above it.
## Without min_floor_k (ordinary walkers) only the centre column counts. Pure over `lr`.
static func fits(lr: LevelRoom, to: Vector2, sp: Dictionary, bw: float, bh: float, c: Dictionary) -> bool:
	var fy := roundi(to.y / lr.cell)
	if not c.has("min_floor_k"):
		return standable(lr, lr.cell_of(to - Vector2(0, 4)).x, fy, bh)
	if float(sp.x1) - float(sp.x0) < bw * float(c.min_floor_k):
		return false
	var c0 := lr.cell_of(Vector2(to.x - bw * 0.5 + 2.0, to.y - 4.0)).x
	var c1 := lr.cell_of(Vector2(to.x + bw * 0.5 - 2.0, to.y - 4.0)).x
	for cx in range(c0, c1 + 1):
		if not standable(lr, cx, fy, bh):
			return false
	return true

## Mode of an enemy kind: the kinds map first (kind, then its base), else
## none for flyers and bosses, drop at weight >= heavy_weight, ranged for a
## shooter or support kind (role / pack_role in ranged_roles, or fire_range /
## keep_dx in its row), else full. Pure.
static func mode_of(kind_id: String, base_id: String, row: Dictionary, is_flyer: bool, is_boss: bool, wt: float, c: Dictionary) -> String:
	if not bool(c.get("enabled", false)) or is_flyer or is_boss:
		return "none"
	var kinds: Dictionary = c.get("kinds", {})
	if kinds.has(kind_id):
		return String(kinds[kind_id])
	if kinds.has(base_id):
		return String(kinds[base_id])
	if wt >= float(c.get("heavy_weight", 1.8)):
		return "drop"
	var roles: Array = c.get("ranged_roles", [])
	if String(row.get("role", "")) in roles or String(row.get("pack_role", "")) in roles \
			or row.has("fire_range") or row.has("keep_dx") or row.has("keep_min"):
		return "ranged"
	return "full"

## Goal distance of a standing point to the hero: |dx| + |dy| × y_weight; with
## land_keep (mini-bosses) the first land_keep px of |dx| are free. Pure.
static func goal(p: Vector2, hero: Vector2, c: Dictionary) -> float:
	var dx := maxf(0.0, absf(p.x - hero.x) - float(c.get("land_keep", 0.0)))
	return dx + absf(p.y - hero.y) * float(c.get("y_weight", 1.5))

## Ranged goal: how far a standing point is from ranged_engage px of the hero. Pure.
static func ranged_goal(p: Vector2, hero: Vector2, c: Dictionary) -> float:
	var want := float(c.get("ranged_engage", 420.0)) * 0.75
	return absf(p.distance_to(hero) - want) + absf(p.y - hero.y) * 0.5

## Point on the hop arc at k in [0, 1]: a straight line from `a` to `b` lifted by
## a parabola whose top is `lift` px above the higher end. Pure.
static func arc_point(a: Vector2, b: Vector2, lift: float, k: float) -> Vector2:
	var p := a.lerp(b, k)
	var top := minf(a.y, b.y) - lift
	# The parabola through a (k=0) and b (k=1) peaking at `top`.
	var mid_line := lerpf(a.y, b.y, 0.5)
	var bump := mid_line - top
	p.y -= 4.0 * bump * k * (1.0 - k)
	return p

## True when a body `bw` x `bh` (feet at the point) flies the arc without
## crossing solid earth; one-way floors never block (they catch from above only). Pure over `lr`.
static func path_clear(lr: LevelRoom, a: Vector2, b: Vector2, lift: float, bw: float, bh: float) -> bool:
	var n := maxi(8, int(a.distance_to(b) / (lr.cell * 0.4)))
	for i in range(1, n):
		var p := arc_point(a, b, lift, float(i) / n)
		for q: Vector2 in [p + Vector2(0, -2), p + Vector2(0, -bh * 0.5), p + Vector2(0, -bh + 2),
				p + Vector2(-bw * 0.4, -bh * 0.5), p + Vector2(bw * 0.4, -bh * 0.5)]:
			if lr.solid(lr.cell_of(q)):
				return false
	return true

## True when a body can stand on top of floor cell (cx, fy): a floor with
## free (non-solid, no thorns/fire/grate) cells above it for the body height. Pure over `lr`.
static func standable(lr: LevelRoom, cx: int, fy: int, bh: float) -> bool:
	if not lr.floor_cell(Vector2i(cx, fy)):
		return false
	var rows_up := maxi(1, ceili(bh / lr.cell))
	for k in range(1, rows_up + 1):
		var ch := lr.at(Vector2i(cx, fy - k))
		if ch == "#" or ch == "^" or ch == "f" or ch == "Q" or ch == "S" or ch == "A":
			return false
		if k == 1 and lr.floor_cell(Vector2i(cx, fy - k)):
			return false
	return true

## Picks the hop toward `hero` (feet) for a walker with feet at `from`, own span
## `sp` (LevelRoom.span_at), half-width `hw`, height `bh`, in `mode`. Returns
## {} when its own floor is already as good, else {kind, takeoff, land, lift}.
## Only floors of the walker's own room (room_at) are taken. Pure over `lr`.
static func pick(lr: LevelRoom, from: Vector2, sp: Dictionary, hw: float, bh: float, hero: Vector2, mode: String, c: Dictionary) -> Dictionary:
	if mode == "none" or mode == "":
		return {}
	var x0 := float(sp.x0) + hw
	var x1 := maxf(x0, float(sp.x1) - hw)
	var my_y := float(sp.y)
	var ranged := mode == "ranged"
	var own := Vector2(clampf(hero.x, x0, x1), my_y)
	if ranged:
		# Where on its own floor the keeper would stand: as near ranged_engage as the span allows.
		own = Vector2(clampf(hero.x - signf(hero.x - from.x) * float(c.get("ranged_engage", 420.0)) * 0.75, x0, x1), my_y)
	var own_g := ranged_goal(own, hero, c) if ranged else goal(own, hero, c)
	var room := lr.room_at(from)
	var cell := lr.cell
	var c_from := lr.cell_of(from).x
	var cols := int(c.get("search_cols", 9))
	var max_rise := float(c.get("max_rise", 130.0))
	var max_drop := float(c.get("max_drop", 480.0))
	var max_gap := float(c.get("max_gap", 170.0))
	var drop_gap := float(c.get("drop_gap", 70.0))
	var lift := float(c.get("arc_extra", 46.0))
	var best := {}
	var best_g := own_g - float(c.get("improve_min", 70.0))
	var span_cols_lo := int(floor(float(sp.x0) / cell))
	var span_cols_hi := int(ceil(float(sp.x1) / cell)) - 1
	for cx in range(span_cols_lo - cols, span_cols_hi + cols + 1):
		var x := (cx + 0.5) * cell
		var y_lo := int(ceil((my_y - max_rise) / cell))
		var y_hi := int(floor((my_y + max_drop) / cell))
		for fy in range(maxi(y_lo, 0), mini(y_hi, lr.rows - 1) + 1):
			var top := fy * cell
			if absf(top - my_y) < 1.0 and x >= float(sp.x0) and x <= float(sp.x1):
				continue  # own span
			if not standable(lr, cx, fy, bh):
				continue
			var dy := top - my_y
			var down := dy > 1.0
			if mode == "drop" and not down:
				continue
			var to := Vector2(x, top)
			if lr.room_at(to - Vector2(0, 4)) != room:
				continue
			var other := lr.span_at(to)
			if absf(float(other.y) - top) > 1.0:
				continue
			if absf(float(other.y) - my_y) < 1.0 and absf(float(other.x0) - float(sp.x0)) < 1.0:
				continue  # the same floor seen through a gap in the scan
			# The landing spot is clamped into the other floor by the body's half-width.
			to.x = clampf(to.x, float(other.x0) + hw, maxf(float(other.x0) + hw, float(other.x1) - hw))
			var keep := float(c.get("land_keep", 0.0))
			if keep > 0.0 and absf(to.x - hero.x) < keep:
				# A big body lands beside the hero on its own side, not on his head.
				var side := signf(from.x - hero.x) if absf(from.x - hero.x) > 1.0 else 1.0
				to.x = clampf(hero.x + side * keep, float(other.x0) + hw, maxf(float(other.x0) + hw, float(other.x1) - hw))
			if c.has("min_floor_k") and not fits(lr, to, other, hw * 2.0, bh, c):
				continue  # a big body needs the whole floor under it and headroom over all of it
			var off := Vector2(clampf(to.x, x0, x1), my_y)
			var gap := absf(to.x - off.x)
			if gap > (drop_gap if mode == "drop" else max_gap):
				continue
			var g := ranged_goal(to, hero, c) if ranged else goal(to, hero, c)
			if g >= best_g:
				continue
			if not path_clear(lr, off, to, lift, hw * 2.0, bh):
				continue
			best_g = g
			best = {"kind": "drop" if down else "jump", "takeoff": off, "land": to, "lift": lift if not down else lift * 0.5}
	return best

## Seconds of a hop of `dist` px: dist / air_speed within [air_min_s, air_max_s]. Pure.
static func air_time(dist: float, c: Dictionary) -> float:
	return clampf(dist / maxf(float(c.get("air_speed", 420.0)), 1.0), float(c.get("air_min_s", 0.34)), float(c.get("air_max_s", 0.75)))

## True while the hop runs this enemy (its own _behave is skipped).
func busy() -> bool:
	return phase != ""

## True while flying (the enemy's _move is skipped: the arc places it).
func airborne() -> bool:
	return phase == "air"

## Squash/stretch of the body for the phase (the read of the hop), else ONE.
func squash(c: Dictionary) -> Vector2:
	var key := ""
	match phase:
		"tell":
			key = "squash_tell"
		"air":
			key = "squash_air"
		"land":
			key = "squash_land"
	if key == "" or not c.has(key):
		return Vector2.ONE
	var a: Array = c[key]
	return Vector2(float(a[0]), float(a[1]))

## Telegraph strength 0..1 (0 outside "tell"): the dust ring and chevrons grow with it.
func tell_k(c: Dictionary, heavy: bool) -> float:
	if phase != "tell":
		return 0.0
	return clampf(t / maxf(tell_time(c, heavy), 0.01), 0.0, 1.0)

static func tell_time(c: Dictionary, heavy: bool) -> float:
	return float(c.get("tell_heavy_s" if heavy else "tell_s", 0.4))

## Drops the hop (stun, roots, death, a hit that staggers): back to the kind's own brain.
func cancel() -> void:
	phase = ""
	t = 0.0
	cd = maxf(cd, 0.5)
