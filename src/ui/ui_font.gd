## The game's font (developer report 2026-11-28: the engine's default font read
## as unfinished). Philosopher by Jovanny Lemonad, SIL Open Font License
## (assets/fonts/philosopher/OFL.txt): Cyrillic, free for commercial use. Every
## UI draw call reads ThemeDB.fallback_font, so setting it once at start
## re-fonts the whole game; project.godot's gui/theme/custom_font covers Controls.
##
## Philosopher has no arrows, stars, circles or triangles («← →», «★☆☆», «●○»,
## «▲▼»), so those fell to whatever system font the OS offered (review r2 D25).
## SYMBOLS, a subset of DejaVu Sans Bold (assets/fonts/dejavu/LICENSE.txt), is
## set as Philosopher's own fallback: the same bundled glyphs on every machine.
class_name UiFont
extends RefCounted

const PATH: String = "res://assets/fonts/philosopher/Philosopher-Bold.ttf"
## Regular weight (Controls may load it through the theme).
const PATH_REGULAR: String = "res://assets/fonts/philosopher/Philosopher-Regular.ttf"
## Bundled symbol glyphs Philosopher lacks.
const SYMBOLS: String = "res://assets/fonts/dejavu/DejaVuSans-Bold-Symbols.ttf"

## Makes the game font the fallback for every draw call. Safe to call twice.
static func apply() -> void:
	if not ResourceLoader.exists(PATH):
		return
	var f := load(PATH) as Font
	if f:
		with_symbols(f)
		if ResourceLoader.exists(PATH_REGULAR):
			with_symbols(load(PATH_REGULAR) as Font)
		ThemeDB.fallback_font = f

## Adds the bundled symbol font to `f`'s fallbacks (once) and returns `f`.
static func with_symbols(f: Font) -> Font:
	if f == null or not ResourceLoader.exists(SYMBOLS):
		return f
	var sym := load(SYMBOLS) as Font
	if sym and not f.fallbacks.has(sym):
		var fb := f.fallbacks.duplicate()
		fb.append(sym)
		f.fallbacks = fb
	return f

## The game font with its symbol fallback (Philosopher Bold; the engine font
## only when the file is missing). Draw code calls this rather than reading
## ThemeDB.fallback_font, so it never depends on apply() having run first.
static func get_font() -> Font:
	if ResourceLoader.exists(PATH):
		var f := load(PATH) as Font
		if f:
			return with_symbols(f)
	return ThemeDB.fallback_font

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
