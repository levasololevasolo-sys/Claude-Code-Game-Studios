## Living grass, sedge and reeds on the floor tops of a room (vfx-spec §4.1):
## tufts sway in the wind, bend away from the hero and walking enemies, whip
## when a strike passes through them and lean with the frost gusts. Back tufts
## draw behind the actors, a few short front tufts over their feet (art-bible
## §6: the near layer never covers the centre). Visual only.
class_name VfxGrass
extends Node2D

const PUSH_R: float = 34.0
const ACTOR_DY: float = 26.0

## The "grass" block of a vfx.json world style.
var spec: Dictionary = {}
## World rect drawn and simulated (set by Vfx from the camera).
var view: Rect2 = Rect2(-1e6, -1e6, 2e6, 2e6)
## [[feet position, velocity], ...] of things that push the grass.
var actors: Array = []
## Gust lean, radians (frost).
var gust: float = 0.0
var x: PackedFloat32Array = []
var y: PackedFloat32Array = []
var h: PackedFloat32Array = []
var nb: PackedInt32Array = []
var seed_k: PackedFloat32Array = []
var a: PackedFloat32Array = []
var av: PackedFloat32Array = []
var front: PackedByteArray = []
## Tuft indices sorted by x and their x (fix-plan P1-17): the tick and the draw
## walk only the tufts inside the view, found by binary search.
var _order: PackedInt32Array = []
var _sx: PackedFloat32Array = []
var _front_node: Node2D
var _t: float = 0.0
## GPU blades (fix-plan P1-17): back and front MultiMeshes, built once per room;
## the per-tuft lean goes up each frame as a float texture `_lean_tex`.
const LEAN_W: int = 1024
const SHADER: Shader = preload("res://src/vfx/vfx_grass.gdshader")
var _mm_back: MultiMesh
var _mm_front: MultiMesh
## View culling of the blades (perf ТЗ 29.11, 180 FPS): each MultiMesh holds
## only the blades of the camera's x window. Per set (0 back, 1 front): every
## blade's instance data sorted by root x (`_full`), their x (`_bx`), and the
## [lo, hi) range of them now uploaded. The window snaps to WINDOW_STEP px, so
## the upload happens when the camera crosses a step, not every frame.
const WINDOW_STEP: float = 512.0
var _full: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _bx: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _stride: int = 0
var _win: Vector2i = Vector2i(1, 0)
var _range: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]
var _mat: ShaderMaterial
var _lean_img: Image
var _lean_tex: ImageTexture
var _lean_h: int = 1

func _ready() -> void:
	z_index = -1
	_front_node = Node2D.new()
	_front_node.z_index = 1
	_front_node.z_as_relative = false
	_front_node.draw.connect(_draw_set.bind(true, _front_node))
	add_child(_front_node)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material = _mat
	_front_node.material = _mat

## Places tufts on the ground (minus solids standing on it), solid tops and
## one-way platform tops of `layout`.
func build(layout: Dictionary, ground: float) -> void:
	var w := float(layout.get("w", 2000.0))
	var spans: Array = []
	var cuts: Array = []
	if layout.has("surfaces"):
		# A whole level (LevelRoom): only the open floor tops, no ground line.
		# grass grows on ground only: no roof, plank or house floor
		for sf: Vector3 in layout.get("ground", layout.surfaces):
			spans.append(Vector3(sf.x + 4.0, sf.y - 4.0, sf.z))
		ground = -1e9
	for r: Rect2 in ([] if layout.has("surfaces") else layout.get("solids", [])):
		if r.end.y >= ground - 1.0 and r.position.y < ground:
			cuts.append(Vector2(r.position.x, r.end.x))
		spans.append(Vector3(r.position.x + 4.0, r.end.x - 4.0, r.position.y))
	for p: Vector3 in ([] if layout.has("surfaces") else layout.get("plats", [])):
		spans.append(Vector3(p.x + 6.0, p.x + p.z - 6.0, p.y))
	if not layout.has("surfaces"):
		spans.push_front(Vector3(0.0, w, ground))
	var ev: Array = spec.get("every", [20, 40])
	var hh: Array = spec.get("h", [12, 28])
	var bl: Array = spec.get("blades", [3, 5])
	var k := 0
	for s: Vector3 in spans:
		var cx := s.x + 6.0
		while cx < s.y:
			k += 1
			var free := true
			if s.z == ground:
				for c: Vector2 in cuts:
					if cx > c.x - 4.0 and cx < c.y + 4.0:
						free = false
			if free:
				var fr := Room._h(k, 11) < float(spec.get("front_chance", 0.2))
				x.append(cx)
				y.append(s.z + 1.0)
				h.append(lerpf(float(hh[0]), float(hh[1]), Room._h(k, 12)) * (float(spec.get("front_h", 0.6)) if fr else 1.0))
				nb.append(int(lerpf(float(bl[0]), float(bl[1]) + 0.99, Room._h(k, 13))))
				seed_k.append(Room._h(k, 14))
				a.append(0.0)
				av.append(0.0)
				front.append(1 if fr else 0)
			cx += lerpf(float(ev[0]), float(ev[1]), Room._h(k, 15))
	_index()
	_build_gpu()

## Sorts the tufts by x for in_view().
func _index() -> void:
	var ids: Array = range(x.size())
	ids.sort_custom(func(i: int, j: int) -> bool: return x[i] < x[j])
	_order = PackedInt32Array(ids)
	_sx.resize(_order.size())
	for k in _order.size():
		_sx[k] = x[_order[k]]

## Tuft indices whose x lies in [x0, x1] (any y). Pure on the built arrays.
func in_view(x0: float, x1: float) -> PackedInt32Array:
	if _order.size() != x.size():
		_index()
	var lo := _sx.bsearch(x0, true)
	var hi := _sx.bsearch(x1, false)
	return _order.slice(lo, hi)

## A strike through `r` whips the tufts inside it towards `face`.
func slash(r: Rect2, face: int) -> void:
	var rr := r.grow(18.0)
	var s := float(spec.get("slash", 7.0))
	for i in in_view(rr.position.x, rr.end.x):
		if rr.has_point(Vector2(x[i], y[i] - 4.0)):
			av[i] += face * s * (0.6 + 0.4 * seed_k[i])

func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_tick(dt)
	Vfx.add_cost("grass_tick", Time.get_ticks_usec() - t0)

func _tick(dt: float) -> void:
	var fx := get_parent() as Vfx
	if fx and fx.fixed_dt > 0.0:
		dt = fx.fixed_dt
	_t += dt
	var stiff := float(spec.get("stiff", 55.0))
	var damp := float(spec.get("damp", 5.0))
	var push := float(spec.get("push", 0.9))
	var wind := float(spec.get("wind", 0.05))
	for i in in_view(view.position.x, view.end.x):
		var tx := x[i]
		if not view.has_point(Vector2(tx, y[i])):
			continue
		var target := wind * sin(_t * 1.7 + tx * 0.013) + gust * (0.75 + 0.25 * sin(_t * 9.0 + tx * 0.05))
		for ac: Array in actors:
			var fp: Vector2 = ac[0]
			var d := tx - fp.x
			if absf(d) < PUSH_R and absf(fp.y - y[i]) < ACTOR_DY:
				var vx: float = (ac[1] as Vector2).x
				target += signf(d if d != 0.0 else vx) * (1.0 - absf(d) / PUSH_R) * push + clampf(vx * 0.0012, -0.4, 0.4)
		av[i] += (target - a[i]) * stiff * dt
		av[i] *= maxf(0.0, 1.0 - damp * dt)
		a[i] = clampf(a[i] + av[i] * dt, -1.3, 1.3)
	var t1 := Time.get_ticks_usec()
	update_window()
	_upload()
	Vfx.add_cost("grass_draw", Time.get_ticks_usec() - t1)

func _draw() -> void:
	_draw_set(false, self)

func _draw_set(fr: bool, on: CanvasItem) -> void:
	var mm := _mm_front if fr else _mm_back
	if mm and mm.instance_count > 0:
		on.draw_multimesh(mm, null)

## The unit blade: lower quad (part 0), upper quad (part 1), head disc (part 2).
static func blade_mesh() -> ArrayMesh:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for part in 2:
		var k := v.size()
		var p0 := float(part)
		for q: Vector2 in [Vector2(p0, -1), Vector2(p0, 1), Vector2(p0 + 1.0, 1), Vector2(p0 + 1.0, -1)]:
			v.append(Vector2(part, 0))
			uv.append(q)
		idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	var c := v.size()
	v.append(Vector2(2, 0))
	uv.append(Vector2.ZERO)
	for i in 8:
		var a := i * TAU / 8.0
		v.append(Vector2(2, 0))
		uv.append(Vector2(cos(a), sin(a)))
	for i in 8:
		idx.append_array([c, c + 1 + i, c + 1 + (i + 1) % 8])
	var cols := PackedColorArray()
	cols.resize(v.size())
	cols.fill(Color.WHITE)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Builds the back and front blade MultiMeshes and the lean texture from the
## tufts (once per build; the blades' shape is then all on the GPU). The
## blades are sorted by x and kept on the CPU; update_window() uploads only
## those around the camera (a 70-room level has tens of thousands of blades,
## the GPU ran the vertex shader on all of them every frame).
func _build_gpu() -> void:
	var cols: Array = spec.get("col", ["#24392f", "#4d5f3a"])
	var c0 := Color(String(cols[0]))
	var c1 := Color(String(cols[1 if cols.size() > 1 else 0]))
	var head_s := String(spec.get("head", ""))
	var head_p := float(spec.get("head_chance", 0.0)) if head_s != "" else 0.0
	var mesh := blade_mesh()
	var sets: Array = [[], []]
	for i in x.size():
		var sk := seed_k[i]
		var base_c := c0.lerp(c1, sk)
		if front[i] == 1:
			base_c = base_c.darkened(0.35)
		var n := nb[i]
		for b in n:
			var hb := Room._h(i * 7 + b, 21)
			var bh := h[i] * (0.55 + 0.45 * Room._h(i * 7 + b, 22))
			var bx := x[i] + (b - (n - 1) * 0.5) * 3.0
			var with_head := b == 0 and sk < head_p
			sets[front[i]].append([Color(bx, y[i], floorf(bh * 10.0) + minf(hb, 0.999), float(-i - 1) if with_head else float(i)), base_c])
	var mms: Array[MultiMesh] = []
	for si in 2:
		var st: Array = sets[si]
		st.sort_custom(func(p: Array, q: Array) -> bool: return (p[0] as Color).r < (q[0] as Color).r)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = st.size()
		var bx := PackedFloat32Array()
		bx.resize(st.size())
		for k in st.size():
			mm.set_instance_transform_2d(k, Transform2D.IDENTITY)
			mm.set_instance_custom_data(k, st[k][0])
			mm.set_instance_color(k, st[k][1])
			bx[k] = (st[k][0] as Color).r
		# the blades sit anywhere in the level, not around the mesh origin
		mm.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0), Vector3(2.0e5, 2.0e5, 2.0))
		_full[si] = mm.buffer if st.size() > 0 else PackedFloat32Array()
		_bx[si] = bx
		if st.size() > 0:
			_stride = _full[si].size() / st.size()
		_range[si] = Vector2i(0, st.size())
		mms.append(mm)
	_mm_back = mms[0]
	_mm_front = mms[1]
	_win = Vector2i(1, 0)
	_lean_h = maxi(1, ceili(float(x.size()) / LEAN_W))
	_lean_img = null
	_lean_tex = null
	update_window()
	_upload()
	if _mat:
		_mat.set_shader_parameter("lean_w", LEAN_W)
		_mat.set_shader_parameter("tip_col", Color(String(spec.get("tip", "#7d9a7f"))))
		_mat.set_shader_parameter("head_col", Color(head_s) if head_s != "" else Color.TRANSPARENT)
	queue_redraw()
	if _front_node:
		_front_node.queue_redraw()

## Snapped x window [x0, x1] (world px) whose blades are uploaded for the view
## `v`: the view grown by one step on each side, edges on WINDOW_STEP. Pure.
static func window_for(v: Rect2, step: float = WINDOW_STEP) -> Vector2i:
	if v.size.x >= 1e5:
		return Vector2i(-2147483647, 2147483647)
	return Vector2i(int(floorf(v.position.x / step) - 1.0) * int(step), int(ceilf(v.end.x / step) + 1.0) * int(step))

## [lo, hi) indices of the x-sorted blade roots `bx` inside window `w`. Pure.
static func blade_range(bx: PackedFloat32Array, w: Vector2i) -> Vector2i:
	return Vector2i(bx.bsearch(float(w.x), true), bx.bsearch(float(w.y), false))

## Uploads the blades of the camera's x window into the two MultiMeshes when
## the snapped window changed (one native buffer copy per set).
func update_window() -> void:
	var w := window_for(view)
	if w == _win or _mm_back == null:
		return
	_win = w
	for si in 2:
		var mm := _mm_back if si == 0 else _mm_front
		var total := _bx[si].size()
		if total == 0:
			continue
		var r := blade_range(_bx[si], w)
		_range[si] = r
		mm.visible_instance_count = r.y - r.x
		# the headless (dummy) renderer keeps no buffer: nothing to upload there
		if _stride <= 0 or _full[si].size() != total * _stride:
			continue
		var buf := _full[si].slice(r.x * _stride, r.y * _stride)
		buf.resize(total * _stride)
		mm.buffer = buf

## Blades in the level (both sets).
func blade_count() -> int:
	return _bx[0].size() + _bx[1].size()

## Blades now sent to the GPU (the camera window of both sets).
func drawn_blades() -> int:
	var n := 0
	for mm: MultiMesh in [_mm_back, _mm_front]:
		if mm:
			n += mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
	return n

## Sends the tufts' lean to the GPU (one native copy, no per-tuft calls).
func _upload() -> void:
	var bytes := a.to_byte_array()
	bytes.resize(LEAN_W * _lean_h * 4)
	if _lean_img == null:
		_lean_img = Image.create_from_data(LEAN_W, _lean_h, false, Image.FORMAT_RF, bytes)
		_lean_tex = ImageTexture.create_from_image(_lean_img)
		if _mat:
			_mat.set_shader_parameter("lean_tex", _lean_tex)
	else:
		_lean_img.set_data(LEAN_W, _lean_h, false, Image.FORMAT_RF, bytes)
		_lean_tex.update(_lean_img)
