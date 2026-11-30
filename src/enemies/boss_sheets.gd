## Whole-frame sheets of the giant and multi-form bosses (Горыныч's heads,
## Баба Яга on foot / in the hut / in the stupa, the quest props of Кощей),
## design/gdd/boss-fights.md §3.0. One PNG per animation, frames left to right
## in one row, the figure facing RIGHT (tools/asset-pipeline/navart/boss_frames.py
## flips the generated left-facing sheets), listed in <root>/sheets.json:
##   {"forms": {"<form>": {"h": world height of the idle figure, "foot": 0..1
##   foot line in the cell (1 = bottom), "anims": {"<anim>": {"frames", "fps", "loop"}}}}}
## Files: <root>/<form>_<anim>.png. Missing files: has() is false and the boss
## draws its code shapes instead.
class_name BossSheets
extends RefCounted

var root: String = ""
var meta: Dictionary = {}
var _tex: Dictionary = {}

## Loads the sheet list of `root` (a res:// folder with a trailing slash).
static func open(dir: String) -> BossSheets:
	var s := BossSheets.new()
	s.root = dir
	var p := dir + "sheets.json"
	if FileAccess.file_exists(p):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary:
			s.meta = d
	return s

## Row of `form` / `anim` in sheets.json ({} when absent).
func anim_row(form: String, anim: String) -> Dictionary:
	var f: Dictionary = (meta.get("forms", {}) as Dictionary).get(form, {})
	return (f.get("anims", {}) as Dictionary).get(anim, {})

## True when the sheet of form/anim is listed and its file exists.
func has(form: String, anim: String) -> bool:
	return not tex(form, anim) == null

func tex(form: String, anim: String) -> Texture2D:
	var key := form + "_" + anim
	if not _tex.has(key):
		var path := root + key + ".png"
		_tex[key] = load(path) if not anim_row(form, anim).is_empty() and ResourceLoader.exists(path) else null
	return _tex[key]

## Anim drawn for `anim` while a form's art is partial: the anim itself, else
## its strike for a wind-up ("pestle_w" -> "pestle") or its wind-up for a strike,
## else the form's idle, so a drawn form never drops back to code shapes
## mid-fight (`anim` back when the form has no idle either).
func fallback(form: String, anim: String) -> String:
	if has(form, anim):
		return anim
	if anim.ends_with("_w") and has(form, anim.trim_suffix("_w")):
		return anim.trim_suffix("_w")
	if not anim.ends_with("_w") and has(form, anim + "_w"):
		return anim + "_w"
	return "idle" if has(form, "idle") else anim

## Frame index at `time` s into the anim (loops or holds the last frame). Pure.
static func frame_at(time: float, frames: int, fps: float, loop: bool) -> int:
	var n := maxi(frames, 1)
	var i := int(floorf(maxf(time, 0.0) * fps))
	return i % n if loop else mini(i, n - 1)

## Draws form/anim at `time` on `ci`: feet at `feet`, figure height scaled to
## the form's "h" × `scale`, mirrored when `face` < 0, tinted `mod`. True when drawn.
func draw(ci: CanvasItem, form: String, anim: String, time: float, feet: Vector2, face: int, scale: float = 1.0, mod: Color = Color.WHITE, rot: float = 0.0) -> bool:
	var t2 := tex(form, anim)
	if t2 == null:
		return false
	var f: Dictionary = (meta.get("forms", {}) as Dictionary).get(form, {})
	var row := anim_row(form, anim)
	var n := maxi(int(row.get("frames", 1)), 1)
	var fw := float(t2.get_width()) / n
	var fh := float(t2.get_height())
	var fi := frame_at(time, n, float(row.get("fps", 8)), bool(row.get("loop", true)))
	var sc := float(f.get("h", fh)) * scale / maxf(float(f.get("cell_h", fh)), 1.0)
	var foot := float(f.get("foot", 0.95))
	ci.draw_set_transform(feet, rot, Vector2(sc * (1.0 if face >= 0 else -1.0), sc))
	ci.draw_texture_rect_region(t2, Rect2(-fw * 0.5, -fh * foot, fw, fh), Rect2(fi * fw, 0, fw, fh), mod)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

## Draws only the lower part of frame `fi` of form/anim: from the feet up to
## `keep` world px (a doused brazier is its bowl without the flame). Same
## placement as draw(). True when drawn.
func draw_lower(ci: CanvasItem, form: String, anim: String, fi: int, feet: Vector2, keep: float, mod: Color = Color.WHITE) -> bool:
	var t2 := tex(form, anim)
	if t2 == null:
		return false
	var f: Dictionary = (meta.get("forms", {}) as Dictionary).get(form, {})
	var n := maxi(int(anim_row(form, anim).get("frames", 1)), 1)
	var fw := float(t2.get_width()) / n
	var fh := float(t2.get_height())
	var sc := float(f.get("h", fh)) / maxf(float(f.get("cell_h", fh)), 1.0)
	var y0 := lower_src_top(fh, float(f.get("foot", 0.95)), keep, sc)
	ci.draw_set_transform(feet, 0.0, Vector2(sc, sc))
	ci.draw_texture_rect_region(t2, Rect2(-fw * 0.5, y0 - fh * float(f.get("foot", 0.95)), fw, fh - y0), Rect2(clampi(fi, 0, n - 1) * fw, y0, fw, fh - y0), mod)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

## Source row where draw_lower() starts: `keep` world px above the foot line
## of a cell `fh` px tall at scale `sc`, clamped to the cell. Pure.
static func lower_src_top(fh: float, foot: float, keep: float, sc: float) -> float:
	return clampf(fh * foot - keep / maxf(sc, 0.0001), 0.0, fh)
