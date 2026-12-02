## Late laws of the витки Нави (design/gdd/navi-turns.md §3.2 laws 13, 16, 18,
## 20, §3.4а, §3.7, F7, F9, edge cases 15-18): pure rules over the виток `n`
## and the navi.json table `t`.
##   13 «Восстание»  rise_again — the fallen lie glowing, then rise once;
##   16 «Проклятие»  room_hazards — Навьи пятна on the floor of combat rooms;
##   18 «Кочевые»    wander — one kind per combat room from the next land;
##   20 «Засада»     ambush — up to 2 enemies wait under the floor;
##   mini-bosses     hp / dmg by виток and their one new move (move_from).
## Виток 0 (and every виток below a law) is identity: every helper returns
## false, 1.0, [] or its input, and draws nothing from an rng.
class_name NaviLateLaws
extends RefCounted

# ---------------- law 13: rise_again (F9) ----------------

## True when a death of an enemy with habits `on` (rise used `used`) by a blow
## that is a finisher (`finisher`, or the Надлом meter broken) lays the body down
## to rise: the habit is on, not used yet, and the kill was no finisher. Pure.
static func rise_due(on: bool, used: bool, finisher: bool, p: Dictionary) -> bool:
	if not on or used:
		return false
	if finisher and bool(p.get("not_on_finisher", true)):
		return false
	return true

## Hp a risen body comes back with: rise_hp × max_hp (F9), less `cut` (the
## tree's «Запасливый род», balance pass 4), never under rise_hp_min. Pure.
static func rise_hp(max_hp: float, p: Dictionary, cut: float = 0.0) -> float:
	var base := float(p.get("rise_hp", 0.4))
	return max_hp * maxf(minf(base, float(p.get("rise_hp_min", 0.1))), base - maxf(cut, 0.0))

## True when a hit of `kind` on a lying body destroys it (any blow; the slow
## ticks of a status do not count). Pure.
static func body_breaks(kind: Hit.Kind, p: Dictionary) -> bool:
	return bool(p.get("any_hit_kills", true)) and kind != Hit.Kind.TICK

## Вспышка charge the hero gets for breaking a lying body (balance pass 4,
## rise_again break_charge; 0 = none). Pure.
static func break_charge(p: Dictionary) -> float:
	return maxf(0.0, float(p.get("break_charge", 0.0)))

# ---------------- law 16: room_hazards (§3.4а) ----------------

## Виток of the law whose fx.world holds `key` (99 when none). Pure.
static func world_law_from(t: Dictionary, key: String) -> int:
	for row: Variant in t.get("levels", []):
		if not (row is Dictionary):
			continue
		var w: Variant = ((row as Dictionary).get("fx", {}) as Dictionary).get("world")
		if w is Dictionary and (w as Dictionary).has(key):
			return int((row as Dictionary).get("n", 99))
	return 99

## The room_hazards block of navi.json. Pure.
static func hazards_cfg(t: Dictionary) -> Dictionary:
	return t.get("room_hazards", {}) if t.get("room_hazards") is Dictionary else {}

## True when law 16 holds at виток `n`. Pure.
static func hazards_on(n: int, t: Dictionary) -> bool:
	return n > 0 and n >= world_law_from(t, "room_hazards")

## True when room tags `tags` rule a block with `not_in` out (boss, mini_boss,
## shrine, first_run). Pure.
static func blocked(tags: Array, cfg: Dictionary) -> bool:
	for tag: Variant in cfg.get("not_in", []):
		if tag in tags:
			return true
	return false

## World point of a room entry socket `entry` ("L1", "R0", "T2", "B0") of the
## room `rect` built of modules `mw`×`mh` cells of `cell` px: the middle of the
## socket's module on that side. The rect's left middle when `entry` is "". Pure.
static func entry_point(rect: Rect2, entry: String, mw: int, mh: int, cell: float) -> Vector2:
	var mpx := Vector2(mw * cell, mh * cell)
	if entry.length() < 2:
		return Vector2(rect.position.x, rect.get_center().y)
	var k := int(entry.substr(1))
	match entry[0]:
		"L":
			return Vector2(rect.position.x, rect.position.y + (k + 0.5) * mpx.y)
		"R":
			return Vector2(rect.end.x, rect.position.y + (k + 0.5) * mpx.y)
		"T":
			return Vector2(rect.position.x + (k + 0.5) * mpx.x, rect.position.y)
	return Vector2(rect.position.x + (k + 0.5) * mpx.x, rect.end.y)

## True when a patch at `c` keeps clear of the entry (min_dist_entry from its
## edge), every spawn point (min_dist_spawn) and every `avoid` point (a water,
## pit or brazier spot: half a patch from its edge). Pure.
static func patch_ok(c: Vector2, entry: Vector2, spawns: Array, avoid: Array, cfg: Dictionary) -> bool:
	var hw := float(cfg.get("w", 140.0)) * 0.5
	if c.distance_to(entry) - hw < float(cfg.get("min_dist_entry", 240.0)):
		return false
	for s: Variant in spawns:
		if c.distance_to(s as Vector2) - hw < float(cfg.get("min_dist_spawn", 120.0)):
			return false
	for a: Variant in avoid:
		if c.distance_to(a as Vector2) < hw * 1.5:
			return false
	return true

## Up to `cfg.n` patch centres among the floor points `cands`: each passes
## patch_ok, two patches never overlap (≥ w apart). Candidates are shuffled by
## `rng`; no room means fewer patches, down to none (edge case 17).
static func place_patches(cands: Array, entry: Vector2, spawns: Array, avoid: Array, cfg: Dictionary, rng: RandomNumberGenerator) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var ok: Array[Vector2] = []
	for c: Variant in cands:
		if patch_ok(c as Vector2, entry, spawns, avoid, cfg):
			ok.append(c as Vector2)
	var w := float(cfg.get("w", 140.0))
	var n := int(cfg.get("n", 2))
	for i in range(ok.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := ok[i]
		ok[i] = ok[j]
		ok[j] = tmp
	for c in ok:
		if out.size() >= n:
			break
		if out.all(func(o: Vector2) -> bool: return o.distance_to(c) >= w):
			out.append(c)
	return out

## True when feet at `feet` stand in a patch at `c` of width `w` (same floor:
## within `half_h` px up or down). Pure.
static func in_patch(c: Vector2, w: float, feet: Vector2, half_h: float) -> bool:
	return absf(feet.x - c.x) <= w * 0.5 and absf(feet.y - c.y) <= half_h

## The hero's {slow, jump} multipliers at `feet` among `patches` ({at, burn}):
## inside an unburnt patch slow and jump_mult (jump = height), else 1.0. Pure.
static func hero_mults(feet: Vector2, patches: Array, cfg: Dictionary, half_h: float) -> Dictionary:
	for p: Variant in patches:
		var d: Dictionary = p
		if float(d.get("burn", 0.0)) <= 0.0 and in_patch(d.at, float(cfg.get("w", 140.0)), feet, half_h):
			return { "slow": float(cfg.get("slow", 0.6)), "jump": float(cfg.get("jump_mult", 0.85)) }
	return { "slow": 1.0, "jump": 1.0 }

## Jump speed factor that gives `height_mult` of the jump height (h ∝ v²). Pure.
static func jump_speed_mult(height_mult: float) -> float:
	return sqrt(maxf(height_mult, 0.0))

## Burns every patch whose edge is within `r` of `src`: burn = burn_time (a
## longer burn left is kept). Returns how many burnt. Pure over `patches`.
static func burn(patches: Array, src: Vector2, r: float, cfg: Dictionary) -> int:
	var n := 0
	var hw := float(cfg.get("w", 140.0)) * 0.5
	for p: Variant in patches:
		var d: Dictionary = p
		if (d.at as Vector2).distance_to(src) - hw <= r:
			d["burn"] = maxf(float(d.get("burn", 0.0)), float(cfg.get("burn_time", 5.0)))
			n += 1
	return n

## Patch colour of land `land` (room_hazards.colours, the swamp mud else). Pure.
static func patch_colour(land: String, cfg: Dictionary) -> Color:
	var cs: Dictionary = cfg.get("colours", {})
	return Color(String(cs.get(land, cs.get("swamp", "#3d5a2a"))))

# ---------------- law 18: wander (§3.4а) ----------------

## The wander block of navi.json. Pure.
static func wander_cfg(t: Dictionary) -> Dictionary:
	return t.get("wander", {}) if t.get("wander") is Dictionary else {}

## True when law 18 holds at виток `n`. Pure.
static func wander_on(n: int, t: Dictionary) -> bool:
	return n > 0 and n >= NaviRunLaws.law_from(t, "wander")

## Location tiers of `locs` in run order (numeric keys, "_" notes skipped). Pure.
static func tiers(locs: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for k: String in locs:
		if not k.begins_with("_") and k.is_valid_int():
			out.append(int(k))
	out.sort()
	return out

## The next land's tier after `tier` in run order; the last takes the first. Pure.
static func next_tier(tier: int, locs: Dictionary) -> int:
	var ts := tiers(locs)
	if ts.is_empty():
		return tier
	for x in ts:
		if x > tier:
			return x
	return ts[0]

## Kinds that may wander into location `tier`: the next land's roster without
## the kinds the location has itself and without kinds that need a spawn spot
## (bog, ceiling) — their terrain is not in a plain room. Roster order. Pure.
static func wander_pool(tier: int, locs: Dictionary, table: Dictionary) -> Array[String]:
	var nt := next_tier(tier, locs)
	var out: Array[String] = []
	if nt == tier:
		return out
	# rows by the active route (RunRoute, LD-4): the location played next, not row tier + 1
	var own: Array = (locs.get(RunRoute.key(tier), {}) as Dictionary).get("roster", [])
	for k: Variant in (locs.get(RunRoute.key(nt), {}) as Dictionary).get("roster", []):
		var id := String(k)
		var row: Dictionary = table.get(id, {}) if table.get(id) is Dictionary else {}
		if id in own or id in out or row.is_empty() or String(row.get("spot", "")) != "":
			continue
		out.append(id)
	return out

## True when the combat room number `room_no` (1-based within the land) gets
## its wanderers: intro_room always, the others with chance weight_mult
## (`roll` in [0, 1)). Pure.
static func room_gets(room_no: int, cfg: Dictionary, roll: float) -> bool:
	if room_no == int(cfg.get("intro_room", 1)):
		return true
	return roll < float(cfg.get("weight_mult", 1.0))

## A wanderer for a pack of `size` from `pool`: a support kind only in a pack
## of pack_support_min or more. "" when none fits. Draws one rng value.
static func wander_pick(pool: Array[String], size: int, table: Dictionary, tune: Dictionary, rng: RandomNumberGenerator) -> String:
	var fit: Array[String] = []
	for id in pool:
		var role := String((table.get(id, {}) as Dictionary).get("pack_role", "fodder"))
		if role == "support" and size < int(tune.get("pack_support_min", 3)):
			continue
		fit.append(id)
	if fit.is_empty():
		return ""
	return fit[rng.randi_range(0, fit.size() - 1)]

## The member of a pack `kinds` a wanderer takes: the last one that is not an
## elite (`elites` = member indices); -1 when every member is an elite. Pure.
static func wander_slot(kinds: Array, elites: Array) -> int:
	for j in range(kinds.size() - 1, -1, -1):
		if not j in elites:
			return j
	return -1

## Own rng of the wander law, from the room stream's seed: the room stream
## itself is never drawn from, so витки below 18 keep their streams.
static func wander_rng(room_seed: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(room_seed) ^ 0x18A5D
	return r

# ---------------- law 20: ambush ----------------

## True when the ambush habit is on at виток `n`. Pure.
static func ambush_on(n: int, t: Dictionary) -> bool:
	return n > 0 and Navi.behaviour_on_at("ambush", n, t)

## Indices of the enemies of one room that lie in ambush: from `cands`
## ({i, at, ok}: ok = the kind has the habit and walks), only when the room
## holds ≥ min_room, each ≥ min_dist_entry from `entry`, at most per_room,
## picked by `rng` (drawn only when the room qualifies). Pure over its inputs.
static func ambush_pick(cands: Array, room_n: int, entry: Vector2, p: Dictionary, rng: RandomNumberGenerator) -> Array[int]:
	var out: Array[int] = []
	if room_n < int(p.get("min_room", 3)):
		return out
	var ok: Array[int] = []
	for c: Variant in cands:
		var d: Dictionary = c
		if bool(d.ok) and (d.at as Vector2).distance_to(entry) >= float(p.get("min_dist_entry", 320.0)):
			ok.append(int(d.i))
	for i in range(ok.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := ok[i]
		ok[i] = ok[j]
		ok[j] = tmp
	for i in mini(ok.size(), int(p.get("per_room", 2))):
		out.append(ok[i])
	return out

## True when a hidden one rises now: the hero within trigger_r, or hidden
## max_hide s, or hit. Pure.
static func ambush_rises(dist: float, hidden_t: float, was_hit: bool, p: Dictionary) -> bool:
	return was_hit or dist <= float(p.get("trigger_r", 200.0)) or hidden_t >= float(p.get("max_hide", 6.0))

# ---------------- mini-bosses (§3.7, F7) ----------------

## The mini-boss row of `id` in navi.json mini_bosses ({} when none). Pure.
static func mini_row(id: String, t: Dictionary) -> Dictionary:
	var r: Variant = (t.get("mini_bosses", {}) as Dictionary).get(id, {})
	return r if r is Dictionary else {}

## Factor that turns the plain виток step of a mini-boss into its own: F7 over
## the step it already took (`plain` = boss_hp step for hp, enemy_dmg step for
## damage). `key` "hp" or "dmg". 1.0 at виток 0. Pure.
static func mini_fix(id: String, key: String, n: int, t: Dictionary) -> float:
	if n <= 0 or mini_row(id, t).is_empty():
		return 1.0
	var want := float(Navi.mini_mult_at(id, n, t).get(key, 1.0))
	var plain := Navi.mult_at("boss_hp" if key == "hp" else "enemy_dmg", n, t)
	return want / maxf(plain, 0.001)

## The new move row of mini-boss `id` at виток `n` ({} below move_from). Pure.
static func mini_move(id: String, n: int, t: Dictionary) -> Dictionary:
	var r := mini_row(id, t)
	if n <= 0 or r.is_empty() or n < int(r.get("move_from", 99)):
		return {}
	var m: Variant = r.get("move", {})
	return (m as Dictionary).duplicate(true) if m is Dictionary else {}

## Phases with move `move_id` added to each phase at the mean weight of that
## phase's moves (a copy; `phases` untouched). Pure.
static func phases_with(phases: Array, move_id: String) -> Array:
	var out: Array = phases.duplicate(true)
	for ph: Variant in out:
		var moves: Array = (ph as Dictionary).get("moves", [])
		var sum := 0.0
		for pair: Variant in moves:
			sum += float((pair as Array)[1])
		moves.append([move_id, sum / maxf(moves.size(), 1.0) if not moves.is_empty() else 1.0])
		(ph as Dictionary)["moves"] = moves
	return out

## x of the root columns of «Кружение»: ring_n columns w apart centred on the
## hero at `hx`, the column `gap` left out. Pure.
static func ring_xs(hx: float, ring_n: int, w: float, gap: int) -> Array[float]:
	var out: Array[float] = []
	for i in ring_n:
		if i == gap:
			continue
		out.append(hx + (float(i) - float(ring_n - 1) / 2.0) * w)
	return out

## x of the ice path of «Белая мгла»: path_n columns path_gap apart from the
## boss at `bx` toward the hero at `hx`. Pure.
static func path_xs(bx: float, hx: float, n: int, gap: float) -> Array[float]:
	var out: Array[float] = []
	var dir := 1.0 if hx >= bx else -1.0
	for i in n:
		out.append(bx + dir * gap * (i + 1))
	return out

## The pull of «Омут» on the hero at `hx` toward the centre `cx` over `dt`:
## none in the air, outside r, or at the centre. Pure.
static func omut_pull(hx: float, cx: float, airborne: bool, p: Dictionary, dt: float) -> float:
	if airborne or absf(hx - cx) > float(p.get("r", 220.0)):
		return 0.0
	var d := cx - hx
	return signf(d) * minf(absf(d), float(p.get("pull", 110.0)) * dt)

## True when «Поднимите веки» burns the hero as the lids open: on the ground and
## not behind a slab. Pure.
static func veki_hits(airborne: bool, covered: bool) -> bool:
	return not airborne and not covered
