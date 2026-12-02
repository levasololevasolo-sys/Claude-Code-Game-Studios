## Painted level-piece textures of LD-9 (assets/art/level/<loc>/<name>.webp,
## made by tools/asset-pipeline/level_art/process_ld9.py at 2x game size).
## Each piece that uses them keeps its procedural drawing for when a file is
## missing, so art can land one file at a time. Static, cached.
class_name PieceArt
extends RefCounted

## Folder of the level art.
const DIR: String = "res://assets/art/level/"
## The files are drawn at half their pixel size (2x art).
const PX: float = 0.5

static var _cache: Dictionary = {}

## Texture `rel` ("koschei/svetets_unlit", no extension) under `root`, or null
## when the file does not exist. Cached.
static func tex(rel: String, root: String = DIR) -> Texture2D:
	var p := root + rel + ".webp"
	if not _cache.has(p):
		_cache[p] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _cache[p]

## Textures `rel_1` .. `rel_n` under `root`; empty when any one is missing
## (a half set would stutter, so the piece falls back whole).
static func frames(rel: String, n: int, root: String = DIR) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for i in n:
		var t := tex("%s_%d" % [rel, i + 1], root)
		if t == null:
			return []
		out.append(t)
	return out

## Looping frame index at `time` s of `n` frames at `fps`. Pure.
static func frame_at(time: float, n: int, fps: float) -> int:
	if n <= 0:
		return 0
	return posmod(int(floor(maxf(time, 0.0) * fps)), n)

## Game size (px) of texture `t` (half its pixel size).
static func size_of(t: Texture2D) -> Vector2:
	return Vector2(t.get_width(), t.get_height()) * PX

## Draws `t` at game size × `k` with its bottom centre at `foot`; `flip` mirrors it.
static func draw_foot(ci: CanvasItem, t: Texture2D, foot: Vector2, flip: bool = false, mod: Color = Color.WHITE, k: float = 1.0) -> void:
	var s := size_of(t) * k
	var r := Rect2(foot - Vector2(s.x * 0.5, s.y), s)
	if flip:
		r = Rect2(r.position + Vector2(s.x, 0), Vector2(-s.x, s.y))
	ci.draw_texture_rect(t, r, false, mod)
