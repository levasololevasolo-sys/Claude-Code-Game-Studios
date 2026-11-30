## The game's fonts (task «шрифты», 2026-11-30; samples in
## /mnt/project-files/last-lumen/ux/fonts/). All SIL Open Font License, Cyrillic
## + Latin, free for commercial use; the licence sits next to each file.
##   - Text (get_font): PT Serif Bold by ParaType (assets/fonts/ptserif/OFL.txt),
##     a Russian book serif that stays crisp at 14-18 px and at 150 % text.
##   - Headings (title): Ruslan Display by Oleg Snarsky et al.
##     (assets/fonts/ruslandisplay/OFL.txt), a Slavic vyaz-like display face for
##     screen titles, names and the logo only, never body text.
## apply() sets ThemeDB.fallback_font once at start; project.godot's
## gui/theme/custom_font covers Controls. Draw code calls get_font()/title()
## rather than reading ThemeDB.fallback_font, so it never depends on apply().
##
## Neither face has arrows, stars, circles or triangles («← →», «★☆☆», «●○»,
## «▲▼») (review r2 D25). SYMBOLS, a subset of DejaVu Sans Bold
## (assets/fonts/dejavu/LICENSE.txt), is every font's last fallback: the same
## bundled glyphs on every machine. The title font falls back to the text font
## first, so a glyph Ruslan lacks still comes out in the game's serif.
class_name UiFont
extends RefCounted

## Text font (bold weight: the HUD and every draw_string).
const PATH: String = "res://assets/fonts/ptserif/PTSerif-Bold.ttf"
## Regular weight (Controls may load it through the theme).
const PATH_REGULAR: String = "res://assets/fonts/ptserif/PTSerif-Regular.ttf"
## Real italic (story captions).
const PATH_ITALIC: String = "res://assets/fonts/ptserif/PTSerif-Italic.ttf"
## Heading font (title()).
const PATH_TITLE: String = "res://assets/fonts/ruslandisplay/RuslanDisplay-Regular.ttf"
## Bundled symbol glyphs the game fonts lack.
const SYMBOLS: String = "res://assets/fonts/dejavu/DejaVuSans-Bold-Symbols.ttf"

static var _text: Font
static var _title: Font

## Makes the text font the fallback for every draw call. Safe to call twice.
static func apply() -> void:
	var f := get_font()
	if f and f != ThemeDB.fallback_font:
		ThemeDB.fallback_font = f

## Adds the bundled symbol font to `f`'s fallbacks (once) and returns `f`.
static func with_symbols(f: Font) -> Font:
	if f == null or not ResourceLoader.exists(SYMBOLS):
		return f
	return with_fallbacks(f, [load(SYMBOLS) as Font])

## Appends each font of `extra` that `f` does not already list to `f`'s
## fallbacks, in order, and returns `f` (null entries are skipped).
static func with_fallbacks(f: Font, extra: Array) -> Font:
	if f == null:
		return f
	var fb := f.fallbacks.duplicate()
	for e: Variant in extra:
		var x := e as Font
		if x and x != f and not fb.has(x):
			fb.append(x)
	if fb.size() != f.fallbacks.size():
		f.fallbacks = fb
	return f

## Loads `path` as a Font, or null when the file is missing.
static func load_font(path: String) -> Font:
	return load(path) as Font if ResourceLoader.exists(path) else null

## The text font with its symbol fallback (PT Serif Bold; the engine font only
## when the file is missing). Loaded once.
static func get_font() -> Font:
	if _text == null:
		_text = with_symbols(load_font(PATH))
	return _text if _text else ThemeDB.fallback_font

## The heading font (Ruslan Display) for screen titles, names and the logo,
## falling back to the text font, then the symbols; the text font when the file
## is missing. Loaded once.
static func title() -> Font:
	if _title == null:
		var t := load_font(PATH_TITLE)
		if t:
			_title = with_symbols(with_fallbacks(t, [load_font(PATH)]))
	return _title if _title else get_font()

## A font of the game's family with the symbol fallback: `path` (e.g.
## PATH_REGULAR, PATH_ITALIC), or get_font() when the file is missing.
static func variant(path: String) -> Font:
	var f := load_font(path)
	return with_symbols(f) if f else get_font()

## Sets `c`'s "font" override to the heading font. Returns `c`.
static func title_to(c: Control) -> Control:
	c.add_theme_font_override("font", title())
	return c

# ---------------- text scale (UX-1) ----------------

## Meta key holding a Control's / Theme's unscaled font size.
const META_BASE: StringName = &"ui_font_base"

## `base` font size under the player's «Размер текста» (GameSettings.text_mult:
## 1.0 / 1.15 / 1.3 / 1.5). Every draw_string and font-size override goes
## through it. Takes a float so computed sizes pass straight in.
static func px(base: float) -> int:
	return px_at(base, GameSettings.text_mult)

## `base` scaled by `k`, rounded. Pure (tests).
static func px_at(base: float, k: float) -> int:
	return roundi(base * k)

## Sets `c`'s "font_size" override to px(`base`) and remembers `base`, so
## rescale_tree() can re-size it when the text scale changes. Returns `c`.
static func size_to(c: Control, base: float) -> Control:
	c.set_meta(META_BASE, base)
	c.add_theme_font_size_override("font_size", px(base))
	return c

## Sets `th.default_font_size` to px(`base`) and remembers `base`. Returns `th`.
static func theme_size(th: Theme, base: float) -> Theme:
	th.set_meta(META_BASE, base)
	th.default_font_size = px(base)
	return th

## Applies a changed text scale live (Settings.apply calls it): every tracked
## Control and Theme under `n` gets its size again and every CanvasItem redraws.
static func rescale_tree(n: Node) -> void:
	if n is Control:
		var c := n as Control
		if c.has_meta(META_BASE):
			c.add_theme_font_size_override("font_size", px(float(c.get_meta(META_BASE))))
		if c.theme and c.theme.has_meta(META_BASE):
			c.theme.default_font_size = px(float(c.theme.get_meta(META_BASE)))
	if n is CanvasItem:
		(n as CanvasItem).queue_redraw()
	for ch in n.get_children():
		rescale_tree(ch)

## Font size for one line of `text` in `width` px: px(`base`), shrunk a pixel
## at a time until it fits, never under `floor_px` (UX-1: a fixed-width card
## keeps its one-line title whole at 150 % instead of cutting it).
static func fit(font: Font, text: String, width: float, base: float, floor_px: int = 18) -> int:
	var fs := px(base)
	while fs > floor_px and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	return fs

## Extra vertical room a header block needs at the current text scale:
## `per_step` px for every +50 % of text (0 at 100 %).
static func lift(per_step: float) -> float:
	return (GameSettings.text_mult - 1.0) * 2.0 * per_step

## Font size for `text` wrapped to `width` so the block is at most `max_h` px
## tall: px(`base`), shrunk until it fits, never under `floor_px` (UX-1: a card
## description grows into its free room, then shrinks, never under the line
## below it).
static func fit_block(font: Font, text: String, width: float, base: float, max_h: float, floor_px: int = 18) -> int:
	var fs := px(base)
	while fs > floor_px and font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, fs).y > max_h:
		fs -= 1
	return fs
