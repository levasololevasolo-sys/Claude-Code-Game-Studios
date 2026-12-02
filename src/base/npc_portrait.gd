## The speaker's portrait for the dialogue box (lobby fix 2026-11-30: the bust
## sheets carry the figure in the lower part of a 512 px square, so a centred
## full-height crop showed an empty top and a figure cut at the lower right).
## Picks the source: a separate painted portrait res://assets/art/portraits/<id>.png
## (id as in navi_scenes.json "names"; #FF00FF background keyed to transparent
## on load) when it exists, else the NPC's sheet bust (NpcSprite.portrait).
## Then crops head and shoulders to the frame's aspect: the top of the figure
## with a small margin, centred on the head. Visual only; results are cached.
class_name NpcPortrait
extends RefCounted

## Folder of the separate painted portraits.
const DIR: String = "res://assets/art/portraits/"
## Aspect (w / h) of DialogueBox's portrait frame.
const FRAME_ASPECT: float = 220.0 / 280.0
## Margin above the head, share of the figure's height.
const TOP_PAD: float = 0.06
## Tallest crop, share of the texture height (a full-length figure shows head and chest).
const MAX_H: float = 0.8
## Share of the figure's height read for the head (top) and the body (bottom).
const BAND: float = 0.3
## Colour distance from #FF00FF under which a pixel is background.
const KEY_TOL: float = 0.32

## Largest side of a painted portrait after loading, px.
const MAX_PX: int = 512

static var _cache: Dictionary = {}

## Path of the separate painted portrait of `id`.
static func custom_path(id: String) -> String:
	return DIR + id + ".png"

## Which source to show: "custom" (painted portrait file), "sprite" (the sheet
## bust) or "" (none). Pure.
static func source(has_custom: bool, has_sprite: bool) -> String:
	if has_custom:
		return "custom"
	return "sprite" if has_sprite else ""

## Crop of a texture `tex` px whose opaque figure fills `used`, centred on the
## head at x `head_x`, with frame aspect `aspect` (w / h). Head on top with
## TOP_PAD margin, at most MAX_H of the texture tall, kept inside the texture.
## Pure.
static func crop_rect(used: Rect2, head_x: float, tex: Vector2, aspect: float) -> Rect2:
	if used.size.x <= 0.0 or used.size.y <= 0.0:
		used = Rect2(Vector2.ZERO, tex)
	var h := minf(used.size.y * (1.0 + TOP_PAD), tex.y * MAX_H)
	var w := h * aspect
	if w > tex.x:
		w = tex.x
		h = w / aspect
	var y := clampf(used.position.y - used.size.y * TOP_PAD, 0.0, maxf(tex.y - h, 0.0))
	var x := clampf(head_x - w * 0.5, 0.0, maxf(tex.x - w, 0.0))
	return Rect2(x, y, w, h)

## Head x of the figure: in the top BAND of `used`, the run of covered columns
## that most continues down into the body (bottom BAND), weighted by its top
## coverage. `top` and `bottom` are opaque-pixel counts per column (index = x).
## Pure.
static func head_x(top: PackedInt32Array, bottom: PackedInt32Array, band_h: int) -> float:
	var th := maxf(1.0, band_h * 0.15)
	var best := -1.0
	var bs := 0
	var be := 0
	var s := -1
	for x in top.size() + 1:
		var on := x < top.size() and top[x] >= th
		if on and s < 0:
			s = x
		elif not on and s >= 0:
			var score := 0.0
			for i in range(s, x):
				score += float(top[i]) * float(bottom[i] + 1)
			if score > best:
				best = score
				bs = s
				be = x
			s = -1
	if best < 0.0:
		return top.size() * 0.5
	var m := 0.0
	var n := 0.0
	for i in range(bs, be):
		m += i * float(top[i])
		n += float(top[i])
	return m / maxf(n, 1.0)

## Column coverage of rows [y0, y1) of `img` (alpha > 0.5), one count per x.
static func columns(img: Image, y0: int, y1: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(img.get_width())
	for y in range(maxi(y0, 0), mini(y1, img.get_height())):
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				out[x] += 1
	return out

## Keys the #FF00FF background of `img` to transparent (in place) and pulls the
## magenta spill out of the soft edge pixels.
static func key_magenta(img: Image) -> void:
	img.convert(Image.FORMAT_RGBA8)
	var d := img.get_data()
	var tol := KEY_TOL * 255.0
	for i in range(0, d.size(), 4):
		var r := float(d[i])
		var g := float(d[i + 1])
		var b := float(d[i + 2])
		var dist := sqrt((255.0 - r) * (255.0 - r) + g * g + (255.0 - b) * (255.0 - b))
		if dist < tol:
			d[i + 3] = 0
		elif dist < tol * 2.0:
			var spill := maxf(minf(r, b) - g, 0.0) * 0.5
			d[i] = int(r - spill)
			d[i + 2] = int(b - spill)
			d[i + 3] = int(float(d[i + 3]) * clampf((dist - tol) / tol, 0.0, 1.0))
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, d)

## The cropped portrait of `id` for a frame of `aspect`, null when it has none.
static func for_npc(id: String, aspect: float = FRAME_ASPECT) -> Texture2D:
	var key := "%s/%s" % [id, aspect]
	if _cache.has(key):
		return _cache[key]
	var img: Image = _custom_image(id)
	var painted := img != null
	if img == null:
		var t := NpcSprite.portrait(id)
		if t:
			img = t.get_image()
			if img and img.is_compressed():
				img.decompress()
	var out: Texture2D = null
	if img != null and not img.is_empty():
		out = bust_of(img, aspect) if painted else crop_of(img, aspect)
	_cache[key] = out
	return out

## Crop of a painted bust portrait `tex` px (art-requests/npc-portraits/ORDER.md:
## a square bust, face and headwear inside the central 60 % of the width): the
## full height, `aspect` wide, centred. The head search of crop_rect is for
## full-length sheets; on a bust facing right it centres on the back of the
## head and cuts the face at the frame edge (NPC portraits thread 2026-11-30).
## Pure.
static func bust_rect(tex: Vector2, aspect: float) -> Rect2:
	var h := tex.y
	var w := h * aspect
	if w > tex.x:
		w = tex.x
		h = w / aspect
	return Rect2((tex.x - w) * 0.5, 0.0, w, h)

## A painted bust `img` cropped by bust_rect, as a texture.
static func bust_of(img: Image, aspect: float) -> Texture2D:
	var r := bust_rect(Vector2(img.get_size()), aspect)
	return ImageTexture.create_from_image(img.get_region(Rect2i(r)))

## `img` cropped to head and shoulders at `aspect`, as a texture.
static func crop_of(img: Image, aspect: float) -> Texture2D:
	var used := Rect2(img.get_used_rect())
	var bh := int(used.size.y * BAND)
	var top := columns(img, int(used.position.y), int(used.position.y) + bh)
	var bottom := columns(img, int(used.end.y) - bh, int(used.end.y))
	var r := crop_rect(used, head_x(top, bottom, bh), Vector2(img.get_size()), aspect)
	var sub := img.get_region(Rect2i(r))
	return ImageTexture.create_from_image(sub)

static func _custom_image(id: String) -> Image:
	var p := custom_path(id)
	var img: Image = null
	if ResourceLoader.exists(p):
		var t := load(p) as Texture2D
		if t:
			img = t.get_image()
			if img and img.is_compressed():
				img.decompress()
	elif FileAccess.file_exists(p):
		img = Image.load_from_file(p)
	if img == null or img.is_empty():
		return null
	# painted portraits come large: key at ≤ MAX_PX (native resize, then one pass)
	var big := maxi(img.get_width(), img.get_height())
	if big > MAX_PX:
		img.resize(img.get_width() * MAX_PX / big, img.get_height() * MAX_PX / big, Image.INTERPOLATE_LANCZOS)
	key_magenta(img)
	return img
