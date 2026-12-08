## Text that hangs in the world over doors, NPCs, chests and props (owner
## 2026-12-02: «надписи эти смущают у всего на тёмном фоне», «сделай текст не
## пиксельным а нормальным»). Two looks, no dark plate under either:
##   - glow(): light letters with a dark outline and a warm, fire-like halo,
##     for names, prompts and hints;
##   - board() + carved(): a nailed wooden board (assets/art/ui/sign_board.png,
##     tools/asset-pipeline/ui/sign_board.py) with dark burnt-in letters, for
##     doors and gates.
## font() is an MSDF copy of the game's text font (UiFont.PATH, PT Serif Bold,
## Cyrillic): the world is drawn under Camera2D zoom (camera_zoom x
## camera_view_zoom, ~2x), which blew a plain raster glyph up into soft pixels;
## a signed-distance glyph stays sharp at any zoom and outline.
class_name WorldText
extends RefCounted

## Outline round the letters (warm black, the art bible ink).
const INK: Color = Color("#140b07")
## Halo colour (fire).
const GLOW: Color = Color("#ff9a3c")
## Default letter colour (linen).
const FILL: Color = Color("#f6ecd6")
## Burnt-in letters on the board.
const CARVED: Color = Color("#2b170b")
## Light lip under the carved letters.
const CARVED_LIP: Color = Color("#f0cf9a")

## The board texture and its 9-slice margins (texture px, drawn at BOARD_SCALE).
const BOARD_TEX: String = "res://assets/art/ui/sign_board.png"
const BOARD_MARGIN: Vector2 = Vector2(56, 40)
## The board texture is painted at 2x.
const BOARD_SCALE: float = 0.5
## Padding from the board's edge to the text, px (local).
const BOARD_PAD: Vector2 = Vector2(30, 12)

## MSDF atlas settings: the outline and the halo are drawn from the distance
## field, so the field must reach at least half the widest outline at
## MSDF_SIZE (the widest outline, 28, needs a range of 56).
const MSDF_SIZE: int = 48
const MSDF_RANGE: int = 56

## Screen band at the top kept clear of world labels: the hero bars, the
## night timer and the omen line, px at 1080p (build check 2026-12-02: room
## timers and the grudge name slid over the health bar).
const HUD_TOP_1080: float = 250.0

static var _font: Font
static var _board: StyleBoxTexture

## The game's text font as a multichannel signed distance field font, with the
## same fallbacks (the symbol glyphs). Loaded once.
static func font() -> Font:
	if _font == null:
		var base := UiFont.get_font()
		var ff := base as FontFile
		if ff == null:
			_font = base
		else:
			_font = _msdf(ff)
			var fb: Array[Font] = []
			for x: Font in ff.fallbacks:
				fb.append(_msdf(x as FontFile) if x is FontFile else x)
			_font.fallbacks = fb
	return _font

## An MSDF copy of `ff` (same glyph data).
static func _msdf(ff: FontFile) -> FontFile:
	var f := ff.duplicate() as FontFile
	f.multichannel_signed_distance_field = true
	f.msdf_size = MSDF_SIZE
	f.msdf_pixel_range = MSDF_RANGE
	return f

## Outline widths passed to draw_string_outline: [outer halo, inner halo, ink].
## An MSDF outline is measured in the atlas' units (MSDF_SIZE), not in screen
## px, so the same numbers give the same share of any font size: the ink is
## ~0.15 x the letter size; the halo is three rings out to ~0.6 of it, faint
## outside and stronger inside, so it fades like firelight (checked 2026-12-02).
const OUTLINES: Array[int] = [28, 21, 14, 7]
## Halo ring alphas, outer to inner.
const HALO_A: Array[float] = [0.07, 0.10, 0.16]

## Light text with an ink outline and a warm halo at baseline `pos` (the same
## arguments as CanvasItem.draw_string; `fs` is the final px size, UiFont.px).
## `a` fades the whole label; `halo` scales the warm glow (0 = outline only).
## A text wider than `width` (> 0) is wrapped at word breaks instead of cut
## (bug 4, location bugs 2026-12-08: «Око не спит» lost its end): the extra
## lines stack upward, so the last line keeps baseline `pos` and the label
## never reaches down into the floor it stands over. A centred label in a
## level also keeps inside the open air of its row (bug 6: «Зарок…» ran on
## over the rock wall): it is narrowed to the gap and slid off the walls.
static func glow(ci: CanvasItem, pos: Vector2, text: String, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, fs: int = 16, fill: Color = FILL, a: float = 1.0, halo: float = 1.0) -> void:
	if text == "" or a <= 0.0:
		return
	if width > 0.0 and align == HORIZONTAL_ALIGNMENT_CENTER:
		var fit := fit_in_room(ci, pos, width, size_of(text, fs).x)
		pos = Vector2(fit.x, pos.y)
		width = fit.y
	if width > 0.0:
		var lines := wrap_lines(text, width, func(t: String) -> float: return size_of(t, fs).x)
		if lines.size() > 1:
			var lh := font().get_height(fs)
			for i in lines.size():
				_glow_line(ci, pos - Vector2(0, lh * (lines.size() - 1 - i)), lines[i], align, -1.0 if align == HORIZONTAL_ALIGNMENT_LEFT else width, fs, fill, a, halo)
			return
	_glow_line(ci, pos, text, align, width, fs, fill, a, halo)

## Edge margin kept between a label and the rock, px.
const ROOM_MARGIN: float = 14.0
## A gap narrower than this is no place for a label: it is left as it is.
const ROOM_MIN_W: float = 160.0

## [pos.x, width] of a centred label (box pos.x .. pos.x + width, text
## `text_w` px wide) moved inside the open span of its row in the live level
## (LevelRoom.open_span). Unchanged outside a level or in a narrow gap.
static func fit_in_room(ci: CanvasItem, pos: Vector2, width: float, text_w: float) -> Vector2:
	if ci == null or not ci.is_inside_tree():
		return Vector2(pos.x, width)
	var lr := ci.get_tree().get_first_node_in_group(LevelRoom.GROUP) as LevelRoom
	if lr == null:
		return Vector2(pos.x, width)
	var xf := lr.get_global_transform().affine_inverse() * ci.get_global_transform()
	var k := absf(xf.get_scale().x)
	if k <= 0.0:
		return Vector2(pos.x, width)
	var mid := xf * (pos + Vector2(width * 0.5, 0.0))
	var span := lr.open_span(mid)
	var box := fit_box(mid.x, width * k, minf(text_w, width) * k, span, ROOM_MARGIN, ROOM_MIN_W)
	return Vector2(pos.x + (box.x - mid.x) / k - (box.y / k - width) * 0.5, box.y / k)

## Centre and width (level px) of a centred label box: centre `cx`, box `w`
## wide, the text in it `tw` wide, kept inside `span` (x0, x1) less `margin` a
## side. The box narrows to the gap (its text then wraps), the centre slides
## so the text clears both walls. A span narrower than `min_w` (or ZERO)
## leaves it. Pure (tested).
static func fit_box(cx: float, w: float, tw: float, span: Vector2, margin: float, min_w: float) -> Vector2:
	var x0 := span.x + margin
	var x1 := span.y - margin
	if x1 - x0 < min_w:
		return Vector2(cx, w)
	var nw := minf(w, x1 - x0)
	var half := minf(tw, nw) * 0.5
	return Vector2(clampf(cx, x0 + half, x1 - half), nw)

## One line of glow() (no wrap, no fit).
static func _glow_line(ci: CanvasItem, pos: Vector2, text: String, align: HorizontalAlignment, width: float, fs: int, fill: Color, a: float, halo: float) -> void:
	var f := font()
	var o := OUTLINES
	var fa := fill.a * a
	if halo > 0.0:
		for k in 3:
			ci.draw_string_outline(f, pos, text, align, width, fs, o[k], Color(GLOW, HALO_A[k] * halo * fa))
	ci.draw_string_outline(f, pos, text, align, width, fs, o[3], Color(INK, fa))
	ci.draw_string(f, pos, text, align, width, fs, Color(fill, fa))

## Lines of `text` (split at spaces; explicit newlines kept) each no wider
## than `width` by `measure` (text -> px), a single word wider than that alone
## on its line. Pure (tested).
static func wrap_lines(text: String, width: float, measure: Callable) -> PackedStringArray:
	var out := PackedStringArray()
	for para: String in text.split("\n"):
		var line := ""
		for word: String in para.split(" ", false):
			var cand := word if line == "" else line + " " + word
			if line != "" and float(measure.call(cand)) > width:
				out.append(line)
				line = word
			else:
				line = cand
		out.append(line)
	return out

## Multi-line glow() of `text` wrapped to `width` (top line baseline at `pos`).
static func glow_multiline(ci: CanvasItem, pos: Vector2, text: String, align: HorizontalAlignment, width: float, fs: int, fill: Color = FILL, a: float = 1.0, halo: float = 1.0) -> void:
	if text == "" or a <= 0.0:
		return
	var f := font()
	var o := OUTLINES
	var fa := fill.a * a
	if halo > 0.0:
		for k in 3:
			ci.draw_multiline_string_outline(f, pos, text, align, width, fs, -1, o[k], Color(GLOW, HALO_A[k] * halo * fa))
	ci.draw_multiline_string_outline(f, pos, text, align, width, fs, -1, o[3], Color(INK, fa))
	ci.draw_multiline_string(f, pos, text, align, width, fs, -1, Color(fill, fa))

## Size of `text` in font() at `fs`.
static func size_of(text: String, fs: int) -> Vector2:
	return font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)

## The wooden board as a 9-slice style box (null when the art is missing).
static func board_box() -> StyleBoxTexture:
	if _board == null and ResourceLoader.exists(BOARD_TEX):
		_board = StyleBoxTexture.new()
		_board.texture = load(BOARD_TEX) as Texture2D
		_board.texture_margin_left = BOARD_MARGIN.x
		_board.texture_margin_right = BOARD_MARGIN.x
		_board.texture_margin_top = BOARD_MARGIN.y
		_board.texture_margin_bottom = BOARD_MARGIN.y
	return _board

## Smallest board rect size, px (local): two margins each way at BOARD_SCALE.
static func board_min() -> Vector2:
	return BOARD_MARGIN * 2.0 * BOARD_SCALE

## Draws the wooden board filling `r` on `ci`, faded by `a`. Without the art a
## flat wood-coloured box stands in. `xf` is the draw transform `ci` is under
## (a screen-space sign passes its inverse canvas transform); it is restored.
static func board(ci: CanvasItem, r: Rect2, a: float = 1.0, xf: Transform2D = Transform2D.IDENTITY) -> void:
	var sb := board_box()
	r.size = r.size.max(board_min())
	if sb == null:
		ci.draw_rect(r, Color("#8a5a32", a))
		ci.draw_rect(r, Color(INK, a), false, 2.0)
		return
	sb.modulate_color = Color(1, 1, 1, a)
	# the art is 2x: draw the doubled rect at half scale
	ci.draw_set_transform_matrix(xf * Transform2D(0.0, Vector2.ONE * BOARD_SCALE, 0.0, r.position))
	sb.draw(ci.get_canvas_item(), Rect2(Vector2.ZERO, r.size / BOARD_SCALE))
	ci.draw_set_transform_matrix(xf)

## Board rect, px (local), that holds a text block of size `text_sz` centred on
## x = `cx` with its bottom at `bottom`. Pure.
static func board_rect(cx: float, bottom: float, text_sz: Vector2) -> Rect2:
	var sz := (text_sz + BOARD_PAD * 2.0).max(board_min())
	return Rect2(cx - sz.x * 0.5, bottom - sz.y, sz.x, sz.y)

## Letters burnt into the board at baseline `pos`: dark `ink` with a light lip
## just below (a carved groove catching the light). `ink` defaults to CARVED;
## coloured lines (a god's reward) pass their colour, darkened for the wood.
static func carved(ci: CanvasItem, pos: Vector2, text: String, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, fs: int = 16, ink: Color = CARVED, a: float = 1.0) -> void:
	if text == "" or a <= 0.0:
		return
	var f := font()
	var lip := maxf(1.0, fs * 0.06)
	ci.draw_string(f, pos + Vector2(0, lip), text, align, width, fs, Color(CARVED_LIP, 0.55 * a))
	ci.draw_string_outline(f, pos, text, align, width, fs, 3, Color(ink.darkened(0.35), 0.5 * a))
	ci.draw_string(f, pos, text, align, width, fs, Color(ink, ink.a * a))

## A line colour turned into burnt-in ink: the dark CARVED brown with 40 %
## of the colour's hue (a god's reward line keeps a hint of its sign colour but
## reads as dark letters on the wood; the coloured glyph above the door carries
## the colour itself). Pure.
static func on_wood(c: Color) -> Color:
	if c.s <= 0.12:
		return Color(CARVED, c.a)
	var out := CARVED.lerp(Color.from_hsv(c.h, 0.9, 0.42), 0.4)
	out.a = c.a
	return out

## Local y offset (>= 0) that moves a label whose top edge is at `top_local` on
## `ci` down until it clears the HUD band (HUD_TOP_1080, scaled to the view).
## 0 when it is already below it or `ci` is not in a tree.
static func below_hud(ci: CanvasItem, top_local: Vector2) -> float:
	if not ci.is_inside_tree():
		return 0.0
	var xf := ci.get_global_transform_with_canvas()
	var band := HUD_TOP_1080 * ci.get_viewport_rect().size.y / 1080.0
	return push_below(xf, top_local, band)

## below_hud's sum: local dy that puts `top_local` (under canvas transform `xf`)
## at screen y >= `band`. Pure.
static func push_below(xf: Transform2D, top_local: Vector2, band: float) -> float:
	var sy := (xf * top_local).y
	var k := absf(xf.get_scale().y)
	if sy >= band or k <= 0.0:
		return 0.0
	return (band - sy) / k
