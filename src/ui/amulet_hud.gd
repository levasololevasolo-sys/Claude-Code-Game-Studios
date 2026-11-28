## Placeholder HUD charge ring of the amulet (GDD amulet-and-flare §6 HUD row:
## scale to the cap, a mark at 100, a second colour for overcharge, the shape
## glyph). Reads the injected Amulet (architecture §4 "injected reference"); never
## calls gameplay. Laid out in 1080p screen px (ADR-0004). Final art: design/ux/hud.md.
class_name AmuletHud
extends Control

const RADIUS: float = 52.0
const WIDTH: float = 12.0
const FILL := Color("#ffd27a")
const OVER := Color("#ff8a3c")
const EMPTY := Color(1, 1, 1, 0.12)
const MARK := Color(1, 1, 1, 0.9)

## The hero's amulet (null = draw nothing).
var amulet: Amulet
var _t: float = 0.0
## Painted medallion of the current amulet (tools/asset-pipeline/icons/amulets.py),
## loaded here and not in _draw (a texture first loaded in _draw stays blank).
var _icon: Texture2D
var _icon_id: String = ""

## Path of the painted medallion of amulet `id` (pure).
static func icon_path(id: String) -> String:
	return "res://assets/art/icons/amulets/amulet_%s.png" % id

func _ready() -> void:
	_sync_icon()

func _sync_icon() -> void:
	if amulet and amulet.id != _icon_id:
		_icon_id = amulet.id
		var p := icon_path(_icon_id)
		_icon = load(p) as Texture2D if ResourceLoader.exists(p) else null

func _process(dt: float) -> void:
	_t += dt
	if amulet:
		amulet.tick(dt)
		_sync_icon()
	queue_redraw()

func _draw() -> void:
	if amulet == null:
		return
	var ready := amulet.ready_at()
	var c := amulet.charge
	var shake := Vector2(sin(_t * 90.0) * 5.0, 0.0) if amulet.fizzle_t > 0.0 else Vector2.ZERO
	var o := Vector2(RADIUS + WIDTH, RADIUS + WIDTH) + shake
	var top := -PI / 2.0
	# The ring spans 0..cap; the 0..100 part is gold, the overcharge part orange.
	var span := TAU * 0.9
	var cap := maxf(amulet.cap, ready)
	var a_ready := top + span * ready / cap
	draw_arc(o, RADIUS, top, top + span, 64, EMPTY, WIDTH)
	draw_arc(o, RADIUS, top, top + span * minf(c, ready) / cap, 64, FILL, WIDTH)
	if c > ready:
		draw_arc(o, RADIUS, a_ready, top + span * c / cap, 32, OVER, WIDTH)
	var m := Vector2(cos(a_ready), sin(a_ready))
	draw_line(o + m * (RADIUS - WIDTH), o + m * (RADIUS + WIDTH), MARK, 3.0)
	var core := Color(FILL, 0.25)
	if amulet.is_ready():
		core = Color(OVER if amulet.is_over() else FILL, 0.55 + 0.35 * sin(_t * (14.0 if amulet.is_over() else 6.0)))
	draw_circle(o, RADIUS - WIDTH, core)
	var font: Font = ThemeDB.fallback_font
	if amulet.is_ready():  # review P0-12: a full ring calls out, with its key
		var k := 0.5 + 0.5 * sin(_t * 6.0)
		draw_arc(o, RADIUS + WIDTH + 4.0 + 6.0 * k, 0.0, TAU, 64, Color(FILL, 0.25 + 0.35 * k), 4.0)
	if _icon:
		var ir := RADIUS - WIDTH + 2.0
		draw_texture_rect(_icon, Rect2(o - Vector2(ir, ir), Vector2(ir, ir) * 2.0), false,
			Color.WHITE if amulet.is_ready() else Color(0.78, 0.74, 0.7))
	else:
		_draw_icon(o, amulet.id, Color.WHITE)
	draw_string(font, o + Vector2(RADIUS + WIDTH + 12, 10), "%s  %d%%" % [amulet.display_name(), roundi(c)],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color.WHITE)
	if amulet.is_ready():
		draw_string_outline(font, o + Vector2(RADIUS + WIDTH + 12, 44), "%s — Вспышка" % _flare_key(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 5, Color(0.1, 0.05, 0.0))
		draw_string(font, o + Vector2(RADIUS + WIDTH + 12, 44), "%s — Вспышка" % _flare_key(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, FILL)

## Key of the Flare on the device in use.
func _flare_key() -> String:
	var st := get_node_or_null("/root/Settings")
	if st == null:
		return "L"
	var dev := "pad" if not Input.get_connected_joypads().is_empty() else "kbm"
	return GameSettings.label_of(String(st.call("code_at", "flare", dev, 0)))

## The shape of the amulet's Flare in the core (replaces the letter glyph):
## ring = a circle, beam = a ray, wave = an arc, knot = a twisted loop.
func _draw_icon(o: Vector2, shape: String, c: Color) -> void:
	var r := RADIUS - WIDTH - 12.0
	match shape:
		"beam":
			draw_line(o - Vector2(r, 0), o + Vector2(r, 0), c, 5.0)
			draw_colored_polygon(PackedVector2Array([o + Vector2(r + 6, 0), o + Vector2(r - 8, -9), o + Vector2(r - 8, 9)]), c)
		"wave":
			draw_arc(o + Vector2(-r * 0.6, r * 0.5), r, -PI * 0.45, PI * 0.05, 24, c, 4.0)
			draw_arc(o + Vector2(-r * 1.0, r * 0.5), r * 1.4, -PI * 0.38, 0.0, 24, Color(c, 0.6), 3.0)
		"knot":
			draw_arc(o + Vector2(-r * 0.4, 0), r * 0.5, 0.0, TAU, 24, c, 3.5)
			draw_arc(o + Vector2(r * 0.4, 0), r * 0.5, 0.0, TAU, 24, c, 3.5)
		_:
			draw_arc(o, r, 0.0, TAU, 32, c, 4.0)
			draw_circle(o, 4.0, c)
