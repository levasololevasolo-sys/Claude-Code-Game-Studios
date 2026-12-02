## Painted hit and death effects (approved art, tools/asset-pipeline/navart/
## fx.py): a splash pops on a hit, a pool or a heap of bones stays on the floor
## after a kill and fades, the parry flashes. Drawn by one canvas item over a
## short list; Vfx owns it and feeds it the same events as its particles.
## Picks are hashed from a counter, so a scripted run looks the same.
## Sizes and times: vfx.json "painted".
class_name VfxSprites
extends Node2D

const META: String = "res://assets/art/fx/painted.json"
static var _meta: Dictionary = {}
static var _tex: Dictionary = {}

## vfx.json "painted" block (sizes px, times s).
var spec: Dictionary = {}
## [tex, pos, angle, size px (long side), life, age, kind] per live effect;
## kind: 0 pop (grows, fades), 1 floor (fades in, stays, fades out).
var items: Array = []
## When set, floor marks go to this layer (drawn behind the actors).
var floor_layer: VfxSprites
var _n: int = 0

## Painted effect paths of `use` ("hit", "pool", "puff", "parry", "hero_hurt")
## for `material` ("" for the plain lists); [] when the art is missing.
static func paths(use: String, material: String = "") -> Array:
	if _meta.is_empty():
		var d: Variant = null
		if FileAccess.file_exists(META):
			d = JSON.parse_string(FileAccess.get_file_as_string(META))
		_meta = d if d is Dictionary else { "_": true }
	var v: Variant = _meta.get(use, [])
	if v is Dictionary:
		return ((v as Dictionary).get(material, [])) as Array
	return v as Array if v is Array else []

static func texture(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _tex[path]

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _pick(list: Array) -> Texture2D:
	if list.is_empty():
		return null
	_n += 1
	return texture(String(list[(_n * 7 + 3) % list.size()]))

func _add(tex: Texture2D, at: Vector2, ang: float, size: float, life: float, kind: int) -> void:
	if tex == null:
		return
	var cap := int(spec.get("cap", 40))
	if items.size() >= cap:
		items.remove_at(0)
	items.append([tex, at, ang, size, life, 0.0, kind])

## A splash of `material` at `at`, thrown along `dir`.
func hit(material: String, at: Vector2, dir: Vector2, heavy: bool) -> void:
	var s := float(spec.get("hit_px", 44)) * (1.5 if heavy else 1.0)
	_add(_pick(paths("hit", material)), at, dir.angle(), s, float(spec.get("hit_time", 0.32)), 0)

## The floor mark (pool / bones) and the puff of a kill; `w` is the body width.
func death(material: String, at: Vector2, floor_y: float, w: float) -> void:
	var pool := _pick(paths("pool", material))
	if pool:
		(floor_layer if floor_layer else self)._add(pool, Vector2(at.x, floor_y), 0.0, maxf(w * float(spec.get("pool_k", 1.5)), float(spec.get("pool_min", 48))),
			float(spec.get("pool_time", 7.0)), 1)
	var puff := _pick(paths("puff", material))
	if puff:
		_add(puff, at, 0.0, maxf(w * 1.2, 50.0), float(spec.get("puff_time", 0.5)), 0)
	else:
		hit(material, at, Vector2.UP, true)

## The parry flash at `at`, facing along `dir`.
func parry(at: Vector2, dir: Vector2) -> void:
	_add(_pick(paths("parry")), at, dir.angle(), float(spec.get("parry_px", 64)), float(spec.get("parry_time", 0.22)), 0)

## The hero's own blood splash.
func hero_hurt(at: Vector2, dir: Vector2) -> void:
	_add(_pick(paths("hero_hurt")), at, dir.angle(), float(spec.get("hit_px", 44)), float(spec.get("hit_time", 0.32)), 0)

## Advances every effect by dt; drops the finished ones.
func step(dt: float) -> void:
	if items.is_empty():
		return
	var keep: Array = []
	for it: Array in items:
		it[5] = float(it[5]) + dt
		if float(it[5]) < float(it[4]):
			keep.append(it)
	items = keep
	queue_redraw()

func _draw() -> void:
	for it: Array in items:
		var tex: Texture2D = it[0]
		var k := float(it[5]) / maxf(float(it[4]), 0.001)
		var ts := tex.get_size()
		var sc := float(it[3]) / maxf(ts.x, ts.y)
		var a := 1.0
		if int(it[6]) == 0:
			sc *= 0.7 + 0.45 * sqrt(k)
			a = 1.0 - k * k
			draw_set_transform(it[1], float(it[2]), Vector2(sc, sc))
			draw_texture(tex, -ts * 0.5, Color(1, 1, 1, a))
		else:
			a = minf(1.0, k * 8.0) * minf(1.0, (1.0 - k) * 4.0)
			# lies on the floor: bottom edge a little below the floor line
			draw_set_transform(it[1], 0.0, Vector2(sc, sc))
			draw_texture(tex, Vector2(-ts.x * 0.5, -ts.y * 0.8), Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
