## QA path finder for the play bot (Integration, tests/integration/qa/).
## At a level start it runs tools/qa/reach_sim (hero jump physics on the level grid,
## built to /tmp/reach_sim by the bot) and keeps its move graph: standing nodes
## (cell column, floor row) and edges {to, kind w/j/r/f/f0/d, dir, hold, dj, dash}.
## step() plans with Dijkstra to the goal and returns the keys to hold this frame
## and the taps, replaying the simulated jump inputs. A move tried 3 times without
## landing where planned is banned and the plan redone; no path left = "nopath".
class_name QaNav
extends RefCounted

const CELL := 40.0
var lr: LevelRoom
var adj: Dictionary = {}   # Vector2i -> Array[Dictionary]
var nodes: Dictionary = {}
var ok: bool = false
var path: Array = []       # edges still to run
var edge: Dictionary = {}  # the edge running now
var phase: String = ""     # "", "approach", "air"
var t_air: float = 0.0
var t_edge: float = 0.0
var left_floor: bool = false
var fails: Dictionary = {} # "src>dst" -> tries
var banned: Dictionary = {}
var goal_key: String = ""
var plans: int = 0
var bans: int = 0
var _jump_down: bool = false
## Standing nodes inside a trap strip -> extra cost (path to 9: the honest bot died
## standing in thorns, 3 of 17 deaths in bot9j; a player walks around or over them)
var hazard: Dictionary = {}
const THORN_COST := 3.0
const SPIKE_COST := 1.0

## Builds the move graph of `room` with the simulator at `sim_bin`; false when it failed.
func build(room: LevelRoom, sim_bin: String, tune: Dictionary, tmp_dir: String) -> bool:
	lr = room
	var gpath := tmp_dir.path_join("nav_grid.txt")
	var epath := tmp_dir.path_join("nav_edges.txt")
	var f := FileAccess.open(gpath, FileAccess.WRITE)
	f.store_string("%d %d\n%s\n" % [lr.cols, lr.rows, "\n".join(lr.grid)])
	f.close()
	var lv: Dictionary = tune.get("level", {})
	var a := [tune.run_speed, tune.gravity, tune.jump_speed, tune.max_fall, tune.jump_cut_gravity, tune.air_jump_mult,
		tune.dash_speed, tune.dash_time, tune.accel_air, lv.get("bog_jump_cells", 2), 1]
	var cmd := "%s %s < %s > %s" % [sim_bin, " ".join(PackedStringArray(a.map(func(x: Variant) -> String: return str(x)))), gpath, epath]
	var code := OS.execute("bash", ["-c", cmd])
	if code != 0:
		return false
	var txt := FileAccess.get_file_as_string(epath)
	adj.clear()
	nodes.clear()
	for ln in txt.split("\n", false):
		var p := ln.split(" ", false)
		if p[0] == "N":
			nodes[Vector2i(int(p[1]), int(p[2]))] = true
			continue
		var s := Vector2i(int(p[1]), int(p[2]))
		var t := Vector2i(int(p[3]), int(p[4]))
		if not adj.has(s):
			adj[s] = []
		var lst: Array = adj[s]
		var dup := false
		for e: Dictionary in lst:
			if e.to == t:
				dup = true
				break
		if dup:
			continue
		lst.append({ "from": s, "to": t, "kind": p[5], "dir": int(p[6]), "hold": float(p[7]), "dj": float(p[8]), "dash": float(p[9]) if p.size() > 9 else -1.0 })
	ok = not nodes.is_empty()
	_mark_hazards(room)
	path.clear()
	edge = {}
	phase = ""
	return ok

## Standing node under the hero's feet (or one cell aside), INF-like (-1,-1) in the air.
func node_of(p: Player) -> Vector2i:
	var cx := floori(p.position.x / CELL)
	var fy := roundi(p.position.y / CELL)
	for dx in [0, -1, 1]:
		var n := Vector2i(cx + dx, fy)
		if nodes.has(n):
			return n
	return Vector2i(-1, -1)

## Nodes that count as being at world point `at` (feet level), within `rx` cells
## sideways and `ry` rows; the nearest node when none is that close.
func goal_nodes(at: Vector2, rx: int, ry: int) -> Dictionary:
	var gx := floori(at.x / CELL)
	var gy := roundi(at.y / CELL)
	var out := {}
	for y in range(gy - ry, gy + ry + 1):
		for x in range(gx - rx, gx + rx + 1):
			if nodes.has(Vector2i(x, y)):
				out[Vector2i(x, y)] = true
	if out.is_empty():
		var best := Vector2i(-1, -1)
		var bd := INF
		for n: Vector2i in nodes:
			var dd := Vector2(n).distance_squared_to(Vector2(gx, gy))
			if dd < bd:
				bd = dd
				best = n
		out[best] = true
	return out

## Marks the standing nodes over each trap strip with its risk price.
func _mark_hazards(room: LevelRoom) -> void:
	hazard.clear()
	if room == null or not room.is_inside_tree():
		return
	for n in room.get_tree().get_nodes_in_group(Trap.GROUP):
		var tr := n as Trap
		if tr == null:
			continue
		var cost := THORN_COST if tr.kind == "thorns" else SPIKE_COST
		var fy := roundi(tr.position.y / CELL)
		for cx in range(floori(tr.position.x / CELL) - 1, floori((tr.position.x + tr.width) / CELL) + 1):
			for dy in [-1, 0, 1]:
				var k := Vector2i(cx, fy + dy)
				hazard[k] = maxf(float(hazard.get(k, 0.0)), cost)

func _cost(e: Dictionary) -> float:
	# about the seconds a move takes, plus a risk price for the air jump and dash,
	# plus the trap price of the node it lands on
	return _base_cost(e) + float(hazard.get(e.to, 0.0))

func _base_cost(e: Dictionary) -> float:
	var c := 0.12
	match String(e.kind):
		"w": return 0.12
		"j": c = 0.7
		"r": c = 1.2
		_: c = 0.5
	c += (0.4 if float(e.dj) >= 0.0 else 0.0) + (0.4 if float(e.dash) >= 0.0 else 0.0)
	return c + Vector2(e.from).distance_to(Vector2(e.to)) * 0.03

## Dijkstra from `start` to any of `goals`; the edge list, [] when none.
func plan(start: Vector2i, goals: Dictionary) -> Array:
	plans += 1
	if goals.has(start):
		return []
	var dist := { start: 0.0 }
	var prev := {}
	var open: Array = []
	_push(open, [0.0, start])
	var found := Vector2i(-1, -1)
	var guard := 0
	while not open.is_empty() and guard < 400000:
		guard += 1
		var cur: Array = _pop(open)
		var n: Vector2i = cur[1]
		if float(cur[0]) > float(dist.get(n, INF)):
			continue
		if goals.has(n):
			found = n
			break
		for e: Dictionary in adj.get(n, []):
			if banned.has("%s>%s" % [e.from, e.to]):
				continue
			var nd := float(cur[0]) + _cost(e)
			if nd < float(dist.get(e.to, INF)):
				dist[e.to] = nd
				prev[e.to] = e
				_push(open, [nd, e.to])
	if found == Vector2i(-1, -1):
		return [null]
	var out: Array = []
	var at := found
	while at != start:
		var e: Dictionary = prev[at]
		out.push_front(e)
		at = e.from
	return out

func _push(h: Array, v: Array) -> void:
	h.append(v)
	var i := h.size() - 1
	while i > 0:
		var pa := (i - 1) / 2
		if float(h[pa][0]) <= float(h[i][0]):
			break
		var t: Array = h[pa]
		h[pa] = h[i]
		h[i] = t
		i = pa

func _pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if h.is_empty():
		return top
	h[0] = last
	var i := 0
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < h.size() and float(h[l][0]) < float(h[m][0]):
			m = l
		if r < h.size() and float(h[r][0]) < float(h[m][0]):
			m = r
		if m == i:
			break
		var t: Array = h[m]
		h[m] = h[i]
		h[i] = t
		i = m
	return top

## One frame toward `goals` (key `gkey` names the goal: a new key replans).
## Returns {hold: {code: bool}, taps: [code], state: "moving"/"arrived"/"nopath"}.
func step(p: Player, goals: Dictionary, gkey: String, dt: float) -> Dictionary:
	var out := { "hold": { KEY_A: false, KEY_D: false, KEY_S: false, KEY_SPACE: false }, "taps": [], "state": "moving" }
	var on := p.is_on_floor()
	t_edge += dt
	if gkey != goal_key:
		goal_key = gkey
		path.clear()
		if phase != "air":
			phase = ""
			edge = {}
	if phase == "air":
		t_air += dt
		var d := int(edge.dir)
		out.hold[KEY_D] = d > 0
		out.hold[KEY_A] = d < 0
		var kind := String(edge.kind)
		if kind in ["j", "r"]:
			var hold_t := float(edge.hold)
			var dj := float(edge.dj)
			var jdown := t_air < hold_t and (dj < 0.0 or t_air < dj - 0.04)
			if dj >= 0.0 and t_air >= dj and t_air < dj + 0.2:
				jdown = true
			out.hold[KEY_SPACE] = jdown
		elif kind == "f0":
			if not on:
				left_floor = true
			if left_floor:
				out.hold[KEY_D] = false
				out.hold[KEY_A] = false
		elif kind == "f":
			if not on:
				left_floor = true
			var dj2 := float(edge.dj)
			out.hold[KEY_SPACE] = left_floor and dj2 >= 0.0 and t_air >= dj2 and t_air < dj2 + 0.25
		elif kind == "d":
			out.hold[KEY_S] = t_air < 0.3
			out.hold[KEY_A] = false
			out.hold[KEY_D] = false
		var dash := float(edge.dash)
		if dash >= 0.0 and t_air >= dash and t_air < dash + dt * 1.5:
			out.taps.append(KEY_SHIFT)
		if (kind == "f" or kind == "f0") and not left_floor:
			t_air = 0.0  # the clock starts when the feet leave the edge
			if t_edge > 2.5:
				_fail()
			return out
		if on and t_air > 0.08 and p.velocity.y >= 0.0:
			_landed(p)
		elif t_air > 4.0:
			_landed(p)
		return out
	if not on:
		return out  # falling or knocked: wait for the floor
	var n := node_of(p)
	if n == Vector2i(-1, -1):
		# not on a known node (edge of a cell, a breakable wall): nudge to the goal side
		return out
	if goals.has(n):
		out.state = "arrived"
		path.clear()
		edge = {}
		phase = ""
		return out
	if not edge.is_empty() and String(edge.kind) == "w" and (n == edge.from):
		var dw := int(edge.dir)
		out.hold[KEY_D] = dw > 0
		out.hold[KEY_A] = dw < 0
		if t_edge > 3.0:
			_fail()
		return out
	if not edge.is_empty() and String(edge.kind) == "w" and n == edge.to:
		edge = {}
		phase = ""
	# a run-up walks back over its own floor first: those cells keep the move
	if not edge.is_empty() and String(edge.kind) == "r" and n.y == edge.from.y and absi(n.x - edge.from.x) <= 2 and signi(edge.from.x - n.x) in [0, int(edge.dir)]:
		n = edge.from
	if edge.is_empty() or edge.from != n:
		if path.is_empty() or (path[0] as Dictionary).from != n:
			path = plan(n, goals)
			if path.size() == 1 and path[0] == null:
				path.clear()
				out.state = "nopath"
				return out
		if path.is_empty():
			out.state = "arrived"
			return out
		edge = path.pop_front()
		phase = "approach"
		t_edge = 0.0
	var d := int(edge.dir)
	var cx := (float(n.x) + 0.5) * CELL
	match String(edge.kind):
		"w":
			out.hold[KEY_D] = d > 0
			out.hold[KEY_A] = d < 0
		"j":
			var dx := cx - p.position.x
			if absf(dx) > 6.0 or absf(p.velocity.x) > 60.0:
				out.hold[KEY_D] = dx > 3.0
				out.hold[KEY_A] = dx < -3.0
			else:
				_launch(out, d)
		"r":
			var sx := cx - d * 2.0 * CELL
			if t_edge < 0.05:
				left_floor = false
			if not left_floor:  # first reach the run-up spot
				if absf(sx - p.position.x) > 8.0:
					out.hold[KEY_D] = sx > p.position.x
					out.hold[KEY_A] = sx < p.position.x
				else:
					left_floor = true
			if left_floor:
				out.hold[KEY_D] = d > 0
				out.hold[KEY_A] = d < 0
				if d * (p.position.x - cx) >= 0.0:
					_launch(out, d)
		"f", "f0":
			out.hold[KEY_D] = d > 0
			out.hold[KEY_A] = d < 0
			phase = "air"
			t_air = 0.0
			t_edge = 0.0
			left_floor = false
		"d":
			out.hold[KEY_S] = true
			out.taps.append(KEY_SPACE)
			phase = "air"
			t_air = 0.0
	if t_edge > 6.0 and phase == "approach":
		_fail()
	return out

## The move in progress is blocked (the bot's unstick saw no motion): counts as
## a failed try, so a walk into a wall the grid does not show (fork roots, a
## closed gate) is banned after 3 and the plan goes round (pass 6).
func fail_current() -> void:
	if not edge.is_empty():
		_fail()

## Forget the move in progress (the hero was moved by hand).
func reset() -> void:
	edge = {}
	phase = ""
	path.clear()

func _launch(out: Dictionary, d: int) -> void:
	out.hold[KEY_SPACE] = true
	out.hold[KEY_D] = d > 0
	out.hold[KEY_A] = d < 0
	phase = "air"
	t_air = 0.0

func _landed(p: Player) -> void:
	var n := node_of(p)
	if not edge.is_empty() and n != edge.to:
		_fail()
	else:
		fails.erase("%s>%s" % [edge.get("from"), edge.get("to")])
	edge = {}
	phase = ""
	path.clear()

func _fail() -> void:
	var k := "%s>%s" % [edge.get("from"), edge.get("to")]
	fails[k] = int(fails.get(k, 0)) + 1
	if int(fails[k]) >= 3:
		banned[k] = true
		bans += 1
	edge = {}
	phase = ""
	path.clear()
