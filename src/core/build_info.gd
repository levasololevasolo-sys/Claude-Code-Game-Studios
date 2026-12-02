## Build stamp (ТЗ-DO-02): which commit a build comes from. The CI export step
## writes assets/data/build_info.json ({version, sha, date, godot}); the file in
## the repository holds "dev" values, so a local run says so. Read once at start.
## A missing or broken file gives "dev" for every field (a WARN line in the log),
## never a crash. The stamp is shown on the main menu, the pause menu and the run
## summary and is never written to a save.
class_name BuildInfo
extends RefCounted

## Where the stamp lives.
const PATH: String = "res://assets/data/build_info.json"
## Value of a field the file does not give.
const DEV: String = "dev"
## Russian source of the stamp line; the English row is in assets/l10n/strings.csv.
const LABEL_RU: String = "Сборка {0} · {1}"
## Stamp font size (px at text scale 1; UX-1 minimum) and colour alpha.
const FONT_PX: float = 18.0
const ALPHA: float = 0.6
## Gap from the bottom-right corner (menu, pause) or the bottom edge (summary).
const MARGIN: Vector2 = Vector2(16.0, 12.0)

static var _info: Dictionary = {}
static var _loaded: bool = false

## The four fields of a stamp file's text as Strings; every field the text lacks
## (or all of them when it is not a JSON object) is "dev".
static func parse(text: String) -> Dictionary:
	var out := { "version": DEV, "sha": DEV, "date": DEV, "godot": DEV }
	var v: Variant = JSON.parse_string(text)
	if not (v is Dictionary):
		return out
	for k: String in out.keys():
		var s := str((v as Dictionary).get(k, "")).strip_edges()
		if s != "":
			out[k] = s
	return out

## Reads `path` (a missing file gives the "dev" stamp and a WARN line).
static func read(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("WARN build_info missing: %s" % path)
		return parse("")
	return parse(FileAccess.get_file_as_string(path))

## The stamp of this build, read once.
static func info() -> Dictionary:
	if not _loaded:
		_info = read()
		_loaded = true
	return _info

## Drops the cached stamp (tests).
static func reset() -> void:
	_info = {}
	_loaded = false

## `[build] 0.1.0 052edd13 2026-11-30T10:00:00Z godot 4.7.1`, the first log line.
static func log_line(d: Dictionary = {}) -> String:
	var i: Dictionary = d if not d.is_empty() else info()
	return "[build] %s %s %s godot %s" % [i.version, i.sha, i.date, i.godot]

## The stamp text in language `lang` ("ru" / "en"): «Сборка {version} · {sha}».
static func label_text(lang: String, d: Dictionary = {}) -> String:
	var i: Dictionary = d if not d.is_empty() else info()
	var prev := Loc.lang
	Loc.set_lang(lang)
	var fmt := Loc.t(LABEL_RU)
	Loc.set_lang(prev)
	return fmt.format([i.version, i.sha])

## Adds the stamp to `parent` (a 1920x1080 screen): bottom-right when `centered`
## is false, else bottom-centre. Not focusable, ignores the mouse.
static func add_label(parent: Control, centered: bool = false) -> Label:
	var l := Label.new()
	l.name = "BuildStamp"
	l.text = Loc.t(LABEL_RU).format([info().version, info().sha])
	UiFont.size_to(l, FONT_PX)
	l.add_theme_color_override("font_color", Color(0.85, 0.83, 0.75, ALPHA))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.focus_mode = Control.FOCUS_NONE
	if centered:
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.offset_top = -MARGIN.y
		l.offset_bottom = -MARGIN.y
	else:
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		l.offset_left = -MARGIN.x
		l.offset_right = -MARGIN.x
		l.offset_top = -MARGIN.y
		l.offset_bottom = -MARGIN.y
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	parent.add_child(l)
	return l
