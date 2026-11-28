## The game's font (developer report 2026-11-28: the engine's default font read
## as unfinished). Philosopher by Jovanny Lemonad, SIL Open Font License
## (assets/fonts/philosopher/OFL.txt): Cyrillic, free for commercial use. Every
## UI draw call reads ThemeDB.fallback_font, so setting it once at start
## re-fonts the whole game; project.godot's gui/theme/custom_font covers Controls.
class_name UiFont
extends RefCounted

const PATH: String = "res://assets/fonts/philosopher/Philosopher-Bold.ttf"

## Makes the game font the fallback for every draw call. Safe to call twice.
static func apply() -> void:
	if not ResourceLoader.exists(PATH):
		return
	var f := load(PATH) as Font
	if f:
		ThemeDB.fallback_font = f
