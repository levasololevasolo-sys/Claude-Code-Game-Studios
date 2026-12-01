## A cracked wall on a B mark (GDD room-generation-and-doors §3.10, edge 10):
## any 3 hits (strike, shot, Flare) bring it down and open the secret pocket
## behind it. An Enemy so every hit source finds it, but a `prop`: it never
## wakes, acts, gives embers or counts for the room clear.
class_name BreakableWall
extends Enemy

## Hits taken.
var hits: int = 0
## Emitted when the wall falls.
signal broke(wall: BreakableWall)
var _body: StaticBody2D

func _load_stats() -> void:
	kind_id = "wall"
	prop = true
	stats = { "embers": 0, "color": "#3d4a3f", "eye": "#000000" }
	max_hp = 1.0
	weight = 99.0
	_body = StaticBody2D.new()
	_body.collision_layer = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(w, h)
	shape.shape = rect
	shape.position = Vector2(0, -h / 2.0)
	_body.add_child(shape)
	add_child(_body)

func _behave(_dt: float) -> void:
	pass

func _physics_process(dt: float) -> void:
	flash -= dt
	queue_redraw()

## Counts a hit; the wall_hits-th one breaks it. No damage numbers, no embers.
func hurt(_hit: Hit) -> float:
	if dead:
		return 0.0
	hits += 1
	flash = Tune.f("enemy_flash_time")
	if world:
		world.add_shake(Tune.f("shake_hit"))
	if hits >= int(Tune.f("wall_hits")):
		dead = true
		remove_from_group("enemies")
		broke.emit(self)
		if world:
			world.add_ring(center(), 80.0)
		queue_free()
	return 0.0

## Look (placeholder audit 2026-12-01, owner: «заслонки» were a grey slab with a
## white zigzag): a column of dressed stone blocks cut from the location's own
## painted earth (earth_fill material, world-space, so it sits in the rock it
## stands in), ink seams and outline, a dark crack that grows with every hit,
## chips knocked off the edge and a little rubble at its foot. The painted
## order is assets/art/props/wall_crack_<0|1|2>.webp (PC_ORDER A9); when those
## files exist they are drawn instead.
const ART: String = "res://assets/art/props/wall_crack_%d.webp"
const INK: Color = Color("#0e0a08")
var _skin: Node2D
var _art: Array[Texture2D] = []

func _make_skin() -> void:
	for i in 3:
		var pth := ART % i
		if ResourceLoader.exists(pth):
			_art.append(load(pth) as Texture2D)
	if _art.size() == 3:
		return
	_art.clear()
	_skin = Node2D.new()
	# Local coords of the skin = world coords (the earth shader samples them).
	_skin.position = -global_position
	_skin.show_behind_parent = true
	var spec := _earth_spec()
	if not spec.is_empty():
		_skin.material = LevelArt.earth_material(spec)
	_skin.draw.connect(_draw_blocks)
	add_child(_skin)

## The level_backdrop.json block of the level this wall stands in ({} in a chunk room).
func _earth_spec() -> Dictionary:
	if world == null or world.level_room == null or world.level_room.backdrop == null:
		return {}
	return world.level_room.backdrop.spec

## Block rows of the column: heights in px summing to h (deterministic by position).
func blocks() -> Array[float]:
	var out: Array[float] = []
	var left := h
	var i := 0
	while left > 0.5:
		var bh := 18.0 + 10.0 * _hash(i)
		if left - bh < 14.0:
			bh = left
		out.append(bh)
		left -= bh
		i += 1
	return out

func _hash(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898 + position.x * 0.0123 + position.y * 0.0457) * 43758.5453, 1.0)

## Stone blocks in world space (the earth material samples world position).
func _draw_blocks() -> void:
	var o := global_position + Vector2(-w / 2.0, -h)
	var y := 0.0
	var i := 0
	var plain := _skin.material == null
	for bh: float in blocks():
		var shade := 1.05 + 0.3 * _hash(i + 7)
		var c := Color(shade, shade, shade) if not plain else Color("#59625a").darkened(0.35 - 0.3 * _hash(i + 7))
		if i % 2 == 0:
			_skin.draw_rect(Rect2(o + Vector2(0, y), Vector2(w, bh)), c)
		else:  # offset joint: two half blocks
			var cut := w * (0.35 + 0.3 * _hash(i + 3))
			_skin.draw_rect(Rect2(o + Vector2(0, y), Vector2(cut, bh)), c)
			var c2 := c.darkened(0.08)
			_skin.draw_rect(Rect2(o + Vector2(cut, y), Vector2(w - cut, bh)), c2)
		y += bh
		i += 1

func _draw() -> void:
	if _skin == null and _art.is_empty():
		_make_skin()
	var stage := mini(hits, 2)
	if not _art.is_empty():
		var tex := _art[stage]
		var aw := w * 1.3
		draw_texture_rect(tex, Rect2(-aw / 2.0, -h, aw, h), false, Color(2, 2, 2) if flash > 0.0 else Color.WHITE)
		return
	if _skin:
		_skin.modulate = Color(1.8, 1.8, 1.8) if flash > 0.0 else Color.WHITE
		_skin.queue_redraw()
	var x0 := -w / 2.0
	var x1 := w / 2.0
	# Seams between the blocks: a dark joint with a lighter lip under it.
	var y := -h
	var i := 0
	for bh: float in blocks():
		if i > 0:
			draw_line(Vector2(x0, y), Vector2(x1, y), Color(INK, 0.85), 2.5)
			draw_line(Vector2(x0 + 2, y + 2), Vector2(x1 - 2, y + 2), Color(1, 1, 1, 0.08), 1.0)
		if i % 2 == 1:
			var cut := x0 + w * (0.35 + 0.3 * _hash(i + 3))
			draw_line(Vector2(cut, y), Vector2(cut, y + bh), Color(INK, 0.85), 2.5)
		y += bh
		i += 1
	# Moon rim on the top block, shadow down the right side.
	draw_line(Vector2(x0 + 3, -h + 2), Vector2(x1 - 3, -h + 2), Color(0.85, 0.9, 1.0, 0.25), 2.0)
	draw_rect(Rect2(x1 - 6, -h, 6, h), Color(0, 0, 0, 0.22))
	# The crack: one dark split from top to bottom, more branches each hit.
	var crack := PackedVector2Array([Vector2(-3, -h + 6), Vector2(5, -h * 0.78), Vector2(-4, -h * 0.55), Vector2(4, -h * 0.32), Vector2(-1, -4)])
	draw_polyline(crack, Color(INK, 0.95), 3.5 + stage)
	draw_polyline(PackedVector2Array([crack[1] + Vector2(1.5, 1), crack[2] + Vector2(1.5, 1), crack[3] + Vector2(1.5, 1)]), Color(0.9, 0.95, 1.0, 0.18), 1.0)
	if stage >= 1:
		draw_polyline(PackedVector2Array([crack[1], Vector2(x1 - 2, -h * 0.7), Vector2(x1, -h * 0.66)]), INK, 2.5)
		draw_polyline(PackedVector2Array([crack[3], Vector2(x0 + 4, -h * 0.26), Vector2(x0, -h * 0.22)]), INK, 2.5)
		_chip(Vector2(x1, -h * 0.66), -1.0)
	if stage >= 2:
		draw_polyline(PackedVector2Array([crack[2], Vector2(x0 + 3, -h * 0.5), Vector2(x0, -h * 0.47)]), INK, 2.5)
		draw_polyline(PackedVector2Array([crack[0], Vector2(x1 - 4, -h + 14)]), INK, 2.0)
		_chip(Vector2(x0, -h * 0.22), 1.0)
		_chip(Vector2(x1, -h + 14), -1.0)
	# Ink outline of the whole column.
	draw_rect(Rect2(x0, -h, w, h), INK, false, 3.0)
	# Moss over the top block.
	var moss := PackedVector2Array([Vector2(x0 - 2, -h + 1), Vector2(x0 + w * 0.3, -h - 4), Vector2(x0 + w * 0.6, -h - 2), Vector2(x1 + 2, -h + 2), Vector2(x1 - 4, -h + 7), Vector2(x0 + w * 0.45, -h + 5), Vector2(x0 + 3, -h + 9)])
	draw_colored_polygon(moss, Color("#4f6b2e"))
	draw_polyline(moss + PackedVector2Array([moss[0]]), INK, 2.0)
	# Rubble at the foot: a few angular stones.
	for k in 3:
		var px := x0 - 7 + (w + 14) * (0.12 + 0.38 * k + 0.08 * _hash(k + 20))
		var r := 4.0 + 3.0 * _hash(k + 30)
		var st := PackedVector2Array([Vector2(px - r, 0), Vector2(px - r * 0.6, -r * 1.1), Vector2(px + r * 0.5, -r * 1.2), Vector2(px + r, -r * 0.2), Vector2(px + r * 0.8, 0)])
		draw_colored_polygon(st, Color("#4a4740").lightened(0.15 * _hash(k + 40)))
		draw_polyline(st + PackedVector2Array([st[0]]), INK, 2.0)

## A knocked-off corner on the edge at `p`, pointing inward by `dir`.
func _chip(p: Vector2, dir: float) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -7), p + Vector2(dir * 8, -1), p + Vector2(0, 6)])
	draw_colored_polygon(pts, Color("#1a1612"))
	draw_polyline(pts, INK, 2.0)
