## A seal (печать) of a seal room (GDD artifacts-and-secrets §3.3-3.4): visible
## from the start, impossible to open until the hero owns its artifact (all of
## them arrive on the first full clear). Stands on the Z mark. Locked: E shows
## the riddle `hint` for a moment and a dull knock, nothing else. With the
## artifact E opens it by the artifact's `open`:
## - fade / vanish / door: the X barrier cells stop being solid (melt, burst,
##   or slide up 4 cells);
## - pull: a rope to the O hook, the hero is pulled to the standing cell next to
##   it (every press pulls again after the first opening);
## - build: the W cells become one-way bridges one by one from the seal.
## Placeholder look per seal kind (artifacts.json seals[kind].shape).
class_name Seal
extends Node2D

signal opened(seal: Seal)

const LEVER_ART: String = "res://assets/art/props/lever_%s.webp"
## Seamless 80x80 barrier tile per seal shape; drawn one tile per cell when present.
const BAR_ART: String = "res://assets/art/props/seal_%s.webp"
## Shapes whose painting is one element per barrier column (80x240), not a tile.
const ONE_PIECE: Array[String] = ["eye", "chain"]

var world: World
## Seal kind id (artifacts.json seal, e.g. "moroc").
var kind: String = ""
## Level cell size, px.
var cell: float = 40.0
## Barrier cells (X) and future-bridge cells (W), level cells.
var x_cells: Array = []
var w_cells: Array = []
## Hook point (O) and the landing floor point next to it (world px); hook only.
var hook: Vector2 = Vector2.ZERO
var land: Vector2 = Vector2.ZERO
## Injected for tests: the save meta and the artifacts table.
var meta: MetaState
var tbl: Dictionary = {}
var is_open: bool = false
var near: bool = false
## Seconds the locked hint stays up.
var hint_t: float = 0.0
## Seconds since the opening effect started (-1 = none).
var anim: float = -1.0
var _t: float = 0.0
## Painted lever of a barrier seal (props.py lever_up / lever_down), {} = sign only.
var _lever: Dictionary = {}
## Painted barrier tile seal_<shape>.webp (PC_ORDER A7), null until delivered.
var _bar_tex: Texture2D
## Painted bridge plank (seal_bridge.webp) and floor sign (seal_mark.webp), PC_ORDER A7.
var _bridge_tex: Texture2D
var _mark_tex: Texture2D
## Painted wall hook for the lasso (seal_hook.webp), PC_ORDER A7.
var _hook_tex: Texture2D
var _bar: StaticBody2D
var _bridge: StaticBody2D
## The prompt over the seal, drawn above the terrain (Chest.TAG_Z): the seal
## itself sits behind the rock (z -2), and its prompt used to vanish into the
## wall next to it (bug 6, location bugs 2026-12-08).
var _tag: Node2D
var _pull_from: Vector2 = Vector2.ZERO
var _built: int = 0

func _ready() -> void:
	z_index = -2
	if _tag == null:
		_tag = Node2D.new()
		_tag.name = "Tag"
		_tag.z_as_relative = false
		_tag.z_index = Chest.TAG_Z
		_tag.draw.connect(_draw_tag)
		add_child(_tag)
	for k: String in ["up", "down"]:  # loaded here, not in _draw (would stay blank)
		var pth := LEVER_ART % k
		if ResourceLoader.exists(pth):
			_lever[k] = load(pth) as Texture2D
	var bar_pth := BAR_ART % String(_look().get("shape", "door"))
	if ResourceLoader.exists(bar_pth):
		_bar_tex = load(bar_pth) as Texture2D
	if ResourceLoader.exists(BAR_ART % "bridge"):
		_bridge_tex = load(BAR_ART % "bridge") as Texture2D
	if ResourceLoader.exists(BAR_ART % "hook"):
		_hook_tex = load(BAR_ART % "hook") as Texture2D
	if ResourceLoader.exists(BAR_ART % "mark"):
		_mark_tex = load(BAR_ART % "mark") as Texture2D
	if not x_cells.is_empty():
		_bar = StaticBody2D.new()
		_bar.collision_layer = 1
		for c: Vector2i in x_cells:
			var shape := CollisionShape2D.new()
			var rect := RectangleShape2D.new()
			rect.size = Vector2(cell, cell)
			shape.shape = rect
			shape.position = _local(c) + Vector2(cell, cell) * 0.5
			_bar.add_child(shape)
		add_child(_bar)

func _local(c: Vector2i) -> Vector2:
	return Vector2(c.x * cell, c.y * cell) - position

## The artifact row that opens this seal ({} when none).
func artifact() -> Dictionary:
	return Artifacts.for_seal(tbl, kind)

func _look() -> Dictionary:
	return (tbl.get("seals", {}) as Dictionary).get(kind, {})

func _times(key: String, def: float) -> float:
	return float((tbl.get("times", {}) as Dictionary).get(key, def))

## How it opens: fade, vanish, door, pull or build.
func open_mode() -> String:
	return String(artifact().get("open", "vanish"))

## True when the hero may open (or, for an opened hook, use) it now.
func can_open() -> bool:
	return Artifacts.can_open(meta, tbl, kind) and (not is_open or open_mode() == "pull")

## The line over the seal: the action with the artifact, else "?" (the riddle
## shows only after a press).
func prompt() -> String:
	if anim >= 0.0:
		return ""
	if Artifacts.can_open(meta, tbl, kind):
		if is_open and open_mode() != "pull":
			return ""
		return GameSettings.prompt("E — %s (%s)" % [String(_look().get("verb", "открыть")), String(artifact().get("name", ""))])
	return String(artifact().get("hint", "Заперто")) if hint_t > 0.0 else "?"

func _physics_process(dt: float) -> void:
	_t += dt
	hint_t -= dt
	var p := world.player if world else null
	var ok := p != null and is_instance_valid(p) and not p.dead
	near = ok and p.position.distance_to(position) < _times("reach", 60.0) + 40.0
	if near and anim < 0.0 and not p.scripted and Input.is_action_just_pressed(&"interact"):
		press()
	if anim >= 0.0:
		anim += dt
		_tick_anim(p if ok else null)
	queue_redraw()

## The interact press: opens with the artifact, else shows the hint (true when it opened).
func press() -> bool:
	if not can_open():
		hint_t = _times("hint", 2.4)
		var au := get_node_or_null("/root/Audio")
		if au and au.has_method("play"):
			au.call("play", &"ui_locked")
		return false
	var first := not is_open
	is_open = true
	anim = 0.0
	var p := world.player if world else null
	if p != null and is_instance_valid(p):
		_pull_from = p.position
	match open_mode():
		"fade", "vanish", "door":
			if _bar:
				_bar.queue_free()
				_bar = null
	if world:
		world.add_ring(position + Vector2(0, -40), 90.0)
		world.add_shake(4.0 if open_mode() == "door" else 2.0)
	if first:
		opened.emit(self)
	return true

func _tick_anim(p: Player) -> void:
	match open_mode():
		"pull":
			var rope := _times("pull_rope", 0.2)
			var dur := _times("pull", 0.5)
			if p:
				p.velocity = Vector2.ZERO
				if anim < rope:
					p.position = _pull_from
				else:
					var k := clampf((anim - rope) / dur, 0.0, 1.0)
					var e := k * k * (3.0 - 2.0 * k)
					p.position = _pull_from.lerp(land, e) + Vector2(0, -sin(k * PI) * 50.0)
			if anim >= rope + _times("pull", 0.5):
				if p:
					p.position = land
				anim = -1.0
		"build":
			var n := int(anim / _times("build_cell", 0.05))
			while _built < mini(n, w_cells.size()):
				_add_bridge(_order_w()[_built])
				_built += 1
			if _built >= w_cells.size():
				anim = -1.0
		"door":
			if anim >= _times("door", 0.8):
				anim = -1.0
		"fade":
			if anim >= _times("fade", 0.6):
				anim = -1.0
		_:
			if anim >= _times("vanish", 0.5):
				anim = -1.0

## W cells nearest to the seal first.
func _order_w() -> Array:
	var arr := w_cells.duplicate()
	var me := position
	arr.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a.x * cell, a.y * cell).distance_to(me) < Vector2(b.x * cell, b.y * cell).distance_to(me))
	return arr

func _add_bridge(c: Vector2i) -> void:
	if _bridge == null:
		_bridge = StaticBody2D.new()
		_bridge.collision_layer = 2
		add_child(_bridge)
	var shape := CollisionShape2D.new()
	var seg := RectangleShape2D.new()
	seg.size = Vector2(cell, 16)
	shape.shape = seg
	shape.one_way_collision = true
	shape.position = _local(c) + Vector2(cell * 0.5, 8)
	_bridge.add_child(shape)

func _col() -> Color:
	return Color(String(artifact().get("color", "#c9a24a")))

func _draw() -> void:
	var c := _col()
	var pulse := 0.5 + 0.5 * sin(_t * 2.2)
	var mode := open_mode()
	# The barrier.
	if not x_cells.is_empty():
		var k := 1.0
		var dy := 0.0
		if is_open:
			var tt := _times(mode, 0.6)
			k = 0.0 if anim < 0.0 else 1.0 - clampf(anim / tt, 0.0, 1.0)
			if mode == "door":
				dy = -4.0 * cell * (1.0 - k)
				k = 1.0 if anim >= 0.0 else 0.0
		if k > 0.0:
			for col: Rect2 in bar_columns():
				_draw_barrier(Rect2(col.position + Vector2(0, dy), col.size), c, pulse, k)
	# Bridges built so far (red thread / branches).
	var order := _order_w() if _built > 0 else []
	for i in _built:
		var wc: Vector2i = order[i]
		var q := _local(wc)
		if _bridge_tex and String(_look().get("shape", "")) != "wall":
			draw_texture_rect(_bridge_tex, Rect2(q, Vector2(cell, cell * 0.3)), false)
		elif _bar_tex and String(_look().get("shape", "")) == "wall":
			# the forest bridge grows out of the same painted roots (seal_wall.webp)
			draw_texture_rect_region(_bar_tex, Rect2(q, Vector2(cell, 14)), Rect2(0, 0, 80, 28))
			PaintFx.line(self, q + Vector2(0, 14), q + Vector2(cell, 14), INK, 2.0)
		elif String(_look().get("shape", "")) == "wall":
			PaintFx.rect(self, Rect2(q + Vector2(0, 2), Vector2(cell, 10)), Color("#5a4428"))
			PaintFx.line(self, q + Vector2(4, 4), q + Vector2(cell - 6, 0), Color("#8fbf6a"), 3.0)
		else:
			PaintFx.line(self, q + Vector2(0, 4), q + Vector2(cell, 4), c, 4.0)
			PaintFx.line(self, q + Vector2(0, 8), q + Vector2(cell, 8), c.darkened(0.3), 2.0)
	# Faint outline of the bridge to come while locked.
	if _built == 0 and not w_cells.is_empty():
		for wc: Vector2i in w_cells:
			PaintFx.line(self, _local(wc) + Vector2(4, 6), _local(wc) + Vector2(cell - 4, 6), Color(c, 0.12 + 0.1 * pulse), 2.0)
	# Hook.
	if mode == "pull":
		var hp := hook - position
		PaintFx.circle(self, hp, 24.0, Color(c, 0.06 + 0.08 * pulse))
		if _hook_tex:
			draw_texture_rect(_hook_tex, Rect2(hp - Vector2(24, 30), Vector2(48, 48)), false)
		else:
			# a forged spike driven into the rock with an iron ring on it
			var plate := PackedVector2Array([hp + Vector2(-7, -30), hp + Vector2(7, -30), hp + Vector2(5, -18), hp + Vector2(-5, -18)])
			PaintFx.colored_polygon(self, plate, Color("#3a3632"))
			PaintFx.polyline(self, plate + PackedVector2Array([plate[0]]), INK, 2.5)
			PaintFx.line(self, hp + Vector2(0, -18), hp + Vector2(0, -6), INK, 6.0)
			PaintFx.line(self, hp + Vector2(0, -18), hp + Vector2(0, -6), Color("#6e6a64"), 3.0)
			PaintFx.arc(self, hp + Vector2(0, 4), 11.0, 0.0, TAU, 18, INK, 6.0)
			PaintFx.arc(self, hp + Vector2(0, 4), 11.0, 0.0, TAU, 18, Color("#8c8a84").lerp(c, 0.35 + 0.2 * pulse), 3.0)
		if anim >= 0.0 and world and world.player:
			PaintFx.line(self, world.player.position - position + Vector2(0, -40), hp + Vector2(0, 8), Color("#b89a6a"), 3.0)
	# A barrier seal stands as a lever: up while shut, thrown when open.
	var lever: Texture2D = _lever.get("down" if is_open else "up") as Texture2D
	if lever and not x_cells.is_empty() and mode != "pull":
		var lh := 64.0
		var lw := lever.get_width() * lh / lever.get_height()
		draw_texture_rect(lever, Rect2(-lw * 0.5, -lh + 4.0, lw, lh), false)
	# The seal mark on the floor (Z): a glowing sign.
	var a := 0.35 if not Artifacts.can_open(meta, tbl, kind) else 0.75
	var s := Vector2(0, -50 if lever == null or x_cells.is_empty() else -84)
	if _mark_tex:
		draw_texture_rect(_mark_tex, Rect2(s - Vector2(16, 16), Vector2(32, 32)), false, Color(1, 1, 1, clampf(a * 1.3, 0.0, 1.0) * (0.7 + 0.3 * pulse)))
	else:
		PaintFx.colored_polygon(self, PackedVector2Array([s + Vector2(0, -14), s + Vector2(10, 0), s + Vector2(0, 14), s + Vector2(-10, 0)]), Color(c, a * (0.6 + 0.4 * pulse)))
	if _tag:
		_tag.queue_redraw()

## The prompt (on _tag, over the terrain). WorldText.glow wraps a long one
## upward instead of cutting it (bug 4).
func _draw_tag() -> void:
	if not near:
		return
	var txt := prompt()
	if txt != "":
		WorldText.glow(_tag, Vector2(-220, -90), Loc.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 440, UiFont.px(18), Color(1, 0.95, 0.82, 0.95))

## The barrier as vertical runs of X cells (local px rects), one per column run.
func bar_columns() -> Array[Rect2]:
	var by_x: Dictionary = {}
	for xc: Vector2i in x_cells:
		if not by_x.has(xc.x):
			by_x[xc.x] = []
		(by_x[xc.x] as Array).append(xc.y)
	var out: Array[Rect2] = []
	for x: int in by_x:
		var ys: Array = by_x[x]
		ys.sort()
		var y0: int = ys[0]
		var prev: int = ys[0]
		for j in range(1, ys.size() + 1):
			if j < ys.size() and int(ys[j]) == prev + 1:
				prev = ys[j]
				continue
			out.append(Rect2(_local(Vector2i(x, y0)), Vector2(cell, (prev - y0 + 1) * cell)))
			if j < ys.size():
				y0 = ys[j]
				prev = ys[j]
	return out

const INK: Color = Color("#0e0a08")

func _hs(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898 + position.x * 0.0131) * 43758.5453, 1.0)

## One barrier run in the look of its seal kind (placeholder audit 2026-12-01:
## the cells were flat coloured squares; the painted tiles are ordered in
## art-requests/placeholders-orders/PC_ORDER.md A7, seal_<shape>.webp).
func _draw_barrier(r: Rect2, c: Color, pulse: float, k: float) -> void:
	var x0 := r.position.x
	var x1 := r.end.x
	var y0 := r.position.y
	var y1 := r.end.y
	var w := r.size.x
	var h := r.size.y
	var cx := r.get_center().x
	if _bar_tex and String(_look().get("shape", "")) in ONE_PIECE:
		draw_texture_rect(_bar_tex, r, false, Color(1, 1, 1, k))  # one picture per column
		return
	if _bar_tex:
		draw_set_transform(r.position, 0.0, Vector2(0.5, 0.5))  # 80 px tile per 40 px cell
		draw_texture_rect(_bar_tex, Rect2(Vector2.ZERO, r.size * 2.0), true, Color(1, 1, 1, k))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if String(_look().get("shape", "")) != "rock":
			return
		k *= 0.55  # морок: the drifting code mist over the painted fog softens its edges
	match String(_look().get("shape", "door")):
		"rock":  # морок: a column of thick, slowly churning grey-violet mist
			var n := int(h / 18.0) + 2
			for j in n:
				var yy := y1 - j * 18.0
				var sway := sin(_t * 0.9 + j * 1.3) * 6.0
				var rr := w * (0.55 + 0.25 * _hs(j))
				PaintFx.circle(self, Vector2(cx + sway, yy), rr + 6.0, Color(Color("#2a2140"), 0.30 * k))
				PaintFx.circle(self, Vector2(cx + sway * 0.6, yy - 4.0), rr, Color(Color("#5d5478"), 0.32 * k))
				PaintFx.circle(self, Vector2(cx - sway * 0.5 - rr * 0.3, yy - 8.0), rr * 0.55, Color(Color("#a59bc4"), 0.16 * k))
			for j in int(h / 60.0) + 1:
				var yy := y0 + 30.0 + j * 60.0
				var pts := PackedVector2Array()
				for q in 7:
					var aa := _t * 0.8 + j + q * 0.8
					pts.append(Vector2(cx + cos(aa) * (12.0 - q * 1.4), yy + sin(aa) * 7.0))
				PaintFx.polyline(self, pts, Color(c, (0.25 + 0.25 * pulse) * k), 2.0, true)
		"water":  # стоячая вода: a hanging sheet of black-green water
			PaintFx.rect(self, r, Color(Color("#0b2f33"), 0.78 * k))
			for j in 5:
				var xx := x0 + 5.0 + j * (w - 10.0) / 4.0
				var off := fmod(_t * 60.0 + j * 37.0, 40.0)
				var yy := y0 - 40.0 + off
				while yy < y1:
					PaintFx.line(self, Vector2(xx, maxf(yy, y0)), Vector2(xx, minf(yy + 22.0, y1)), Color(Color("#7fd6dc"), 0.35 * k), 2.0)
					yy += 40.0
			PaintFx.line(self, Vector2(x0, y0), Vector2(x0, y1), Color(INK, k), 3.0)
			PaintFx.line(self, Vector2(x1, y0), Vector2(x1, y1), Color(INK, k), 3.0)
			for j in 4:
				var fx := x0 + 4.0 + j * (w - 8.0) / 3.0
				PaintFx.circle(self, Vector2(fx, y1 - 3.0), 5.0 + 2.0 * sin(_t * 3.0 + j), Color(Color("#d8f4f4"), 0.55 * k))
		"stone":  # заклятый камень: stacked boulders with a green rune crack
			var yy := y1
			var j := 0
			while yy > y0 + 4.0:
				var bh := minf(cell * (0.8 + 0.3 * _hs(j)), yy - y0)
				var bw := w * (0.92 + 0.12 * _hs(j + 5))
				var bc := Vector2(cx + (_hs(j + 9) - 0.5) * 6.0, yy - bh * 0.5)
				var poly := PackedVector2Array()
				for q in 8:
					var a := TAU * q / 8.0 + 0.2
					var rr := 0.5 + 0.08 * _hs(j * 8 + q)
					poly.append(bc + Vector2(cos(a) * bw * rr, sin(a) * bh * rr))
				PaintFx.colored_polygon(self, poly, Color(Color("#5b5d55").darkened(0.15 * _hs(j + 3)), k))
				PaintFx.line(self, bc + Vector2(-bw * 0.3, -bh * 0.28), bc + Vector2(bw * 0.15, -bh * 0.36), Color(1, 1, 1, 0.18 * k), 3.0)
				PaintFx.polyline(self, poly + PackedVector2Array([poly[0]]), Color(INK, k), 3.0)
				yy -= bh * 0.92
				j += 1
			var crack := PackedVector2Array([Vector2(cx - 4, y0 + 8), Vector2(cx + 5, y0 + h * 0.35), Vector2(cx - 3, y0 + h * 0.62), Vector2(cx + 4, y1 - 8)])
			PaintFx.polyline(self, crack, Color(INK, k), 4.0)
			PaintFx.polyline(self, crack, Color(Color("#7de36b"), (0.35 + 0.45 * pulse) * k), 2.0)
		"thorn":  # терн: a dense bramble
			PaintFx.rect(self, Rect2(x0 + 4, y0, w - 8, h), Color(Color("#1a1209"), 0.55 * k))
			for j in 7:
				var sx := x0 + w * (0.1 + 0.8 * _hs(j))
				var pts := PackedVector2Array()
				var n := int(h / 14.0) + 1
				for q in n:
					var yy := y1 - q * 14.0
					pts.append(Vector2(sx + sin(q * 0.9 + j * 1.7) * w * 0.35, yy))
				PaintFx.polyline(self, pts, Color(INK, k), 6.0)
				PaintFx.polyline(self, pts, Color(Color("#5a3e22"), k), 3.0)
				for q in range(1, pts.size() - 1, 2):
					var dir := -1.0 if (q + j) % 2 == 0 else 1.0
					var tp := pts[q]
					PaintFx.colored_polygon(self, PackedVector2Array([tp + Vector2(0, -3), tp + Vector2(dir * 9, -6), tp + Vector2(0, 2)]), Color(Color("#2a1c10"), k))
			for j in 3:
				var lp := Vector2(x0 + w * _hs(j + 30), y0 + h * _hs(j + 40))
				PaintFx.circle(self, lp, 4.0, Color(Color("#2f4a24"), k))
		"eye":  # око: a carved plank gate with one sleeping eye
			var planks := 3
			for j in planks:
				var pr := Rect2(x0 + j * w / planks, y0, w / planks, h)
				PaintFx.rect(self, pr, Color(Color("#4a3322").darkened(0.12 * _hs(j)), k))
				PaintFx.line(self, Vector2(pr.position.x, y0), Vector2(pr.position.x, y1), Color(INK, 0.8 * k), 2.0)
			for yy: float in [y0 + 10.0, y1 - 14.0]:
				PaintFx.rect(self, Rect2(x0, yy, w, 6.0), Color(Color("#3c3a38"), k))
				PaintFx.circle(self, Vector2(x0 + 6, yy + 3), 2.0, Color(Color("#8a8680"), k))
				PaintFx.circle(self, Vector2(x1 - 6, yy + 3), 2.0, Color(Color("#8a8680"), k))
			var ec := Vector2(cx, y0 + h * 0.5)
			var open := clampf(0.55 + 0.45 * sin(_t * 0.8), 0.05, 1.0)
			var eye := PackedVector2Array()
			for q in 12:
				var a := TAU * q / 12.0
				eye.append(ec + Vector2(cos(a) * w * 0.4, sin(a) * 9.0 * open))
			PaintFx.colored_polygon(self, eye, Color(Color("#e8dcc0"), k))
			PaintFx.circle(self, ec, 6.0 * minf(1.0, open * 1.4), Color(c, k))
			PaintFx.circle(self, ec, 2.5 * minf(1.0, open * 1.4), Color(INK, k))
			PaintFx.polyline(self, eye + PackedVector2Array([eye[0]]), Color(INK, k), 3.0)
			PaintFx.rect(self, r, Color(INK, k), false, 3.0)
		"chain":  # цепь: iron chains across the gap and Потап's lock
			PaintFx.rect(self, r, Color(Color("#120f0c"), 0.35 * k))
			for j in int(h / 30.0) + 1:
				var ya := y0 + 8.0 + j * 30.0
				var a := Vector2(x0 - 2, ya)
				var b := Vector2(x1 + 2, ya + 22.0 if j % 2 == 0 else ya - 10.0)
				var n := 5
				for q in n:
					var p := a.lerp(b, (q + 0.5) / n)
					draw_set_transform(p, (b - a).angle() + (PI * 0.5 if q % 2 == 1 else 0.0), Vector2(1.0, 0.55))
					PaintFx.arc(self, Vector2.ZERO, 5.5, 0.0, TAU, 12, Color(INK, k), 4.0)
					PaintFx.arc(self, Vector2.ZERO, 5.5, 0.0, TAU, 12, Color(Color("#8c8a84"), k), 2.0)
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var lk := Vector2(cx, y0 + h * 0.5)
			PaintFx.arc(self, lk + Vector2(0, -8), 6.0, PI, TAU, 10, Color(INK, k), 4.0)
			PaintFx.rect(self, Rect2(lk + Vector2(-9, -7), Vector2(18, 16)), Color(Color("#6b5a3a"), k))
			PaintFx.rect(self, Rect2(lk + Vector2(-9, -7), Vector2(18, 16)), Color(INK, k), false, 2.5)
			PaintFx.circle(self, lk + Vector2(0, 0), 2.5, Color(INK, k))
		"ice":  # наледь: a faceted crust of ice
			var poly := PackedVector2Array([Vector2(x0 + 2, y1), Vector2(x0 - 2, y0 + h * 0.55), Vector2(x0 + 4, y0 + 6), Vector2(cx - 2, y0 - 4), Vector2(x1 - 3, y0 + 8), Vector2(x1 + 3, y0 + h * 0.45), Vector2(x1 - 1, y1)])
			PaintFx.colored_polygon(self, poly, Color(Color("#a8dcf2"), 0.72 * k))
			for j in int(h / 24.0):
				var yy := y0 + 12.0 + j * 24.0
				PaintFx.colored_polygon(self, PackedVector2Array([Vector2(x0 + 6, yy), Vector2(cx, yy - 8), Vector2(x1 - 6, yy + 4), Vector2(cx + 2, yy + 10)]), Color(Color("#e6f7ff"), 0.22 * k))
			PaintFx.line(self, Vector2(x0 + 8, y0 + 10), Vector2(x0 + 12, y1 - 16), Color(1, 1, 1, 0.55 * k), 2.0)
			PaintFx.polyline(self, poly + PackedVector2Array([poly[0]]), Color(Color("#1c3a52"), k), 3.0)
		"wall":  # голая стена: old trunks grown shut
			PaintFx.rect(self, r, Color(Color("#2c2016"), 0.85 * k))
			for j in 3:
				var tx := x0 + w * (0.2 + 0.3 * j)
				var pts := PackedVector2Array()
				for q in int(h / 12.0) + 1:
					pts.append(Vector2(tx + sin(q * 0.5 + j) * 4.0, y1 - q * 12.0))
				PaintFx.polyline(self, pts, Color(INK, k), 15.0)
				PaintFx.polyline(self, pts, Color(Color("#5b4630").lightened(0.08 * j), k), 10.0)
				PaintFx.polyline(self, pts, Color(Color("#7a6044"), 0.5 * k), 2.0)
			PaintFx.colored_polygon(self, PackedVector2Array([Vector2(x0 - 2, y0 + 4), Vector2(cx, y0 - 5), Vector2(x1 + 2, y0 + 3), Vector2(cx, y0 + 9)]), Color(Color("#4f6b2e"), k))
		_:  # door: an iron-bound oak door
			for j in 3:
				var pr := Rect2(x0 + j * w / 3.0, y0, w / 3.0, h)
				PaintFx.rect(self, pr, Color(Color("#5a3a22").darkened(0.1 * _hs(j + 11)), k))
				PaintFx.line(self, Vector2(pr.position.x, y0), Vector2(pr.position.x, y1), Color(INK, 0.8 * k), 2.0)
			for j in int(h / 48.0) + 1:
				var yy := minf(y0 + 12.0 + j * 48.0, y1 - 12.0)
				PaintFx.rect(self, Rect2(x0, yy, w, 7.0), Color(Color("#2e2c2a"), k))
				for q in 3:
					PaintFx.circle(self, Vector2(x0 + 7 + q * (w - 14) / 2.0, yy + 3.5), 2.0, Color(Color("#9a948a"), k))
			PaintFx.arc(self, Vector2(cx, y0 + h * 0.5), 7.0, 0.0, TAU, 14, Color(INK, k), 4.0)
			PaintFx.arc(self, Vector2(cx, y0 + h * 0.5), 7.0, 0.0, TAU, 14, Color(Color("#8c8a84"), k), 2.0)
			PaintFx.rect(self, r, Color(INK, k), false, 3.0)
