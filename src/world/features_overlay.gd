## Screen-space part of LevelFeatures (redesign plan У-8, У-10, А-10): the
## omen banner at the location's entrance, the «Секреты n/m» counter and the
## biome event's screen art (fog wave, the Eye of Лихо, blizzard, fire tint,
## Кощей's chains). Procedural, comic ink look.
class_name FeaturesOverlay
extends Control

const INK: Color = Color("#0e0a08")
const MOON: Color = Color("#8a90c8")
## Banner line size, 1080p px (UX-2), and the screen safe margin, px.
const BANNER_FONT: int = 24
## Banner width cap and top edge when the text is enlarged (UX-1): it stays
## clear of the top-left HUD and the minimap and wraps instead.
const BANNER_MAX_W: float = 1000.0
const BANNER_LOW_Y: float = 350.0
const SAFE: float = 64.0

var features: LevelFeatures
var _banner_t: float = 0.0
var _banner_max: float = 1.0
var _counter_t: float = 0.0
var _t: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

## Shows the omen banner (and the secrets count) for `t` s.
func show_banner(t: float) -> void:
	_banner_t = t
	_banner_max = maxf(t, 0.01)

## Shows the «Секреты n/m» counter for `t` s.
func show_counter(t: float) -> void:
	_counter_t = t

func _process(dt: float) -> void:
	_t += dt
	_banner_t = maxf(0.0, _banner_t - dt)
	_counter_t = maxf(0.0, _counter_t - dt)
	queue_redraw()

func _draw() -> void:
	if features == null:
		return
	var sz := get_viewport_rect().size
	_draw_event(sz)
	var font := UiFont.get_font()
	var om := features.omen
	if _banner_t > 0.0:
		# UX-2: one line for omen_line_s s (the «Секреты» count moved to «Сборка»).
		var a := clampf(_banner_t, 0.0, 1.0) * clampf((_banner_max - _banner_t) * 3.0, 0.0, 1.0)
		var title := Loc.t(banner_line(om))
		var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(BANNER_FONT)).x
		var bw := clampf(tw + 110.0, 520.0, sz.x - 2.0 * SAFE)
		# UX-1: larger text keeps the banner narrow (it wraps and grows down)
		# and moves it under the top-left HUD, which grows with the text.
		var k := GameSettings.text_mult
		var lines := 1
		if k > 1.0:
			bw = minf(bw, BANNER_MAX_W)
			lines = maxi(1, roundi(font.get_multiline_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, bw - 96.0, UiFont.px(BANNER_FONT)).y / font.get_height(UiFont.px(BANNER_FONT))))
		var lh := font.get_height(UiFont.px(BANNER_FONT))
		var r := Rect2(sz.x * 0.5 - bw * 0.5, 104.0 if k <= 1.0 else BANNER_LOW_Y, bw, 72.0 + lh * (lines - 1))
		draw_rect(r, Color(0.05, 0.05, 0.1, 0.9 * a))
		draw_rect(r, Color(INK, a), false, 6.0)
		draw_rect(r.grow(-5), Color(MOON, 0.8 * a), false, 2.0)
		_moon(r.position + Vector2(40, 36), 1.0, a, String(om.get("id", "")))
		if lines <= 1:
			draw_string(font, r.position + Vector2(80, 46), title, HORIZONTAL_ALIGNMENT_LEFT, bw - 96.0, UiFont.px(BANNER_FONT), Color(1.0, 0.93, 0.78, a))
		else:
			draw_multiline_string(font, r.position + Vector2(80, 46 - lh * 0.25), title, HORIZONTAL_ALIGNMENT_LEFT, bw - 96.0, UiFont.px(BANNER_FONT), lines, Color(1.0, 0.93, 0.78, a))
	elif not om.is_empty():
		# UX-2: after the banner the omen folds into a moon icon left of the timer.
		var tw2 := font.get_string_size(Loc.t("До третьих петухов 0:00"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(30)).x
		var tx := RoosterHut.timer_x(sz.x * 0.5, tw2, RoosterHut.panel_right(RoosterHut.world_of(self)))
		_moon(Vector2(tx - tw2 * 0.5 - 34.0, 54), 0.7, 1.0, String(om.get("id", "")))
	if _counter_t > 0.0:
		var a2 := clampf(_counter_t, 0.0, 1.0)
		var r2 := Rect2(sz.x - 250, 210, 220, 44)
		draw_rect(r2, Color(0.05, 0.05, 0.1, 0.88 * a2))
		draw_rect(r2, Color(INK, a2), false, 5.0)
		draw_rect(r2.grow(-4), Color("#bfe0ff", 0.8 * a2), false, 1.5)
		draw_string(font, r2.position + Vector2(16, 30), Loc.t(RoomMutators.counter_text(features.secrets_found, features.secrets_total)), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(20), Color(1, 1, 1, a2))

## The banner's single line: «Примета: Имя — строка», or the quiet day. Pure.
static func banner_line(om: Dictionary) -> String:
	if om.is_empty():
		return "Тихий день: примет нет"
	var line := String(om.get("line", ""))
	# QA-05: name and line are translated apart (the glued line has no row).
	return Loc.t("Примета: %s") % Loc.t(String(om.get("name", ""))) + ((" — " + Loc.t(line)) if line != "" else "")

## The moon sign at `c` (scale `k`, alpha `a`): full for «Полнолуние», else a sickle.
func _moon(c: Vector2, k: float, a: float, id: String) -> void:
	draw_circle(c, 22.0 * k, Color(INK, a))
	draw_circle(c, 18.0 * k, Color("#e8e4ff", a))
	if id != "polnolunie":
		draw_circle(c + Vector2(9, -4) * k, 16.0 * k, Color(0.05, 0.05, 0.1, a))

func _draw_event(sz: Vector2) -> void:
	var ev := features.event
	var st := features.ev_state
	var k := BiomeEventRules.strength(ev, st)
	if k <= 0.0:
		return
	var font := ThemeDB.fallback_font
	if String(st.state) == BiomeEventRules.WARN:
		draw_string(font, Vector2(0, 90), Loc.t(String(ev.get("name", "")) + "…"), HORIZONTAL_ALIGNMENT_CENTER, sz.x, UiFont.px(22), Color(0.85, 0.88, 1.0, 0.4 + k))
	match String(ev.get("id", "")):
		"fog_wave":
			# A wall of fog rolling from left to right across the screen.
			var span := float(ev.get("active", 7.0)) + float(ev.get("warn", 2.0))
			var prog := (float(st.t) + (float(ev.get("warn", 2.0)) if String(st.state) == BiomeEventRules.ACTIVE else 0.0)) / span
			var cx := lerpf(-sz.x * 0.4, sz.x * 1.4, prog)
			for j in 7:
				var y := sz.y * (0.2 + j * 0.12)
				var rr := 160.0 + 40.0 * sin(j * 1.7)
				var c := Vector2(cx + sin(_t * 0.8 + j) * 60.0 - j * 30.0, y)
				draw_circle(c, rr + 6.0, Color(INK, 0.25 * k))
				draw_circle(c, rr, Color(0.62, 0.68, 0.82, 0.32 * k))
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.55, 0.6, 0.75, 0.12 * k))
		"likho_eye":
			var c2 := Vector2(sz.x * 0.5, sz.y * 0.16)
			var w := 260.0
			var hgt := 70.0 * k
			var lid := PackedVector2Array()
			for j in 17:
				var a := float(j) / 16.0
				lid.append(c2 + Vector2(lerpf(-w, w, a), -sin(a * PI) * hgt))
			for j in range(16, -1, -1):
				var a3 := float(j) / 16.0
				lid.append(c2 + Vector2(lerpf(-w, w, a3), sin(a3 * PI) * hgt))
			draw_colored_polygon(lid, Color(0.75, 0.62, 0.55, 0.55 * k))
			draw_circle(c2 + Vector2(sin(_t * 0.7) * 60.0, 0), 52.0 * k, Color(0.8, 0.2, 0.1, 0.8 * k))
			draw_circle(c2 + Vector2(sin(_t * 0.7) * 60.0, 0), 18.0 * k, Color(INK, k))
			lid.append(lid[0])
			draw_polyline(lid, Color(INK, k), 8.0)
		"blizzard":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.85, 0.9, 1.0, 0.1 * k))
			for j in 90:
				var x := fmod(j * 137.0 - _t * 900.0, sz.x + 200.0)
				if x < -200.0:
					x += sz.x + 200.0
				var y2 := fmod(j * 71.0 + _t * 260.0, sz.y)
				draw_line(Vector2(x, y2), Vector2(x + 46, y2 - 10), Color(1, 1, 1, 0.55 * k), 2.0)
		"fire_rain":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.45, 0.15, 0.1 * k))
		"chains":
			for j in 5:
				var top := Vector2(sz.x * (0.1 + j * 0.2), -10)
				var ang := sin(_t * 0.9 + j * 1.3) * 0.25
				var dir := Vector2(sin(ang), cos(ang))
				for n in 14:
					var p := top + dir * (n * 26.0)
					var r := Rect2(p - Vector2(8, 13), Vector2(16, 26))
					draw_rect(r, Color(INK, 0.85 * k), false, 6.0)
					draw_rect(r, Color(0.45, 0.48, 0.6, 0.6 * k), false, 2.0)
