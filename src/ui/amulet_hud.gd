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
## Radius of the Flare-shape badge at the ring's foot, px.
const BADGE_R: float = 17.0
## The meter's one name, whatever amulet is worn (review r2 D17).
const METER_NAME: String = "Вспышка"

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
	var font: Font = UiFont.get_font()
	if amulet.is_ready():  # review P0-12: a full ring calls out, with its key
		var k := 0.5 + 0.5 * sin(_t * 6.0)
		draw_arc(o, RADIUS + WIDTH + 4.0 + 6.0 * k, 0.0, TAU, 64, Color(FILL, 0.25 + 0.35 * k), 4.0)
	# Review r2 D17: the worn amulet's own medallion fills the core in full
	# colour (it was dimmed and read as a generic meter), with the Flare shape
	# of that amulet on a small badge at the ring's foot, so ring / beam / wave /
	# knot differ at a glance. The amulet's name lives in pause → Сборка.
	if _icon:
		var ir := RADIUS - WIDTH + 6.0
		draw_texture_rect(_icon, Rect2(o - Vector2(ir, ir), Vector2(ir, ir) * 2.0), false,
			Color.WHITE if amulet.is_ready() else Color(0.95, 0.92, 0.88))
	else:
		_draw_icon(o, amulet.id, Color.WHITE, RADIUS - WIDTH - 12.0)
	var bc := o + Vector2(RADIUS * 0.72, RADIUS * 0.72)
	draw_circle(bc, BADGE_R, Color(0.08, 0.06, 0.05, 0.92))
	draw_arc(bc, BADGE_R, 0.0, TAU, 32, FILL, 2.5)
	_draw_icon(bc, amulet.id, FILL, BADGE_R - 6.0)
	# The meter has one name in every amulet: it charges the Flare (not «Коло
	# 20%» with one amulet and «Луч 20%» with another).
	draw_string_outline(font, o + Vector2(RADIUS + WIDTH + 12, 10), Loc.t(meter_text(c)), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(27), 5, Color(0.1, 0.05, 0.0))
	draw_string(font, o + Vector2(RADIUS + WIDTH + 12, 10), Loc.t(meter_text(c)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(27), Color.WHITE)
	if amulet.is_ready():
		draw_string_outline(font, o + Vector2(RADIUS + WIDTH + 12, 44), Loc.t("%s — Вспышка" % _flare_key()), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(24), 5, Color(0.1, 0.05, 0.0))
		draw_string(font, o + Vector2(RADIUS + WIDTH + 12, 44), Loc.t("%s — Вспышка" % _flare_key()), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(24), FILL)

## Key of the Flare on the device in use.
func _flare_key() -> String:
	var st := get_node_or_null("/root/Settings")
	if st == null:
		return "L"
	var dev := "pad" if not Input.get_connected_joypads().is_empty() else "kbm"
	return GameSettings.label_of(String(st.call("code_at", "flare", dev, 0)))

## Text beside the ring: the one name of the meter and its charge. Pure.
## Right edge of the widest meter line («Вспышка 100%») from the HUD origin
## at the current text scale; World places the weapon panel past it (UX-1).
static func meter_right() -> float:
	return 2.0 * (RADIUS + WIDTH) + 12.0 + UiFont.get_font().get_string_size(Loc.t(meter_text(100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(27)).x

## Box of the meter's two text lines («Вспышка 100%» and «L — Вспышка») from
## the HUD origin at the current text scale; the overlap check holds the loot
## line under it (tests/integration/ui/overlap_check_driver.gd). Pure but for the font.
static func text_box() -> Rect2:
	var font := UiFont.get_font()
	var x := 2.0 * (RADIUS + WIDTH) + 12.0
	var top := RADIUS + WIDTH + 10.0 - font.get_ascent(UiFont.px(27))
	var bottom := RADIUS + WIDTH + 44.0 + font.get_descent(UiFont.px(24))
	var w := maxf(meter_right() - x, font.get_string_size(Loc.t("L — Вспышка"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(24)).x)
	return Rect2(x, top, w, bottom - top)

static func meter_text(charge: float) -> String:
	return "%s %d%%" % [Loc.t(METER_NAME), roundi(charge)]

## The shape of the amulet's Flare, radius `r` (replaces the letter glyph):
## ring = a circle, beam = a ray, wave = an arc, knot = a twisted loop.
func _draw_icon(o: Vector2, shape: String, c: Color, r: float) -> void:
	var k := clampf(r / 26.0, 0.4, 1.0)  # line widths and the arrow head follow the size
	match shape:
		"beam":
			draw_line(o - Vector2(r, 0), o + Vector2(r - 4.0 * k, 0), c, 5.0 * k)
			draw_colored_polygon(PackedVector2Array([o + Vector2(r + 6 * k, 0), o + Vector2(r - 8 * k, -9 * k), o + Vector2(r - 8 * k, 9 * k)]), c)
		"wave":
			draw_arc(o + Vector2(-r * 0.6, r * 0.5), r, -PI * 0.45, PI * 0.05, 24, c, 4.0 * k)
			draw_arc(o + Vector2(-r * 1.0, r * 0.5), r * 1.4, -PI * 0.38, 0.0, 24, Color(c, 0.6), 3.0 * k)
		"knot":
			draw_arc(o + Vector2(-r * 0.4, 0), r * 0.5, 0.0, TAU, 24, c, 3.5 * k)
			draw_arc(o + Vector2(r * 0.4, 0), r * 0.5, 0.0, TAU, 24, c, 3.5 * k)
		_:
			draw_arc(o, r, 0.0, TAU, 32, c, 4.0 * k)
			draw_circle(o, 4.0 * k, c)
