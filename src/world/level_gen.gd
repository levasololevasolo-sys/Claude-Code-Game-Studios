## Level generator of the new level structure (GDD design/gdd/level-structure.md
## §3.1-3.4, F5-F7; stage 1, the Swamp slice). Port of the prototype
## tools/level-proto/gen_map.py: one location is one big level glued from ASCII
## room templates (assets/data/room_templates_<loc>.json) on a module grid.
## Main path: entry → section 1 → shrine → fork; then `forks` times: 2-3 trails
## (combat room + shrine altar) → junction (trails fall in from above through
## generated 1x1 links) → descent → room → next fork, the last time the lair
## gate. Side branches (nook, secret, gauntlet + nook, climb + nook) hang off the
## main path; unused sockets are sealed. Every level is validated (§3.4 step 7);
## a failed attempt retries with seed·1000 + n, after `gen_attempts` the
## location's fallback level (a known-good seed) is built.
##
## Pure logic: build(seed, tier, lib, t) returns plain data (rooms, edges, forks,
## markers, packs); no scene nodes. Same seed in, same level out.
class_name LevelGen
extends RefCounted

const LIB_PATH: String = "res://assets/data/room_templates_%s.json"
const OPP: Dictionary = { "L": "R", "R": "L", "T": "B", "B": "T" }
const STEP: Dictionary = { "L": Vector2i(-1, 0), "R": Vector2i(1, 0), "T": Vector2i(0, -1), "B": Vector2i(0, 1) }
## Kinds that may repeat inside one section (§3.4 step 2).
const REPEATABLE: Array[String] = ["shaft", "climb"]
## Marker characters a template grid may hold; they become "." in the composed grid.
## Late locations (LD-1, LD-2): j fire vent, U landmark «Щит героя», Y svetets,
## T Istukan spot, M chain pendulum.
## LR-10: e (one enemy on a ledge), N (archer nest), A (ambush), m (mini-scene).
const MARKS: String = "EFCHPGLKIZOVjUYTMoaweNAm"
## LR-17: kinds a level may repeat more than repeat_max times, and kinds never counted.
const REPEAT_FREE: Array[String] = ["link", "seal", "secret_trail", "junction", "lairgate", "entry"]

static var _libs: Dictionary = {}

## One placed room (template on the module grid).
class R:
	extends RefCounted
	var t: Dictionary
	var x: int
	var y: int
	var role: String
	var sec: int
	## "main", "trail", "branch" or "link".
	var path: String
	var used: Dictionary = {}
	var entry: String = ""
	var trail: Array = []
	var i: int = -1

	func _init(p_t: Dictionary, p_x: int, p_y: int, p_role: String, p_sec: int, p_path: String) -> void:
		t = p_t
		x = p_x
		y = p_y
		role = p_role
		sec = p_sec
		path = p_path

	func cells() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		for a in int(t.w):
			for b in int(t.h):
				out.append(Vector2i(x + a, y + b))
		return out

	func sock_cell(s: String) -> Vector2i:
		var k := int(s.substr(1))
		match s[0]:
			"L":
				return Vector2i(x, y + k)
			"R":
				return Vector2i(x + int(t.w) - 1, y + k)
			"T":
				return Vector2i(x + k, y)
		return Vector2i(x + k, y + int(t.h) - 1)

	func free_socks() -> Array[String]:
		var out: Array[String] = []
		for s: String in t.socks:
			if not used.has(s):
				out.append(s)
		return out

## Generator state of one attempt.
class St:
	extends RefCounted
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var lib: Array = []
	var occ: Dictionary = {}
	var rooms: Array[R] = []
	## [R a, R b, String kind, String sock_a, String sock_b]
	var edges: Array = []
	var forks: Array = []
	var reward_rooms: Array[R] = []
	var lairgate: R
	var why: String = ""
	var t: Dictionary = {}
	## LR-4: the library has rooms under the open sky; section 1 then runs on the surface.
	var surface: bool = false
	## LR-7: while a trail grows on from its transition room, rooms stand at
	## module row >= min_y (the trail has gone under the ground).
	var min_y: int = -1000000
	## LR-17: rooms placed per template base.
	var count: Dictionary = {}
	## LR-24: after this many rooms the next landmark option wins; once one
	## landmark stands, the others give way (one landmark a level).
	var landmark_at: int = 3

# ---------------------------------------------------------------- library

## True when template `t` is a landmark room (LD-7): "landmark" is true or a
## non-empty painter key (e.g. the bridge's "hero_shield"). Pure.
static func is_landmark(t: Dictionary) -> bool:
	var v: Variant = t.get("landmark", false)
	return (v is bool and v) or (v is String and String(v) != "")

## Parsed and expanded template library of a location (cached): {cell, module_w,
## module_h, templates: [tpl]} where every tpl has socks (["L0", ...]), reach
## ({sock: [socks]}), grid (PackedStringArray) and, when `mirror`, a mirrored
## twin with id "<id>~m". {} when the file is missing.
static func library(loc: String) -> Dictionary:
	if not _libs.has(loc):
		var path := LIB_PATH % loc
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_libs[loc] = prepare(parsed) if parsed is Dictionary else {}
	return _libs[loc]

## True when location `loc` has a template library (the graph mode can run there).
static func has_library(loc: String) -> bool:
	return FileAccess.file_exists(LIB_PATH % loc)

## Expands a raw template file (see library()).
static func prepare(raw: Dictionary) -> Dictionary:
	var out := { "cell": int(raw.get("cell", 40)), "module_w": int(raw.get("module_w", 16)), "module_h": int(raw.get("module_h", 9)), "templates": [] }
	for src: Dictionary in raw.get("templates", []):
		var tp := { "id": String(src.id), "base": String(src.id), "name": String(src.get("name", "")), "kind": String(src.kind),
			"w": int(src.w), "h": int(src.h), "weight": float(src.get("weight", 1.0)), "tier_min": int(src.get("tier_min", 1)),
			"socks": [], "reach": {}, "grid": PackedStringArray(src.grid), "mirrored": false }
		if src.has("seal"):
			tp["seal"] = String(src.seal)
		# LR-2: a room under the open sky (no ceiling): sky_rows top rows are air.
		if bool(src.get("sky", false)):
			tp["sky"] = true
			tp["sky_rows"] = int(src.get("sky_rows", 4))
		if src.has("tags"):
			tp["tags"] = (src.tags as Array).duplicate()
		# LR-17: a template's own repeat limit (over repeat_max / repeat_max_kind).
		if src.has("repeat_max"):
			tp["repeat_max"] = int(src.repeat_max)
		if is_landmark(src):
			tp["landmark"] = true  # LD-7: a distinctive room, labelled on the full map
		# LD-3: a step of the oak trail (secret_trail rooms: chest, hare, duck).
		if src.has("step"):
			tp["step"] = String(src.step)
		# LD-1: a unique room (the hall landmark) stands at most once a level.
		if bool(src.get("unique", false)):
			tp["unique"] = true
		# LD-2: reach while the light grates Q are shut (no svetets lit).
		if src.has("reach_dark"):
			tp["reach_dark"] = (src.reach_dark as Dictionary).duplicate(true)
			tp["dark_cut"] = (src.get("dark_cut", []) as Array).duplicate()
		for s: Dictionary in src.get("sockets", []):
			(tp.socks as Array).append("%s%d" % [s.side, int(s.module)])
		for k: String in src.get("reach", {}):
			tp.reach[k] = (src.reach[k] as Array).duplicate()
		(out.templates as Array).append(tp)
		if bool(src.get("mirror", false)) and String(src.kind) != "junction":
			(out.templates as Array).append(mirror(tp))
	return out

## Horizontal mirror of a template: L↔R, T/B modules counted from the other side.
static func mirror(tp: Dictionary) -> Dictionary:
	var m := tp.duplicate(true)
	m.id = String(tp.id) + "~m"
	m.mirrored = true
	var g := PackedStringArray()
	for row: String in tp.grid:
		g.append(row.reverse())
	m.grid = g
	var w := int(tp.w)
	var socks: Array = []
	for s: String in tp.socks:
		socks.append(_mirror_sock(s, w))
	m.socks = socks
	var reach := {}
	for k: String in tp.reach:
		var list: Array = []
		for s: String in tp.reach[k]:
			list.append(_mirror_sock(s, w))
		reach[_mirror_sock(k, w)] = list
	m.reach = reach
	if tp.has("reach_dark"):
		var rd := {}
		for k: String in tp.reach_dark:
			var list: Array = []
			for s: String in tp.reach_dark[k]:
				list.append(_mirror_sock(s, w))
			rd[_mirror_sock(k, w)] = list
		m.reach_dark = rd
	return m

static func _mirror_sock(s: String, w: int) -> String:
	var side := s[0]
	var k := int(s.substr(1))
	match side:
		"L":
			return "R%d" % k
		"R":
			return "L%d" % k
	return "%s%d" % [side, w - 1 - k]

# ---------------------------------------------------------------- build

## The level seed of a run's location (§3.4): seed_level = hash(seed_run, tier).
static func level_seed(run_seed: int, tier: int) -> int:
	return absi(run_seed * 7919 + tier * 104729 + 17) % 2147483647

## Builds the level of `seed` for location `tier` from library `lib` (library())
## with the tuning `t` (tuning.json "level" plus the root keys it needs, see
## tuning_for()). `opts`: elites_ok (bool), knight (bool: a knight stands on one
## trail), secret_ok (bool). Returns the level dictionary (see _export) with
## ok, attempts, fallback.
static func build(seed_value: int, tier: int, lib: Dictionary, t: Dictionary, opts: Dictionary = {}) -> Dictionary:
	t = for_tier(t, tier)
	var attempts := int(t.get("gen_attempts", 50))
	var last_why := ""
	for n in attempts:
		var st := St.new()
		st.t = t
		st.rng.seed = seed_value * 1000 + n
		st.landmark_at = int(t.get("landmark_after_min", 2)) + posmod(seed_value * 7 + n, maxi(1, int(t.get("landmark_after_span", 6))))
		st.lib = _lib_for(lib, tier)
		if _build(st, tier) and _validate(st, t):
			var out := _export(st, lib, tier, t, opts)
			out.attempts = n + 1
			out.seed = seed_value
			out.fallback = false
			out.seed = seed_value
			return out
		last_why = st.why
	# Edge case 1: the location's fallback level (a known-good seed, checked by the tests).
	push_warning("LevelGen: seed %d failed %d attempts (%s), using the fallback level" % [seed_value, attempts, last_why])
	var fb := int(t.get("fallback_seed", 7007))
	if fb != seed_value:
		var out := build(fb, tier, lib, t, opts)
		out.fallback = true
		return out
	return { "ok": false, "why": last_why, "rooms": [], "fallback": true }

## `t` with the per-location overrides of `t.by_tier[str(tier)]` laid on top
## (LD-1/LD-2: Л4/Л5 keep rooms_max 50). Pure; `t` is not changed.
static func for_tier(t: Dictionary, tier: int) -> Dictionary:
	var over: Variant = (t.get("by_tier", {}) as Dictionary).get(str(tier)) if t.get("by_tier") is Dictionary else null
	if not over is Dictionary or (over as Dictionary).is_empty():
		return t
	var out := t.duplicate()
	out.merge(over, true)
	return out

## The generator's tuning: tuning.json "level" with the root keys it reads.
static func tuning_for(data: Dictionary) -> Dictionary:
	var t: Dictionary = (data.get("level", {}) as Dictionary).duplicate()
	for k in ["fork_three", "knight_door", "elite_chance", "elite_max", "pack_gap"]:
		if data.has(k) and not t.has(k):
			t[k] = data[k]
	return t

## `t` plus the seal rooms of tier `tier` (artifacts-and-secrets §3.2): the
## seal kinds of artifacts.json seal_sets and seal_min / seal_max.
static func with_seals(t: Dictionary, arts: Dictionary, tier: int) -> Dictionary:
	var out := t.duplicate()
	out["seal_kinds"] = (arts.get("seal_sets", {}) as Dictionary).get(str(tier), [])
	out["seal_min"] = int(arts.get("seal_min", 1))
	out["seal_max"] = int(arts.get("seal_max", 2))
	return out

static func _lib_for(lib: Dictionary, tier: int) -> Array:
	var out: Array = []
	for tp: Dictionary in lib.get("templates", []):
		if int(tp.tier_min) <= tier:
			out.append(tp)
	return out

static func _by_kind(st: St, kinds: Array) -> Array:
	var out: Array = []
	for tp: Dictionary in st.lib:
		if String(tp.kind) in kinds or (tp.has("step") and "%s:%s" % [tp.kind, tp.step] in kinds):
			out.append(tp)
	return out

static func _fits(st: St, tp: Dictionary, x: int, y: int) -> bool:
	for a in int(tp.w):
		for b in int(tp.h):
			if st.occ.has(Vector2i(x + a, y + b)):
				return false
	return true

static func _put(st: St, r: R) -> R:
	for c in r.cells():
		st.occ[c] = r
	st.rooms.append(r)
	var b := String(r.t.get("base", r.t.id))
	st.count[b] = int(st.count.get(b, 0)) + 1
	return r

static func _remove(st: St, r: R) -> void:
	for c in r.cells():
		st.occ.erase(c)
	st.rooms.erase(r)
	var b := String(r.t.get("base", r.t.id))
	st.count[b] = maxi(0, int(st.count.get(b, 0)) - 1)

## LR-17: how many times template `tp` may stand on one level (repeat_max,
## repeat_max_kind overrides); -1 = no limit.
static func repeat_cap(tp: Dictionary, t: Dictionary) -> int:
	var k := String(tp.kind)
	if k in REPEAT_FREE:
		return -1
	if tp.has("repeat_max"):
		return int(tp.repeat_max)
	var per: Dictionary = t.get("repeat_max_kind", {})
	if per.has(k):
		return int(per[k])
	return int(t.get("repeat_max", -1))

## True when template `tp` is a room under the open sky (LR-2).
static func is_sky(tp: Dictionary) -> bool:
	return bool(tp.get("sky", false))

## All [tpl, x, y, sock] that dock onto free socket `s` of `room`.
static func _attach_options(st: St, room: R, s: String, kinds: Array) -> Array:
	var c := room.sock_cell(s)
	var nxt: Vector2i = c + STEP[s[0]]
	var want: String = OPP[s[0]]
	var opts: Array = []
	for tp: Dictionary in _by_kind(st, kinds):
		if bool(tp.get("unique", false)) and _placed(st, String(tp.base)):
			continue
		for ts: String in tp.socks:
			if ts[0] != want:
				continue
			var k := int(ts.substr(1))
			var x: int
			var y: int
			if want == "L" or want == "R":
				x = nxt.x if want == "L" else nxt.x - int(tp.w) + 1
				y = nxt.y - k
			else:
				x = nxt.x - k
				y = nxt.y if want == "T" else nxt.y - int(tp.h) + 1
			if _fits(st, tp, x, y):
				opts.append([tp, x, y, ts])
	return _filter_opts(st, opts)

## LR-4 / LR-17: with a surface library nothing stands above the surface row
## (y < 0), rooms under the sky stand only on it (y == 0) and win there when
## there is one; then templates under their repeat cap win over those past it.
## Pure on `opts` ([tpl, x, y, sock]).
static func _filter_opts(st: St, opts: Array) -> Array:
	var out := opts
	if st.surface:
		var keep: Array = []
		var has_sky0 := false
		for o: Array in out:
			var y := int(o[2])
			if y < 0 or y < st.min_y or (is_sky(o[0]) and y != 0):
				continue
			keep.append(o)
			has_sky0 = has_sky0 or (y == 0 and is_sky(o[0]))
		if has_sky0:
			keep = keep.filter(func(o: Array) -> bool: return int(o[2]) != 0 or is_sky(o[0]))
		out = keep
	var under: Array = []
	for o: Array in out:
		var cap := repeat_cap(o[0], st.t)
		if cap < 0 or int(st.count.get(String((o[0] as Dictionary).get("base", (o[0] as Dictionary).id)), 0)) < cap:
			under.append(o)
	out = under if not under.is_empty() else out
	# LR-24: one landmark a level. The first wins once landmark_at rooms stand;
	# after it the other landmarks are left out (a role with nothing else
	# fails this way and the generator tries another way or seed).
	var has_lm := false
	for r in st.rooms:
		if is_landmark(r.t):
			has_lm = true
			break
	var lm: Array = out.filter(func(o: Array) -> bool: return is_landmark(o[0]))
	var plain: Array = out.filter(func(o: Array) -> bool: return not is_landmark(o[0]))
	if has_lm:
		return plain
	# A location's own landmark (unique, e.g. the bridge's «Щит героя» hall,
	# LD-9) holds the one landmark slot: the shared landmarks give way to it.
	if st.lib.any(func(tp: Dictionary) -> bool: return is_landmark(tp) and bool(tp.get("unique", false))):
		var own: Array = lm.filter(func(o: Array) -> bool: return bool((o[0] as Dictionary).get("unique", false)))
		if not own.is_empty() and st.rooms.size() >= mini(st.landmark_at, 3):
			return own
		# a shared landmark only late, when the own one found no place
		if not lm.is_empty() and st.rooms.size() >= st.landmark_at + int(st.t.get("landmark_own_wait", 14)):
			return lm
		return plain
	if not has_lm and not lm.is_empty() and st.rooms.size() >= st.landmark_at:
		return lm
	return out

## Index of the fork of `level` whose gates include the oak trail «Дубовая
## тропа» (LD-3), -1 when the level has none.
static func oak_fork(level: Dictionary) -> int:
	return int(level.get("oak_fork", -1))

## The oak trail's room steps in order (LD-3), as _by_kind keys.
const OAK_STEPS: Array[String] = ["secret_trail:chest", "secret_trail:hare", "secret_trail:duck"]

## Docks the oak trail (chest, hare, duck) onto one of `outs` of `fork`.
## Returns [sock, [rooms]] or [] when it fits nowhere.
static func _grow_oak(st: St, fork: R, outs: Array, stage: int) -> Array:
	for s: String in outs:
		var opts := _attach_options(st, fork, s, [OAK_STEPS[0]])
		shuffle(opts, st.rng)
		for o: Array in opts.slice(0, 6):
			var r := _dock(st, fork, s, o[0], o[1], o[2], o[3], "trail", stage, "trail")
			var tail := _grow(st, r, [[OAK_STEPS[1]], [OAK_STEPS[2]]], stage, "trail", ["B", "R", "L"] if s[0] != "L" else ["B", "L", "R"])
			if not tail.is_empty():
				return [s, [r] + tail.slice(1)]
			_undock(st, fork, s, r)
	return []

## True when a room of template base `base` is already in the level.
static func _placed(st: St, base: String) -> bool:
	for r in st.rooms:
		if String(r.t.base) == base:
			return true
	return false

static func _dock(st: St, room: R, s: String, tp: Dictionary, x: int, y: int, ts: String, role: String, sec: int, path: String) -> R:
	var r := _put(st, R.new(tp, x, y, role, sec, path))
	room.used[s] = true
	r.used[ts] = true
	r.entry = ts
	st.edges.append([room, r, path, s, ts])
	return r

static func _undock(st: St, parent: R, s: String, r: R) -> void:
	parent.used.erase(s)
	var keep: Array = []
	for e: Array in st.edges:
		if e[1] != r:
			keep.append(e)
	st.edges = keep
	_remove(st, r)

## Can a hero who came in through `ts` leave through `s`? (one-way drops allowed)
static func exit_ok(tp: Dictionary, ts: String, s: String) -> bool:
	return s in (tp.reach.get(ts, []) as Array)

## Shuffles `arr` in place with `rng` (Fisher-Yates).
static func shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

## Stable sort of `arr` by the float keys `keys` (same order), ascending.
static func _sort_by(arr: Array, keys: Array) -> Array:
	var idx: Array = range(arr.size())
	idx.sort_custom(func(a: int, b: int) -> bool:
		return keys[a] < keys[b] or (keys[a] == keys[b] and a < b))
	var out: Array = []
	for i: int in idx:
		out.append(arr[i])
	return out

## DFS: docks `roles` one by one onto `room`; dirs = preferred exit sides in order.
## Returns [room, ...docked] or [] when no layout fits.
static func _grow(st: St, room: R, roles: Array, sec: int, path: String, dirs: Array) -> Array:
	if roles.is_empty():
		return [room]
	var kinds: Array = roles[0]
	var frees: Array = []
	for s: String in room.free_socks():
		if s[0] in dirs and (room.entry == "" or exit_ok(room.t, room.entry, s)):
			frees.append(s)
	shuffle(frees, st.rng)
	var fk: Array = []
	for s: String in frees:
		fk.append(float(dirs.find(s[0])))
	frees = _sort_by(frees, fk)
	# LD-7: no more than corr_run_max corridors in a row.
	var no_corr := _corr_run(st, room) >= int(st.t.get("corr_run_max", 2))
	var used_ids := {}
	if path == "main":
		for r in st.rooms:
			if r.sec == sec and r.path == "main":
				used_ids[String(r.t.base)] = true
	for s: String in frees.slice(0, 3):
		var opts: Array = []
		for o: Array in _attach_options(st, room, s, kinds):
			var tp: Dictionary = o[0]
			if no_corr and String(tp.kind) == "corr":
				continue
			if not used_ids.has(String(tp.base)) or String(tp.kind) in REPEATABLE:
				opts.append(o)
		# GD-03: a fork docks where it has three ways on when it can (room for a third gate).
		if "fork" in kinds:
			var wide: Array = opts.filter(func(o: Array) -> bool: return fork_outs(o[0], o[3]) >= 3)
			if not wide.is_empty():
				opts = wide
		shuffle(opts, st.rng)
		var ok: Array = []
		for o: Array in opts:
			ok.append(-float((o[0] as Dictionary).weight) * st.rng.randf())
		opts = _sort_by(opts, ok)
		for o: Array in opts.slice(0, 6):
			var r := _dock(st, room, s, o[0], o[1], o[2], o[3], String(kinds[0]), sec, path)
			var tail := _grow(st, r, roles.slice(1), sec, path, dirs)
			if not tail.is_empty():
				return [room] + tail
			_undock(st, room, s, r)
	return []

## Ways on (side or bottom sockets) of template `tp` entered through `ts`.
static func fork_outs(tp: Dictionary, ts: String) -> int:
	var n := 0
	for s: String in tp.socks:
		if s != ts and s[0] in ["R", "B", "L"] and exit_ok(tp, ts, s):
			n += 1
	return n

## Corridors docked one after another ending at `r` (r itself counted), along
## the edges back toward the entry.
static func _corr_run(st: St, r: R) -> int:
	var n := 0
	var cur: R = r
	while cur != null and String(cur.t.kind) == "corr":
		n += 1
		var up: R = null
		for e: Array in st.edges:
			if e[1] == cur:
				up = e[0]
				break
		cur = up
	return n

## BFS on free module cells, moves left/right/down only (a forward trail never
## needs climbing), at most `max_len` cells. Returns the cells or [].
static func _route(st: St, start: Vector2i, side: String, goal: Vector2i, blocked: Dictionary, max_len: int) -> Array:
	var first: Vector2i = start + STEP[side]
	if st.occ.has(first) or blocked.has(first):
		return []
	var prev := { first: null }
	var dist := { first: 1 }
	var q: Array[Vector2i] = [first]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if c == goal:
			var out: Array = []
			var p: Variant = c
			while p != null:
				out.push_front(p)
				p = prev[p]
			return out
		if int(dist[c]) >= max_len:
			continue
		var moves: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]
		shuffle(moves, st.rng)
		for m: Vector2i in moves:
			var n: Vector2i = c + m
			if prev.has(n) or st.occ.has(n) or blocked.has(n):
				continue
			if absi(n.x - goal.x) > 14 or n.y > goal.y:
				continue
			prev[n] = c
			dist[n] = int(dist[c]) + 1
			q.append(n)
	return []

## 1x1 connector template with sockets `socks` (tunnel, drop with a ledge, bend);
## generated, never authored (§3.4 step 4).
static func link_template(socks: Array, mw: int = 16, mh: int = 9) -> Dictionary:
	var g: Array = []
	for r in mh:
		var row := ""
		for x in mw:
			row += "#" if r == 0 or r == mh - 1 or x == 0 or x == mw - 1 else "."
		g.append(row)
	var sides := {}
	for s: String in socks:
		sides[s[0]] = true
	for side: String in sides:
		match side:
			"L":
				for r in range(4, 8):
					g[r] = "D" + (g[r] as String).substr(1)
			"R":
				for r in range(4, 8):
					g[r] = (g[r] as String).substr(0, mw - 1) + "D"
			"T":
				g[0] = (g[0] as String).substr(0, 6) + "DDDD" + (g[0] as String).substr(10)
			"B":
				g[mh - 1] = (g[mh - 1] as String).substr(0, 6) + "DDDD" + (g[mh - 1] as String).substr(10)
	if sides.has("T") and sides.has("B"):
		g[4] = (g[4] as String).substr(0, 2) + "===" + (g[4] as String).substr(5)
	if sides.has("T"):
		# Two-way (owner 2026-11-30): a ladder of one-way planks up to the top hole,
		# each half over the hole so a fall through the other half stays free.
		g[5] = (g[5] as String).substr(0, 8) + "====" + (g[5] as String).substr(12)
		g[2] = (g[2] as String).substr(0, 6) + "==" + (g[2] as String).substr(8)
	# Reach: every opening reaches every other one, up included (two-way rooms).
	var reach := {}
	for a: String in socks:
		var list: Array = []
		for b: String in socks:
			if b != a:
				list.append(b)
		reach[a] = list
	return { "id": "link", "base": "link", "name": "связка", "kind": "link", "w": 1, "h": 1, "weight": 0.0,
		"tier_min": 1, "socks": socks.duplicate(), "reach": reach, "grid": PackedStringArray(g), "mirrored": false }

static func _add_links(st: St, path: Array, a: R, a_sock: String, b: R, b_sock: String) -> void:
	var cells: Array = [a.sock_cell(a_sock)] + path + [b.sock_cell(b_sock)]
	var chain: Array = [a]
	var socks_in: Array = [a_sock]
	var socks_out: Array = []
	for i in range(1, cells.size() - 1):
		var p: Vector2i = cells[i - 1]
		var c: Vector2i = cells[i]
		var n: Vector2i = cells[i + 1]
		var socks: Array = []
		for o: Vector2i in [p, n]:
			var d := o - c
			for side: String in STEP:
				if STEP[side] == d:
					socks.append(side + "0")
		var r := _put(st, R.new(link_template(socks), c.x, c.y, "link", a.sec, "link"))
		r.trail = a.trail.duplicate()
		for s: String in socks:
			r.used[s] = true
		r.entry = socks[0]
		socks_out.append(socks[0])
		socks_in.append(socks[1])
		chain.append(r)
	socks_out.append(b_sock)
	chain.append(b)
	for i in chain.size() - 1:
		st.edges.append([chain[i], chain[i + 1], "link", socks_in[i], socks_out[i]])
	a.used[a_sock] = true
	b.used[b_sock] = true

static func _pick_w(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for k: String in weights:
		total += float(weights[k])
	var r := rng.randf() * total
	for k: String in weights:
		r -= float(weights[k])
		if r < 0.0:
			return k
	return String(weights.keys()[-1])

static func _build(st: St, tier: int) -> bool:
	var rng := st.rng
	var t := st.t
	var entries: Array = []
	for tp: Dictionary in _by_kind(st, ["entry"]):
		if not bool(tp.mirrored):
			entries.append(tp)
	if entries.is_empty():
		st.why = "no entry"
		return false
	st.surface = false
	for tp: Dictionary in st.lib:
		if is_sky(tp):
			st.surface = true
			break
	# LR-4: with a surface library the level starts under the sky.
	if st.surface:
		var sky_e: Array = entries.filter(func(tp: Dictionary) -> bool: return is_sky(tp))
		if not sky_e.is_empty():
			entries = sky_e
	var entry := _put(st, R.new(entries[rng.randi_range(0, entries.size() - 1)], 0, 0, "entry", 0, "main"))
	# Section 1 (surface, heads east); tier 1 is one room shorter (§3.4 step 1).
	var sec0: Array = [["corr"], ["arena", "bridge"], ["corr", "hall"], ["altar"], ["fork"]]
	if int(t.get("sec1_rooms_t1", 2)) < 3 and tier == 1:
		sec0 = [["corr"], ["arena", "bridge", "hall"], ["altar"], ["fork"]]
	# LR-4, TZ §6.6: the surface strip is entry -> corridor -> yard (хутор) ->
	# glade -> shrine -> fork when the library has yards (tier 1 one room shorter).
	if st.surface and not _by_kind(st, ["yard"]).is_empty():
		sec0 = [["corr"], ["yard", "corr"], ["arena", "bridge", "hall"], ["altar"], ["fork"]]
		if int(t.get("sec1_rooms_t1", 2)) < 3 and tier == 1:
			sec0 = [["corr"], ["yard", "arena"], ["altar"], ["fork"]]
	# LR-4: section 1 and fork 1 stay on the surface row (east only).
	var chain := _grow(st, entry, sec0, 0, "main", ["R"] if st.surface else ["R", "B"])
	if chain.is_empty():
		st.why = "section 1"
		return false
	st.reward_rooms = [chain[-2]]
	var fork: R = chain[-1]
	var stages := int(t.get("forks_per_loc", 3))
	var link_max := int(t.get("link_max", 6))
	# LD-3 «Дубовая тропа»: a library with the oak trail rooms (Кощеево царство)
	# always opens the first fork with it: chest on the oak -> hare -> duck.
	var oak := not _by_kind(st, [OAK_STEPS[0]]).is_empty()
	for stage in range(1, stages + 1):
		var trails: Array = []
		var outs: Array = []
		for s: String in fork.free_socks():
			if s[0] in ["R", "B", "L"] and exit_ok(fork.t, fork.entry, s):
				outs.append(s)
		shuffle(outs, rng)
		var want := 3 if rng.randf() < float(t.get("fork_three", 0.45)) else 2
		var oak_ti := -1
		if oak and stage == 1:
			var got_oak := _grow_oak(st, fork, outs, stage)
			if got_oak.is_empty():
				st.why = "oak trail"
				return false
			outs.erase(String(got_oak[0]))
			for q: R in got_oak[1]:
				q.trail = [stage, 0]
			trails.append({ "sock": got_oak[0], "rooms": got_oak[1], "oak": true })
			oak_ti = 0
		# У-1: a trail is one заслон, sometimes two (trail_combat_late from tier 4).
		var combat := int(t.get("trail_combat_t1", 1)) if tier == 1 else (rng.randi_range(1, int(t.get("trail_combat_late", 2))) if tier >= 4 else 1 + rng.randi_range(0, 1))
		var tried := 0
		for s: String in outs:
			if trails.size() == want:
				break
			tried += 1
			var tr := _grow_trail(st, fork, s, stage, combat, trails.size(), want == 3)
			if not tr.is_empty():
				trails.append(tr)
		if trails.size() < 2:
			st.why = "trails st%d %d" % [stage, trails.size()]
			return false
		# Junction below all trails (§3.4 step 4, F7). Three trails may take longer
		# links (link_max_three); if they still do not meet, the third trail is
		# tried again up to three_retry times (GD-03): from the fork's other free
		# sockets, then its own socket with a new layout; then it is dropped and
		# its gate sealed (edge case 2).
		var link3 := int(t.get("link_max_three", link_max))
		var bestc: Array = _place_junction(st, trails, stage, link3 if trails.size() == 3 else link_max)
		# LR-19: short links first; the old lengths (link_max_loose /
		# link_max_three_loose) only when the short ones cannot meet.
		var loose := int(t.get("link_max_loose", link_max))
		var loose3 := int(t.get("link_max_three_loose", link3))
		if bestc.is_empty():
			bestc = _place_junction(st, trails, stage, loose3 if trails.size() == 3 else loose)
		var dropped := false
		if bestc.is_empty() and trails.size() == 3:
			dropped = true
			var again: Array = outs.slice(tried) + [String(trails[2].sock)]
			_drop_trail(st, trails[2])
			trails.resize(2)
			var left := int(t.get("three_retry", 0))
			for s: String in again:
				if left <= 0 or not bestc.is_empty():
					break
				left -= 1
				var tr := _grow_trail(st, fork, s, stage, combat, 2, true)
				if tr.is_empty():
					continue
				trails.append(tr)
				bestc = _place_junction(st, trails, stage, link3)
				if bestc.is_empty():
					_drop_trail(st, tr)
					trails.resize(2)
		if bestc.is_empty() and dropped and trails.size() == 2:
			bestc = _place_junction(st, trails, stage, link_max)
			if bestc.is_empty():
				bestc = _place_junction(st, trails, stage, loose)
		if bestc.is_empty():
			st.why = "junction st%d" % stage
			return false
		var jn := _put(st, R.new(bestc[1], bestc[2], bestc[3], "junction", stage, "main"))
		for p: Array in bestc[4]:
			_add_links(st, p[0], p[1], p[2], jn, p[3])
		var tr_rooms: Array = []
		for tr: Dictionary in trails:
			st.reward_rooms.append((tr.rooms as Array)[-1])
			tr_rooms.append(tr)
		st.forks.append({ "fork": fork, "trails": tr_rooms, "junction": jn, "oak": oak_ti })
		# Common stretch after the junction: descend, then the next fork or the lair gate.
		var roles2: Array = [["shaft", "climb"], ["corr", "hall", "arena"], ["fork"]] if stage < stages else [["shaft"], ["arena", "hall"], ["lairgate"]]
		var lr: Array = ["R", "L"]
		shuffle(lr, rng)
		var nxt := _grow(st, jn, roles2, stage, "main", ["B"] + lr)
		if nxt.is_empty():
			st.why = "after st%d" % stage
			return false
		fork = nxt[-1]
	st.lairgate = fork
	# Side branches (§3.4 step 5): one per section, a second with branch_second.
	var bw: Dictionary = t.get("branch_w", { "nook": 0.35, "secret": 0.25, "gauntlet": 0.2, "climb": 0.2 })
	for sec in range(0, stages + 1):
		var want_b := 2 if rng.randf() < float(t.get("branch_second", 0.4)) else 1
		var done := 0
		var hosts: Array = []
		for r in st.rooms:
			if r.sec == sec and r.path == "main" and not r.role in ["fork", "junction", "lairgate", "link"]:
				hosts.append(r)
		shuffle(hosts, rng)
		for h: R in hosts:
			if done >= want_b:
				break
			for s: String in h.free_socks():
				if not s[0] in ["L", "R", "T"]:
					continue
				# Two-way only: the hero walks from the host's entry to the branch and back.
				if h.entry != "" and not exit_ok(h.t, h.entry, s):
					continue
				# LD-7: the second branch of a section is a depth-2 dead end with a
				# reward at its end (gauntlet or climb, then a nook with a chest).
				var pick := _pick_w(rng, bw if done == 0 else t.get("branch2_w", { "gauntlet": 0.5, "climb": 0.5 }))
				var kinds: Array = [["nook"]]
				match pick:
					"secret":
						kinds = [["secret"]]
					"gauntlet":
						kinds = [["gauntlet"], ["nook"]]
					"climb":
						kinds = [["climb"], ["nook"]]
				if not _grow_branch(st, h, s, kinds, sec).is_empty():
					done += 1
					break
	_add_vaults(st, stages)
	return true

## One trail of fork `fork` through its socket `s` (§3.4 step 3): a first room,
## `combat` fight rooms, the shrine altar; its rooms get trail [stage, idx].
## Returns {sock, rooms} or {} (nothing docked) when no layout fits.
static func _grow_trail(st: St, fork: R, s: String, stage: int, combat: int, idx: int, three: bool = false) -> Dictionary:
	var rng := st.rng
	var roles: Array = []
	# GD-03: a trail of a three-gate fork opens straight into its fight room
	# (one room shorter), so three shrines stay close enough to share a junction.
	for i in (mini(combat, int(st.t.get("trail_combat_three", 1))) - 1 if three else combat):
		roles.append([["arena", "hall", "bridge"][rng.randi_range(0, 2)]])
	roles.append(["altar"])
	var first_kinds: Array = ["shaft", "climb", "hall"] if s[0] in ["L", "R"] else ["shaft", "hall", "arena", "bridge"]
	if three:
		first_kinds = ["hall"] if s[0] in ["L", "R"] else ["hall", "arena"]
	# LR-7: off a surface room sideways the trail goes down through a transition
	# room (cave mouth, well, ravine, barrow, cellar), never straight into a shaft.
	if st.surface and is_sky(fork.t) and s[0] in ["L", "R"] and not _by_kind(st, ["transition"]).is_empty():
		first_kinds = ["transition"]
	var opts := _attach_options(st, fork, s, first_kinds)
	var keys: Array = []
	for o: Array in opts:
		keys.append(rng.randf())
	opts = _sort_by(opts, keys)
	var down := first_kinds == ["transition"]
	# Under a transition the next room is entered from above: a fight room
	# (or a shaft when the trail has no fight room of its own) with a top hole.
	if down and roles[0] == ["altar"]:
		roles.push_front(["hall", "arena", "shaft"])
	for o: Array in opts:
		var r := _dock(st, fork, s, o[0], o[1], o[2], o[3], "trail", stage, "trail")
		if down:
			st.min_y = r.y + 1
		var tail := _grow(st, r, roles, stage, "trail", ["B", "R", "L"] if s[0] != "L" else ["B", "L", "R"])
		st.min_y = -1000000
		if not tail.is_empty():
			var got: Array = [r] + tail.slice(1)
			for q: R in got:
				q.trail = [stage, idx]
			return { "sock": s, "rooms": got }
		_undock(st, fork, s, r)
	return {}

## Seal rooms (artifacts-and-secrets §3.3): seal_min..seal_max dead-end side
## rooms of kind "seal", never in section 0, each of a different seal kind from
## the location's set (st.t.seal_kinds). Uses its own random stream so levels
## without seal templates are exactly as before.
static func _add_vaults(st: St, stages: int) -> void:
	var kinds_all: Array = st.t.get("seal_kinds", [])
	var lo := int(st.t.get("seal_min", 1))
	var hi := int(st.t.get("seal_max", 2))
	if hi <= 0 or kinds_all.is_empty() or _by_kind(st, ["seal"]).is_empty():
		return
	var keep := st.rng
	var keep_lib := st.lib
	var vr := RandomNumberGenerator.new()
	vr.seed = keep.seed * 13 + 5
	st.rng = vr
	var want := vr.randi_range(lo, hi)
	var kinds := kinds_all.duplicate()
	shuffle(kinds, vr)
	var secs: Array = range(1, stages + 1) if stages >= 1 else [0]
	shuffle(secs, vr)
	var done := 0
	var used_secs := {}
	# Pass 0 docks on main-path rooms; when that leaves fewer than seal_min seals,
	# pass 1 also takes trail rooms and a section that has one, so seal_min holds.
	for pass_i in 2:
		if done >= lo:
			break
		done = _vault_pass(st, keep_lib, kinds, secs, want, done, used_secs if pass_i == 0 else {}, vr, pass_i == 1)
	st.lib = keep_lib
	st.rng = keep

static func _vault_pass(st: St, keep_lib: Array, kinds: Array, secs: Array, want: int, done: int, used_secs: Dictionary, vr: RandomNumberGenerator, any_path: bool) -> int:
	var placed_kinds := {}
	for r in st.rooms:
		if String(r.t.kind) == "seal":
			placed_kinds[String(r.t.get("seal", ""))] = true
	for kind: Variant in kinds:
		if done >= want:
			break
		if placed_kinds.has(String(kind)):
			continue
		var lib_k: Array = []
		for tp: Dictionary in keep_lib:
			if String(tp.kind) != "seal" or String(tp.get("seal", "")) == String(kind):
				lib_k.append(tp)
		st.lib = lib_k
		if _by_kind(st, ["seal"]).is_empty():
			continue
		var placed := false
		for sec: int in secs:
			if placed or used_secs.has(sec):
				continue
			var hosts: Array = []
			for r in st.rooms:
				if r.sec == sec and (r.path == "main" or (any_path and r.role != "seal")) and not r.role in ["fork", "junction", "lairgate", "link", "seal"]:
					hosts.append(r)
			shuffle(hosts, vr)
			for h: R in hosts:
				if placed:
					break
				for sk: String in h.free_socks():
					if not sk[0] in ["L", "R"]:
						continue
					if h.entry != "" and not exit_ok(h.t, h.entry, sk):
						continue
					if not _grow_branch(st, h, sk, [["seal"]], sec).is_empty():
						placed = true
						used_secs[sec] = true
						done += 1
						break
	st.lib = keep_lib
	return done

## Junction below all `trails` (§3.4 step 4, F7): the cheapest place where every
## trail's shrine reaches its own top hole through at most `link_max` free
## modules. Returns [cost, tpl, x, y, plan] or [].
static func _place_junction(st: St, trails: Array, stage: int, link_max: int) -> Array:
	var rng := st.rng
	var bottom := -1000000
	var xmin := 1000000
	var xmax := -1000000
	for tr: Dictionary in trails:
		for r: R in tr.rooms:
			bottom = maxi(bottom, r.y + int(r.t.h))
		var alt: R = (tr.rooms as Array)[-1]
		xmin = mini(xmin, alt.x)
		xmax = maxi(xmax, alt.x)
	var cands: Array = []
	for jt: Dictionary in _by_kind(st, ["junction"]):
		for dy in [1, 2, 3, 4]:
			for jx in range(xmin - 6, xmax + 4):
				var jy: int = bottom + dy
				if not _fits(st, jt, jx, jy):
					continue
				var j := _put(st, R.new(jt, jx, jy, "junction", stage, "main"))
				var tops: Array = []
				for s: String in jt.socks:
					if s[0] == "T":
						tops.append(s)
				var plan: Array = []
				var okj := false
				# GD-03: links are planned greedily, so a trail may take the hole or
				# the cells another needs; three trails try every order.
				for order: Array in (ORDERS3 if trails.size() == 3 else [range(trails.size())]):
					plan = _plan_links(st, j, trails, order, tops, link_max)
					okj = not plan.is_empty()
					if okj:
						break
				_remove(st, j)
				if okj:
					var cost := float(dy) + rng.randf()
					for p: Array in plan:
						cost += (p[0] as Array).size()
					cands.append([cost, jt, jx, jy, plan])
	if cands.is_empty():
		return []
	var bestc: Array = cands[0]
	for c: Array in cands:
		if float(c[0]) < float(bestc[0]):
			bestc = c
	return bestc

## Orders in which _place_junction plans the links of three trails.
const ORDERS3: Array = [[0, 1, 2], [1, 0, 2], [2, 0, 1], [0, 2, 1], [1, 2, 0], [2, 1, 0]]

## Links from every trail's shrine (in `order`) to its own top hole of junction
## `j`, each through at most `link_max` free modules, routes never crossing.
## Returns [[path, altar, sock, hole], ...] or [] when one trail cannot reach.
static func _plan_links(st: St, j: R, trails: Array, order: Array, tops: Array, link_max: int) -> Array:
	var blocked := {}
	var plan: Array = []
	var taken := {}
	for ti: int in order:
		var alt: R = (trails[ti].rooms as Array)[-1]
		var best: Array = []
		for e: String in alt.free_socks():
			if not (e[0] in ["B", "R", "L"] and exit_ok(alt.t, alt.entry, e)):
				continue
			for ts: String in tops:
				if taken.has(ts):
					continue
				var gc := j.sock_cell(ts)
				var p := _route(st, alt.sock_cell(e), e[0], Vector2i(gc.x, gc.y - 1), blocked, link_max)
				if not p.is_empty() and (best.is_empty() or p.size() < (best[0] as Array).size()):
					best = [p, alt, e, ts]
		if best.is_empty():
			return []
		plan.append(best)
		taken[best[3]] = true
		for c: Vector2i in best[0]:
			blocked[c] = true
	return plan

## Takes trail `tr` (its rooms, newest first) off the fork again.
static func _drop_trail(st: St, tr: Dictionary) -> void:
	var rooms: Array = (tr.rooms as Array).duplicate()
	rooms.reverse()
	for r: R in rooms:
		for e: Array in st.edges:
			if e[1] == r:
				_undock(st, e[0], e[3], r)
				break

static func _grow_branch(st: St, host: R, s: String, kinds: Array, sec: int) -> Array:
	var opts := _attach_options(st, host, s, kinds[0])
	shuffle(opts, st.rng)
	for o: Array in opts.slice(0, 6):
		var r := _dock(st, host, s, o[0], o[1], o[2], o[3], String((kinds[0] as Array)[0]), sec, "branch")
		# A branch must lead back: from its entry the hero can leave by the same socket
		# (side sockets) or by another one.
		if not _side(r.entry) and (r.t.reach.get(r.entry, []) as Array).is_empty():
			_undock(st, host, s, r)
			continue
		if kinds.size() == 1:
			return [r]
		var tail := _grow(st, r, kinds.slice(1), sec, "branch", ["R", "L", "T", "B"])
		if not tail.is_empty():
			for q: R in tail.slice(1):
				q.path = "branch"
			for e: Array in st.edges:
				if e[1] in tail:
					e[2] = "branch"
			return [r] + tail.slice(1)
		_undock(st, host, s, r)
	return []

static func _side(s: String) -> bool:
	return s != "" and (s[0] == "L" or s[0] == "R")

# ---------------------------------------------------------------- validation (§3.4 step 7)

## Movement graph over (room, socket-entered) states built from the reach tables.
## A side socket can always be walked back through; falling in from the top cannot.
static func _states_from(st: St, conn: Dictionary, start_room: R, start_sock: String) -> Dictionary:
	var seen := {}
	var q: Array = [[start_room, start_sock]]
	seen[_key(start_room, start_sock)] = true
	var qi := 0
	while qi < q.size():
		var cur: Array = q[qi]
		qi += 1
		var r: R = cur[0]
		var e: String = cur[1]
		var outs: Array = []
		for s: String in r.used:
			if e == "P" or s in (r.t.reach.get(e, []) as Array) or (s == e and e != "" and e[0] != "T"):
				outs.append(s)
		for s: String in outs:
			var k := "%d:%s" % [r.i, s]
			if not conn.has(k):
				continue
			var nb: Array = conn[k]
			var key := _key(nb[0], nb[1])
			if not seen.has(key):
				seen[key] = true
				q.append(nb)
	return seen

static func _key(r: R, s: String) -> String:
	return "%d:%s" % [r.i, s]

static func _conn(st: St) -> Dictionary:
	var conn := {}
	for e: Array in st.edges:
		var a: R = e[0]
		var b: R = e[1]
		conn["%d:%s" % [a.i, e[3]]] = [b, e[4]]
		conn["%d:%s" % [b.i, e[4]]] = [a, e[3]]
	return conn

static func _rooms_in(seen: Dictionary) -> Dictionary:
	var out := {}
	for k: String in seen:
		out[int(k.get_slice(":", 0))] = true
	return out

static func _validate(st: St, t: Dictionary) -> bool:
	for i in st.rooms.size():
		st.rooms[i].i = i
	if st.forks.size() != int(t.get("forks_per_loc", 3)):
		st.why = "forks %d" % st.forks.size()
		return false
	var conn := _conn(st)
	var entry: R = st.rooms[0]
	var seen := _states_from(st, conn, entry, "P")
	var reached := _rooms_in(seen)
	if st.lairgate == null or not reached.has(st.lairgate.i):
		st.why = "lair unreachable"
		return false
	for r: R in st.reward_rooms:
		if not reached.has(r.i):
			st.why = "shrine unreachable"
			return false
	# No softlock: from every reachable state the lair gate stays reachable.
	for k: String in seen:
		var r: R = st.rooms[int(k.get_slice(":", 0))]
		if r.path == "branch" or r == st.lairgate:
			continue
		var sub := _rooms_in(_states_from(st, conn, r, k.get_slice(":", 1)))
		if not sub.has(st.lairgate.i):
			st.why = "dead end at %s" % String(r.t.id)
			return false
	# Branches are two-way: from the branch's first room the hero gets back to its host.
	for e: Array in st.edges:
		var b: R = e[1]
		var a: R = e[0]
		if String(e[2]) == "branch" and a.path != "branch":
			var back := _rooms_in(_states_from(st, conn, b, String(e[4])))
			if not back.has(a.i):
				st.why = "one-way branch %s" % String(b.t.id)
				return false
	var top := 1000000
	var low := -1000000
	for r in st.rooms:
		top = mini(top, r.y)
	low = st.lairgate.y + int(st.lairgate.t.h)
	if low - entry.y < int(t.get("depth_min", 20)):
		st.why = "depth %d" % (low - entry.y)
		return false
	# GD-03 / LD-7: a level keeps rooms_min..rooms_max rooms (links counted).
	var nr := st.rooms.size()
	if nr < int(t.get("rooms_min", 0)) or nr > int(t.get("rooms_max", 1000000)):
		st.why = "rooms %d" % nr
		return false
	return true

# ---------------------------------------------------------------- export

static func band_of(r_sec: int, r_path: String) -> int:
	return clampi(r_sec - (1 if r_path == "trail" or (r_path == "link") else 0), 0, 2)

## LR-3: depth band of a room by where it stands, not by its section:
## 0 "поверхность" = the room's top is on the top module row (y <= 0) and it is
## at most band0_rows modules tall below it; 2 "глубь" = its top is at or below
## band_deep_frac of the level's depth (`bottom` = lowest room edge, modules,
## entry row = 0); 1 "под корнями" otherwise. Pure.
static func depth_band(y: int, h: int, bottom: int, t: Dictionary) -> int:
	if y <= 0 and y + h <= int(t.get("band0_rows", 2)):
		return 0
	if float(y) >= float(bottom) * float(t.get("band_deep_frac", 0.6)):
		return 2
	return 1

## Depth band of a room by the module row of its floor (sign-off §2.6: the
## mobs stand on the floor): 0 while the floor row is above band0_rows, 2 from
## band_deep_frac of the level's depth. Pure.
static func floor_band(y: int, h: int, bottom: int, t: Dictionary) -> int:
	var fy := y + h - 1
	if fy < int(t.get("band0_rows", 2)):
		return 0
	if float(fy) >= float(bottom) * float(t.get("band_deep_frac", 0.6)):
		return 2
	return 1

## Plain-data level: rooms [{i, id, kind, x, y, w, h (modules, origin at the
## level's top-left module), role, sec, path, band, used, entry, trail, sealed}],
## edges [[a, b, kind, sock_a, sock_b]], forks [{room, junction, trails: [{sock,
## rooms, shrine}]}], shrines (in order of the run: section 1, then fork trails),
## entry, lairgate, cols / rows (cells), grid (PackedStringArray of the whole
## level, markers removed, used sockets open, unused sealed), marks [{ch, c
## (Vector2i cell), room}], packs [{room, c, size, k, trail, elites}], chests
## [{c, rich, room}], walls [{c0, c1, room}] (S cells), knight {room, c} or {}.
static func _export(st: St, lib: Dictionary, tier: int, t: Dictionary, opts: Dictionary) -> Dictionary:
	var mw := int(lib.get("module_w", 16))
	var mh := int(lib.get("module_h", 9))
	var minx := 1000000
	var miny := 1000000
	var maxx := -1000000
	var maxy := -1000000
	for r in st.rooms:
		minx = mini(minx, r.x)
		miny = mini(miny, r.y)
		maxx = maxi(maxx, r.x + int(r.t.w))
		maxy = maxi(maxy, r.y + int(r.t.h))
	# One solid module of border all around (edge case 13: solid earth past the frame).
	var ox := -minx + 1
	var oy := -miny + 1
	var mcols := maxx - minx + 2
	var mrows := maxy - miny + 2
	var cols := mcols * mw
	var rows := mrows * mh
	var grid: Array[PackedByteArray] = []
	for y in rows:
		var row := PackedByteArray()
		row.resize(cols)
		row.fill(35)  # "#"
		grid.append(row)
	var rooms: Array = []
	var marks: Array = []
	for r in st.rooms:
		var rx := (r.x + ox) * mw
		var ry := (r.y + oy) * mh
		var g: PackedStringArray = r.t.grid
		for y in g.size():
			var line := g[y]
			for x in line.length():
				var ch := line[x]
				var c := Vector2i(rx + x, ry + y)
				if ch == "D":
					ch = "D"
				elif MARKS.contains(ch):
					marks.append({ "ch": ch, "c": c, "room": r.i })
					ch = "."
				elif ch == "B":
					marks.append({ "ch": "B", "c": c, "room": r.i })
				grid[c.y][c.x] = ch.unicode_at(0)
		# Open the used sockets, seal the rest (§3.2: sealed with solid earth).
		for s: String in r.t.socks:
			var open := r.used.has(s)
			for c in socket_cells(r, s, mw, mh, ox, oy):
				grid[c.y][c.x] = 46 if open else 35
		var sealed: Array = []
		for s: String in r.t.socks:
			if not r.used.has(s):
				sealed.append(s)
		rooms.append({ "i": r.i, "id": String(r.t.id), "name": String(r.t.get("name", "")), "kind": String(r.t.kind), "seal": String(r.t.get("seal", "")),
			"x": r.x + ox, "y": r.y + oy, "w": int(r.t.w), "h": int(r.t.h), "role": r.role, "sec": r.sec, "path": r.path,
			"band": depth_band(r.y, int(r.t.h), maxy, t), "floor_band": floor_band(r.y, int(r.t.h), maxy, t), "used": r.used.keys(), "entry": r.entry, "trail": r.trail.duplicate(), "sealed": sealed,
			"landmark": is_landmark(r.t), "sky": is_sky(r.t), "sky_rows": int(r.t.get("sky_rows", 0)) if is_sky(r.t) else 0,
			"tags": (r.t.get("tags", []) as Array).duplicate() })
	if st.surface:
		_open_sky(grid, rooms, mw, mh, cols)
	if bool(t.get("sink_water", true)):
		sink_water(grid)
	if bool(t.get("merge_links", true)):
		_merge_links(grid, rooms, mw, mh)
	var out_grid := PackedStringArray()
	for row in grid:
		out_grid.append(row.get_string_from_ascii())
	var edges: Array = []
	for e: Array in st.edges:
		edges.append([(e[0] as R).i, (e[1] as R).i, e[2], e[3], e[4]])
	var forks: Array = []
	for f: Dictionary in st.forks:
		var trails: Array = []
		for tr: Dictionary in f.trails:
			var ids: Array = []
			for q: R in tr.rooms:
				ids.append(q.i)
			trails.append({ "sock": tr.sock, "rooms": ids, "shrine": ids[-1], "oak": bool(tr.get("oak", false)) })
		forks.append({ "room": (f.fork as R).i, "junction": (f.junction as R).i, "trails": trails, "oak": int(f.get("oak", -1)) })
	var shrines: Array = []
	for r: R in st.reward_rooms:
		shrines.append(r.i)
	var out := { "ok": true, "tier": tier, "cell": int(lib.get("cell", 40)), "module_w": mw, "module_h": mh,
		"cols": cols, "rows": rows, "mcols": mcols, "mrows": mrows, "grid": out_grid, "rooms": rooms, "edges": edges,
		"forks": forks, "shrines": shrines, "entry": 0, "lairgate": st.lairgate.i, "marks": marks, "oak_fork": -1 }
	for fi in forks.size():
		if int(forks[fi].oak) >= 0:
			out.oak_fork = fi
	_fill(st, out, tier, t, opts)
	return out

## LR-2 / LR-5: over the surface there is only sky. The level's top border
## module becomes air (".") except its outermost `edge` columns, so the open
## tops of the sky rooms below show the sky. Rooms keep their own cells: a sky
## template is drawn open at the top, a closed room or an empty module on the
## surface row reads as a hill. A sky template never lets the hero stand within
## 4 rows of its top (tools/level-proto/room_kit.py checks it), so nothing
## above the rooms can be walked.
static func _open_sky(grid: Array, rooms: Array, mw: int, mh: int, cols: int) -> void:
	var edge := 2
	for y in mh:
		for x in range(edge, cols - edge):
			grid[y][x] = 46

## Standing water lies in a dip, not on the floor (owner's note 2026-11-30): a
## `~` cell on the floor (solid under it, and solid under that) sinks one row:
## the cell becomes air and the floor cell under it becomes water, so the pool
## is a one-cell hollow with the dry floor as its banks. Rows of bytes. Pure.
static func sink_water(grid: Array) -> void:
	for y in range(grid.size() - 3, -1, -1):
		var row: PackedByteArray = grid[y]
		for x in row.size():
			if row[x] == 126 and grid[y + 1][x] == 35 and grid[y + 2][x] == 35:
				grid[y][x] = 46
				grid[y + 1][x] = 126

## LR-19 (TZ §6.5 в): links joined to each other become one generated passage:
## side by side -> a burrow (the double wall opens above the floor), one over
## the other -> a crawl shaft (the floor between them opens across the module),
## 2x2 and more -> a grotto. Only links joined by a used socket merge, so two
## trails' links that merely touch stay apart. Every link gets "link_group",
## the index of its passage (the probe counts passages, not modules).
static func _merge_links(grid: Array, rooms: Array, mw: int, mh: int) -> void:
	var at := {}
	var parent := {}
	for r: Dictionary in rooms:
		if String(r.kind) == "link":
			at[Vector2i(int(r.x), int(r.y))] = r
			parent[int(r.i)] = int(r.i)
	var find := func(i: int) -> int:
		var k := i
		while int(parent[k]) != k:
			k = int(parent[k])
		return k
	for m: Vector2i in at:
		var a: Dictionary = at[m]
		var used: Array = a.used
		if at.has(m + Vector2i(1, 0)) and "R0" in used and "L0" in ((at[m + Vector2i(1, 0)] as Dictionary).used as Array):
			var x1 := (m.x + 1) * mw
			for y in range(m.y * mh + 1, m.y * mh + mh - 1):
				grid[y][x1 - 1] = 46
				grid[y][x1] = 46
			parent[find.call(int((at[m + Vector2i(1, 0)] as Dictionary).i))] = find.call(int(a.i))
		if at.has(m + Vector2i(0, 1)) and "B0" in used and "T0" in ((at[m + Vector2i(0, 1)] as Dictionary).used as Array):
			var y1 := (m.y + 1) * mh
			for x in range(m.x * mw + 1, m.x * mw + mw - 1):
				# The upper floor turns into one-way planks (the hole stays open) so
				# the merged shaft can be climbed back up to the upper doors.
				var lx := x - m.x * mw
				grid[y1 - 1][x] = 46 if lx >= 6 and lx < 10 else 61
				grid[y1][x] = 46
			parent[find.call(int((at[m + Vector2i(0, 1)] as Dictionary).i))] = find.call(int(a.i))
	for m: Vector2i in at:
		var r: Dictionary = at[m]
		r["link_group"] = find.call(int(r.i))

## Cells of socket `s` of room `r` in level cells (the 4-cell opening).
static func socket_cells(r: R, s: String, mw: int, mh: int, ox: int, oy: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var k := int(s.substr(1))
	var rx := (r.x + ox) * mw
	var ry := (r.y + oy) * mh
	match s[0]:
		"L":
			for y in range(k * mh + 4, k * mh + 8):
				out.append(Vector2i(rx, ry + y))
		"R":
			for y in range(k * mh + 4, k * mh + 8):
				out.append(Vector2i(rx + int(r.t.w) * mw - 1, ry + y))
		"T":
			for x in range(k * mw + 6, k * mw + 10):
				out.append(Vector2i(rx + x, ry))
		"B":
			for x in range(k * mw + 6, k * mw + 10):
				out.append(Vector2i(rx + x, ry + int(r.t.h) * mh - 1))
	return out

## Index of the pack of the first combat room (lowest k, then lowest room index,
## then the first in order), -1 when there are no packs. Pure.
static func first_combat_pack(packs: Array) -> int:
	# LR-16 / sign-off §2.4: the first elite goes to a skirmish room of 3-4
	# mobs in all (re-review: the room's sum, not one pack), to a pack of 3+
	# that is no lone spot (ambush, mini-scene); failing that any pack of 3+
	# with no spot; any first pack when the level has none.
	var room_n := {}
	for p: Dictionary in packs:
		room_n[int(p.room)] = int(room_n.get(int(p.room), 0)) + int(p.get("size", 0))
	for pass_i in 3:
		var best := -1
		for i in packs.size():
			var p: Dictionary = packs[i]
			var plain := int(p.get("size", 0)) >= 3 and String(p.get("spot", "")) == ""
			var n := int(room_n[int(p.room)])
			if pass_i == 0 and not (plain and n >= 3 and n <= 4):
				continue
			if pass_i == 1 and not plain:
				continue
			if best < 0 or int(p.k) < int(packs[best].k) or (int(p.k) == int(packs[best].k) and int(p.room) < int(packs[best].room)):
				best = i
		if best >= 0:
			return best
	return -1

## Step 6: packs on E by F4.3 / F5, chests on C, breakable walls on S, the knight.
static func _fill(st: St, out: Dictionary, tier: int, t: Dictionary, opts: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = st.rng.seed * 31 + 7
	var by_room := {}
	for m: Dictionary in out.marks:
		var ri := int(m.room)
		if not by_room.has(ri):
			by_room[ri] = []
		(by_room[ri] as Array).append(m)
	var packs: Array = []
	var chests: Array = []
	var cmarks: Array = []
	var budget_max := int(t.get("trail_budget_base", 6)) + int(t.get("trail_budget_tier", 2)) * (tier - 1)
	var trail_sum := {}
	var by_rows := t.has("room_mobs")
	if by_rows:
		stage_roles(out)  # the mob rows read the stage (zaslon / elite)
	var fight_n := 0
	for room: Dictionary in out.rooms:
		var ri := int(room.i)
		var k := 1 if int(room.sec) == 0 else int(room.sec) + 1
		var tkey := str(room.trail) if not (room.trail as Array).is_empty() else "room%d" % ri
		if by_rows:
			var made := _room_mobs(room, by_room.get(ri, []), out, tier, k, t, rng, fight_n, opts)
			if not made.is_empty():
				fight_n += 1
			for pk: Dictionary in made:
				var used := int(trail_sum.get(tkey, 0))
				if used + int(pk.size) > budget_max:
					pk.size = budget_max - used
					if int(pk.size) < 1:
						continue
				trail_sum[tkey] = used + int(pk.size)
				pk["trail"] = room.trail
				packs.append(pk)
		for m: Dictionary in by_room.get(ri, []):
			match String(m.ch):
				"E":
					if by_rows:
						continue  # LR-12: made by _room_mobs above
					var size := 2 if tier == 1 and k == 1 else clampi(RoomGen.pack_base(k, tier) + rng.randi_range(0, 1), 2, 8)
					# F5: the trail's packs share trail_budget_max; the pack that overflows
					# is cut (not below 2), markers past the budget stay empty.
					var used := int(trail_sum.get(tkey, 0))
					if used + size > budget_max:
						size = budget_max - used
						if size < 2:
							continue
					trail_sum[tkey] = used + size
					var elites: Array = []
					if bool(opts.get("elites_ok", false)):
						for j in size:
							if elites.size() < int(t.get("elite_max", 2)) and rng.randf() < float(t.get("elite_chance", 0.18)) * 0.5:
								elites.append(j)
					packs.append({ "room": ri, "c": m.c, "size": size, "k": k, "trail": room.trail, "elites": elites })
				"V":
					chests.append({ "c": m.c, "rich": true, "room": ri, "vault": true })
				"C":
					# Loot-and-chests §3.7: ChestPlacement keeps or drops the mark by
					# its room; the old chest_chance draw stays so the stream is unchanged.
					var free := String(room.kind) in ["secret", "nook"]
					cmarks.append({ "c": m.c, "room": ri, "roll": 0.0 if free else rng.randf() })
	# LR-20 (rhythm §6.6): after a fight of 5+ (6+ on tier 5) the next room on
	# the way is no such fight; its packs are trimmed under the bar.
	if by_rows:
		rhythm_trim(out, packs, int(t.get("rhythm_big", 5)) + (1 if tier >= 5 else 0), int(t.get("rhythm_calm", 2)), int(t.get("rhythm_streak", 2)))
	# Sign-off §2.7: flyers in at most flyer_room_share of the fight rooms; the F
	# marks of the other rooms are dropped (rooms without a fight keep none).
	if by_rows:
		_cap_flyers(out, packs, float(t.get("flyer_room_share", 0.35)), rng)
	# The placement rules come in `t` (RunDirector.level_params, with_tables) so a
	# build on a worker thread reads no Tune table; a bare call still works.
	var placement: Variant = t.get("chest_placement")
	if not placement is Dictionary:
		placement = Tune.table("loot").get("placement", {})
	chests.append_array(ChestPlacement.place(out, cmarks, packs, placement))
	# Витки law 6 (navi-turns.md §3.5): the first combat room of the location holds
	# a guaranteed elite: the first member of its first pack (lowest k, then room).
	if bool(opts.get("first_elite", false)):
		var fp := first_combat_pack(packs)
		if fp >= 0 and (packs[fp].elites as Array).is_empty():
			packs[fp].elites = [0]
	# Breakable walls: one per run of S cells (a column in the secret template).
	var walls: Array = []
	var grid: PackedStringArray = out.grid
	var seen := {}
	for y in grid.size():
		var line := grid[y]
		var x := line.find("S")
		while x >= 0:
			var c := Vector2i(x, y)
			if not seen.has(c):
				var y1 := y
				while y1 + 1 < grid.size() and grid[y1 + 1][x] == "S":
					y1 += 1
				for yy in range(y, y1 + 1):
					seen[Vector2i(x, yy)] = true
				walls.append({ "c0": c, "c1": Vector2i(x, y1), "room": _room_at(out, c) })
			x = line.find("S", x + 1)
	# Seals (artifacts-and-secrets §3.3): one per seal room: Z (where the hero
	# stands), X barrier cells, W future-bridge cells, O hook point.
	var seals: Array = []
	for room: Dictionary in out.rooms:
		if String(room.kind) != "seal":
			continue
		var ri := int(room.i)
		var sl := { "room": ri, "kind": String(room.get("seal", "")), "z": Vector2i(-1, -1), "o": Vector2i(-1, -1), "x": [], "wc": [] }
		for m: Dictionary in by_room.get(ri, []):
			match String(m.ch):
				"Z":
					sl.z = m.c
				"O":
					sl.o = m.c
		var x0 := int(room.x) * int(out.module_w)
		var y0 := int(room.y) * int(out.module_h)
		for y in range(y0, y0 + int(room.h) * int(out.module_h)):
			for x in range(x0, x0 + int(room.w) * int(out.module_w)):
				var ch := grid[y][x]
				if ch == "X":
					(sl.x as Array).append(Vector2i(x, y))
				elif ch == "W":
					(sl.wc as Array).append(Vector2i(x, y))
		seals.append(sl)
	# Knight (room-generation §3.6, level-structure §3.1): one per location, on the K
	# of a trail arena (else on a trail pack spot) of fork f, rolled f = 1..n with
	# knight_door, surely on the last fork.
	var knight := {}
	if bool(opts.get("knight", false)) and not (out.forks as Array).is_empty():
		var nf := (out.forks as Array).size()
		for fi in nf:
			if fi < nf - 1 and rng.randf() >= float(t.get("knight_door", 0.35)):
				continue
			var f: Dictionary = out.forks[fi]
			var tr: Dictionary = f.trails[rng.randi_range(0, (f.trails as Array).size() - 1)]
			for ri: int in tr.rooms:
				for m: Dictionary in by_room.get(ri, []):
					if String(m.ch) == "K" and knight.is_empty():
						knight = { "room": ri, "c": m.c, "fork": fi, "trail": (f.trails as Array).find(tr) }
			if knight.is_empty():
				for p: Dictionary in packs:
					if int(p.room) in tr.rooms and knight.is_empty():
						knight = { "room": int(p.room), "c": p.c, "fork": fi, "trail": (f.trails as Array).find(tr) }
			if not knight.is_empty():
				break
	out.packs = packs
	out.chests = chests
	out.walls = walls
	out.seals = seals
	out.knight = knight
	out.elites_ok = bool(opts.get("elites_ok", false))
	stage_roles(out)
	out.encounters = assign_encounters(out, t, tier, st.rng.seed * 53 + 11)

## LR-12 (game-designer sign-off 2026-11-30 §3): the level.room_mobs row of
## `room`: the stage first (zaslon, elite), then the room: a room with only
## mini-scene marks is "mini", a yard "khutor", shafts and climbs "shaft", an
## open corridor "open", else its kind (corr when the kind has no row). Pure.
static func mob_row(room: Dictionary, chs: Array, t: Dictionary) -> String:
	var rows: Dictionary = t.get("room_mobs", {})
	var stage := String(room.get("stage", ""))
	if stage in ["zaslon", "elite"] and rows.has(stage):
		return stage
	var only_m := not chs.is_empty()
	for ch: String in chs:
		if ch != "m":
			only_m = false
	if only_m:
		return "mini"
	var kind := String(room.kind)
	match kind:
		"yard":
			return "khutor"
		"shaft", "climb", "transition":
			return "shaft"
		"corr":
			return "open" if bool(room.get("sky", false)) else "corr"
	return kind if rows.has(kind) else "corr"

## [low, high] mobs of row `row` in depth band `band` (0 surface, 1 roots,
## 2 deep; the nearest band the row has) with the tier shift (not for the fixed
## rows), clamped to room_mobs_floor..room_mobs_cap. Pure.
static func mob_range(row: String, band: int, tier: int, t: Dictionary) -> Vector2i:
	var r: Dictionary = (t.get("room_mobs", {}) as Dictionary).get(row, {})
	var names: Array[String] = ["surface", "roots", "deep"]
	var pair: Array = []
	for d in [0, -1, 1, -2, 2]:
		var b := clampi(band + int(d), 0, 2)
		if r.has(names[b]):
			pair = r[names[b]]
			break
	if pair.size() < 2:
		return Vector2i(0, 0)
	var lo := int(pair[0])
	var hi := int(pair[1])
	if not row in (t.get("room_mobs_fixed", []) as Array):
		var sh: Array = (t.get("room_mobs_tier", {}) as Dictionary).get(str(tier), [0, 0])
		lo += int(sh[0])
		hi += int(sh[1])
		lo = maxi(lo, int(t.get("room_mobs_floor", 2)))
	hi = mini(hi, int(t.get("room_mobs_cap", 10)))
	return Vector2i(mini(lo, hi), hi)

## LR-10 / LR-12 / LR-13: the packs of one room. N mobs are rolled from the
## room's row; the lone marks take theirs first (e and N one each, A 1-3, m
## 1-2), the rest is split over the E marks (at most pack_point_max a point,
## a pack of pack_split_at or more on two points). Each lone mark is a pack
## with "spot" = its letter (the World places it: N an archer, A hidden, m
## asleep). An ambush is a plain e in a room of 5+ mobs and on tier 1 in the
## first two fight rooms (a mini-scene there). Marks too close to the door
## the hero comes in by are moved away (entry_gap cells). Elites only in E
## packs, one a room (two in the elite fight).
static func _room_mobs(room: Dictionary, marks: Array, out: Dictionary, tier: int, k: int, t: Dictionary,
		rng: RandomNumberGenerator, fight_n: int, opts: Dictionary) -> Array:
	var es: Array = []
	var lone: Array = []
	var chs: Array = []
	for m: Dictionary in marks:
		var ch := String(m.ch)
		if ch == "E":
			es.append(m)
			chs.append(ch)
		elif ch in ["e", "N", "A", "m"]:
			lone.append(m)
			chs.append(ch)
	if chs.is_empty():
		return []
	var row := mob_row(room, chs, t)
	var rg := mob_range(row, int(room.get("floor_band", room.get("band", 1))), tier, t)
	var n := rng.randi_range(rg.x, rg.y)
	var res: Array = []
	var gap_cells := int(t.get("entry_gap", 8))
	for m: Dictionary in lone:
		if n <= 0:
			break
		var ch := String(m.ch)
		var size := 1
		if ch == "A":
			if n >= 5:
				ch = "e"
			elif tier == 1 and fight_n < 2:
				ch = "m"
			else:
				size = mini(rng.randi_range(1, 3), n)
		if ch == "m":
			size = mini(rng.randi_range(1, 2), n)
		var c := entry_shift(out, room, m.c, gap_cells + (4 if ch == "N" else 0))
		if near_entry(out, room, c, gap_cells):
			continue  # the floor ends by the door: its mobs go to the packs
		n -= size
		res.append({ "room": int(room.i), "c": c, "size": size, "k": k, "elites": [], "spot": ch })
	if not es.is_empty() and n > 0:
		var per := int(t.get("pack_point_max", 4))
		var split := int(t.get("pack_split_at", 4))
		var pts: Array = []
		for m: Dictionary in es:
			var c := entry_shift(out, room, m.c, gap_cells)
			if not near_entry(out, room, c, gap_cells):
				pts.append(c)
		if pts.is_empty():
			# Every E is by the door: the pack stands on the one farthest from it.
			var door_x := int(room.x) * int(out.module_w)
			if String(room.get("entry", "")).begins_with("R"):
				door_x += int(room.w) * int(out.module_w) - 1
			for m: Dictionary in es:
				var c2 := entry_shift(out, room, m.c, gap_cells)
				if pts.is_empty() or absi(c2.x - door_x) > absi((pts[0] as Vector2i).x - door_x):
					pts = [c2]
		# One E and a big pack: the second point stands 6 cells further from the door.
		if pts.size() == 1 and n >= split:
			var p2 := _second_point(out, room, pts[0])
			if p2.x >= 0:
				pts.append(p2)
		var left := n
		var sizes: Array = []
		for i in pts.size():
			var share := ceili(float(left) / float(pts.size() - i))
			share = mini(share, per)
			sizes.append(share)
			left -= share
		var elite_cap := 2 if String(room.get("stage", "")) == "elite" else 1
		var elites_n := 0
		for i in pts.size():
			if int(sizes[i]) <= 0:
				continue
			var elites: Array = []
			if bool(opts.get("elites_ok", false)):
				for j in int(sizes[i]):
					if elites_n < elite_cap and elites.size() < int(t.get("elite_max", 2)) and rng.randf() < float(t.get("elite_chance", 0.18)) * 0.5:
						elites.append(j)
						elites_n += 1
			res.append({ "room": int(room.i), "c": pts[i], "size": int(sizes[i]), "k": k, "elites": elites, "spot": "" })
	return res

## LR-20 (§6.6): walks the level's edges from the entry (links passed
## through). A room that follows a fight of `big`+ mobs, or follows
## `streak_max` fights in a row (a fight = 3+ mobs), is made calm: its packs
## are cut (plain E packs largest first, then lone spots, never below 1 a
## pack) to `calm` mobs, so it reads as a breather or a mini-scene. Pure on
## `packs`.
static func rhythm_trim(out: Dictionary, packs: Array, big: int, calm: int = 2, streak_max: int = 2) -> void:
	var total := {}
	for p: Dictionary in packs:
		total[int(p.room)] = int(total.get(int(p.room), 0)) + int(p.size)
	var kids := {}
	for e: Array in out.get("edges", []):
		var a := int(e[0])
		if not kids.has(a):
			kids[a] = []
		(kids[a] as Array).append(int(e[1]))
	var rooms: Array = out.rooms
	var streak := { 0: 1 if int(total.get(0, 0)) >= 3 else 0 }
	var seen := {}
	var queue: Array = [0]
	while not queue.is_empty():
		var a: int = queue.pop_front()
		if seen.has(a):
			continue
		seen[a] = true
		# the next rooms that are not links
		var nxt: Array = []
		var stack: Array = (kids.get(a, []) as Array).duplicate()
		while not stack.is_empty():
			var b: int = stack.pop_back()
			if b < rooms.size() and String((rooms[b] as Dictionary).kind) == "link":
				stack.append_array(kids.get(b, []))
			else:
				nxt.append(b)
		for b: int in nxt:
			if seen.has(b):
				continue
			if (int(total.get(a, 0)) >= big or int(streak.get(a, 0)) >= streak_max) and int(total.get(b, 0)) > calm:
				total[b] = _cut_room(packs, b, int(total[b]) - calm)
			streak[b] = int(streak.get(a, 0)) + 1 if int(total.get(b, 0)) >= 3 else 0
			queue.append(b)

## Takes up to `over` mobs off room `ri`'s packs (plain packs largest first,
## then lone spots; each keeps 1); returns the room's new total.
static func _cut_room(packs: Array, ri: int, over: int) -> int:
	var mine: Array = packs.filter(func(p: Dictionary) -> bool: return int(p.room) == ri)
	mine.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var xs := String(x.get("spot", "")) != ""
		var ys := String(y.get("spot", "")) != ""
		return (not xs and ys) or (xs == ys and int(x.size) > int(y.size)))
	for p: Dictionary in mine:
		if over <= 0:
			break
		var cut := mini(over, int(p.size) - 1)
		p.size = int(p.size) - cut
		p.elites = (p.get("elites", []) as Array).filter(func(j: int) -> bool: return j < int(p.size))
		over -= cut
	var n := 0
	for p: Dictionary in mine:
		n += int(p.size)
	return n

## Drops F marks so that at most `share` of the fight rooms (rooms with a pack)
## hold a flyer; the rooms kept are picked at random. Marks of rooms without a
## pack go too (a flyer alone is no fight room).
static func _cap_flyers(out: Dictionary, packs: Array, share: float, rng: RandomNumberGenerator) -> void:
	var fight := {}
	for p: Dictionary in packs:
		fight[int(p.room)] = true
	var with_f: Array = []
	for m: Dictionary in out.marks:
		if String(m.ch) == "F" and fight.has(int(m.room)) and not int(m.room) in with_f:
			with_f.append(int(m.room))
	shuffle(with_f, rng)
	var keep := {}
	var n := roundi(float(fight.size()) * share)
	for i in mini(n, with_f.size()):
		keep[with_f[i]] = true
	out.marks = (out.marks as Array).filter(func(m: Dictionary) -> bool: return String(m.ch) != "F" or keep.has(int(m.room)))

## LR-13: cell `c` of `room` moved along its floor so it stands at least
## `gap` cells from the room's entry door (the socket the main way comes in
## by); unchanged when the floor there does not reach, or the door is not on
## that floor's side. Pure.
static func entry_shift(out: Dictionary, room: Dictionary, c: Vector2i, gap: int) -> Vector2i:
	var ent := String(room.get("entry", ""))
	if ent == "" or not ent[0] in ["L", "R"]:
		return c
	var mw := int(out.module_w)
	var mh := int(out.module_h)
	var x0 := int(room.x) * mw
	var y0 := int(room.y) * mh
	var dx := x0 if ent[0] == "L" else x0 + int(room.w) * mw - 1
	var dy := y0 + int(ent.substr(1)) * mh + 7
	if absi(c.x - dx) >= gap or absi(c.y - dy) > 4:
		return c
	var dir := 1 if ent[0] == "L" else -1
	var grid: PackedStringArray = out.grid
	var x := c.x
	while absi(x - dx) < gap:
		var nx := x + dir
		if nx <= x0 or nx >= x0 + int(room.w) * mw - 1:
			return c
		if not _floor_cell(grid, nx, c.y):
			return Vector2i(x, c.y) if absi(x - dx) >= 4 else c
		x = nx
	return Vector2i(x, c.y)

## True when cell `c` stands on the floor of `room`'s entry door (within 4
## rows of it) closer than `gap` cells to the door. Pure.
static func near_entry(out: Dictionary, room: Dictionary, c: Vector2i, gap: int) -> bool:
	var ent := String(room.get("entry", ""))
	if ent == "" or not ent[0] in ["L", "R"]:
		return false
	var mw := int(out.module_w)
	var dx := int(room.x) * mw if ent[0] == "L" else (int(room.x) + int(room.w)) * mw - 1
	var dy := (int(room.y) + int(ent.substr(1))) * int(out.module_h) + 7
	return absi(c.y - dy) <= 4 and absi(c.x - dx) < gap

## A second pack point on the floor of `c`, 6 cells further from the room's
## entry; (-1, -1) when the floor does not go on that far. Pure.
static func _second_point(out: Dictionary, room: Dictionary, c: Vector2i) -> Vector2i:
	var ent := String(room.get("entry", ""))
	var dir := -1 if ent.begins_with("R") else 1
	var grid: PackedStringArray = out.grid
	var x := c.x
	for i in 6:
		if not _floor_cell(grid, x + dir, c.y):
			return Vector2i(-1, -1)
		x += dir
	return Vector2i(x, c.y)

## True when a mob can stand in cell (x, y): air with solid or a plank under it.
static func _floor_cell(grid: PackedStringArray, x: int, y: int) -> bool:
	if y < 0 or y + 1 >= grid.size() or x < 0 or x >= grid[y].length():
		return false
	var below := grid[y + 1][x]
	return grid[y][x] == "." and (below == "#" or below == "=" or below == "r" or below == "B" or below == "R")

## Kinds a заслон (stage zaslon / elite) may stand in, best first.
const ZASLON_KINDS: Array[String] = ["arena", "hall", "bridge", "yard", "corr"]

## Stage roles of the level's rooms (redesign plan У-1: «вход → заслон →
## переход → развилка → заслон → святилище → элитный заслон → логово»), set as
## room.stage: entry, zaslon (the first fight room of section 1 and of every
## trail), elite (the fight room of the last stretch before the lair gate),
## fight (other rooms with packs), fork, shrine (altar), transit (corridors,
## shafts, junctions, links), lair (the lair gate), side (branches). Pure.
static func stage_roles(out: Dictionary) -> void:
	var nf := (out.get("forks", []) as Array).size()
	var has_e := {}
	var has_pack := {}
	for m: Dictionary in out.get("marks", []):
		if String(m.ch) == "E":
			has_pack[int(m.room)] = true
		# LR-10: any enemy mark makes a fight room (packs and the lone e N A m).
		if String(m.ch) in ["E", "e", "N", "A", "m"]:
			has_e[int(m.room)] = true
	# Best room per group: by ZASLON_KINDS order (arena first, a corridor last),
	# then the earliest; only rooms with pack markers.
	var best := {}
	for room: Dictionary in out.rooms:
		var ri := int(room.i)
		var pri := ZASLON_KINDS.find(String(room.kind))
		if pri < 0 or not has_e.has(ri):
			continue
		var key := ""
		if String(room.path) == "main" and int(room.sec) == 0:
			key = "sec0"
		elif String(room.path) == "trail":
			key = "trail" + str(room.trail)
		elif String(room.path) == "main" and int(room.sec) == nf:
			key = "elite"
		if key == "":
			continue
		# A room with a pack spot is the better заслон (its waves stand on E).
		var score := pri * 1000 + ri + (0 if has_pack.has(ri) else 100000)
		if not best.has(key) or score < int((best[key] as Array)[0]):
			best[key] = [score, ri]
	var first_sec0 := int((best.get("sec0", [0, -1]) as Array)[1])
	var elite := int((best.get("elite", [0, -1]) as Array)[1])
	var trail_first := {}
	for key: String in best:
		if key.begins_with("trail"):
			trail_first[key] = int((best[key] as Array)[1])
	for room: Dictionary in out.rooms:
		var ri := int(room.i)
		var stage := "transit"
		match String(room.kind):
			"entry":
				stage = "entry"
			"fork":
				stage = "fork"
			"altar":
				stage = "shrine"
			"lairgate":
				stage = "lair"
			"nook", "secret", "gauntlet", "seal":
				stage = "side"
		if String(room.path) == "branch":
			stage = "side"
		elif ri == first_sec0 or trail_first.values().has(ri):
			stage = "zaslon"
		elif ri == elite:
			stage = "elite"
		elif stage == "transit" and has_e.has(ri):
			stage = "fight"
		room.stage = stage

## Encounters of the level (redesign plan У-2): the first заслон of section 1
## and the elite arena always hold one; a trail's заслон holds one with
## encounters.json per_tier.trail_chance[tier-1]. `t.encounters` = the
## encounters table (with_encounters()); without it, none. Own random stream
## (`rseed`), so the layout and packs are the same with or without them.
## Returns [{room, id, kind, stage, k, marks}] (marks = the room's E cells).
static func assign_encounters(out: Dictionary, t: Dictionary, tier: int, rseed: int) -> Array:
	var enc: Dictionary = t.get("encounters", {})
	var res: Array = []
	if enc.is_empty():
		return res
	var rng := RandomNumberGenerator.new()
	rng.seed = rseed
	var chances: Array = (enc.get("per_tier", {}) as Dictionary).get("trail_chance", [0.0])
	var chance := float(chances[clampi(tier - 1, 0, chances.size() - 1)]) if not chances.is_empty() else 0.0
	for room: Dictionary in out.rooms:
		var stage := String(room.get("stage", ""))
		if stage != "zaslon" and stage != "elite":
			continue
		var roll := rng.randf()
		if String(room.path) == "trail" and roll >= chance:
			continue
		var id := EncounterRunner.pick_id(rng, EncounterRunner.candidates(enc, tier, stage, String(t.get("land", "")), int(t.get("land_id", -1))))
		if id == "":
			continue
		var marks: Array = []
		var lone: Array = []
		for m: Dictionary in out.marks:
			if int(m.room) == int(room.i) and String(m.ch) == "E":
				marks.append(m.c)
			elif int(m.room) == int(room.i) and String(m.ch) in ["e", "N", "A", "m"]:
				lone.append(m.c)
		# LR-10: a room with only lone marks spawns its waves on them.
		if marks.is_empty():
			marks = lone
		var k := 1 if int(room.sec) == 0 else int(room.sec) + 1
		res.append({ "room": int(room.i), "id": id, "kind": String(EncounterRunner.row(enc, id).kind), "stage": stage, "k": k, "marks": marks })
	return res

## `t` plus the encounters table (`enc` = encounters.json) for assign_encounters().
## `t` with everything build() would otherwise read from Tune: the chest
## placement rules (loot.json) and the id of land `t.land` (or of the land of
## `tier` when t.land is ""), so a build on a WorkerThreadPool thread touches no
## shared table (RunDirector.prebuild). Call on the main thread.
static func with_tables(t: Dictionary, tier: int) -> Dictionary:
	var o := t.duplicate()
	if String(o.get("land", "")) == "":
		o["land"] = EncounterRunner.land_of(tier)
	o["land_id"] = EncounterRunner.land_id(String(o.land))
	o["chest_placement"] = (Tune.table("loot").get("placement", {}) as Dictionary).duplicate(true)
	return o

static func with_encounters(t: Dictionary, enc: Dictionary) -> Dictionary:
	var o := t.duplicate()
	o["encounters"] = enc
	return o

## Index of the room holding level cell `c`, -1 when none.
static func _room_at(out: Dictionary, c: Vector2i) -> int:
	var mw := int(out.module_w)
	var mh := int(out.module_h)
	var m := Vector2i(floori(float(c.x) / mw), floori(float(c.y) / mh))
	for r: Dictionary in out.rooms:
		if m.x >= int(r.x) and m.x < int(r.x) + int(r.w) and m.y >= int(r.y) and m.y < int(r.y) + int(r.h):
			return int(r.i)
	return -1

## Index of the room holding module `m`, -1 when none (minimap, world).
static func room_at_module(level: Dictionary, m: Vector2i) -> int:
	for r: Dictionary in level.rooms:
		if m.x >= int(r.x) and m.x < int(r.x) + int(r.w) and m.y >= int(r.y) and m.y < int(r.y) + int(r.h):
			return int(r.i)
	return -1

## Longest run of `corr` rooms docked one after another in exported `level`
## (LD-7: at most corr_run_max). Pure.
static func corr_run_max(level: Dictionary) -> int:
	var rooms: Array = level.get("rooms", [])
	var parent := {}
	for e: Array in level.get("edges", []):
		if not parent.has(int(e[1])):
			parent[int(e[1])] = int(e[0])
	var best := 0
	for r: Dictionary in rooms:
		var n := 0
		var i := int(r.i)
		while i >= 0 and String((rooms[i] as Dictionary).kind) == "corr":
			n += 1
			i = int(parent.get(i, -1))
		best = maxi(best, n)
	return best

## Signature of the main path (template ids and places) for comparing two seeds.
static func main_signature(level: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r: Dictionary in level.rooms:
		if String(r.path) == "main":
			parts.append("%s@%d,%d" % [r.id, int(r.x), int(r.y)])
	return "|".join(parts)
