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
