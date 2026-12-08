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
		PaintFx.rect(self, r, Color(0.05, 0.05, 0.1, 0.9 * a))
		PaintFx.rect(self, r, Color(INK, a), false, 6.0)
		PaintFx.rect(self, r.grow(-5), Color(MOON, 0.8 * a), false, 2.0)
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
		PaintFx.rect(self, r2, Color(0.05, 0.05, 0.1, 0.88 * a2))
		PaintFx.rect(self, r2, Color(INK, a2), false, 5.0)
		PaintFx.rect(self, r2.grow(-4), Color("#bfe0ff", 0.8 * a2), false, 1.5)
		draw_string(font, r2.position + Vector2(16, 30), Loc.t(RoomMutators.counter_text(features.secrets_found, features.secrets_total)), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(20), Color(1, 1, 1, a2))

## The banner's single line: «Примета: Имя — строка», or the quiet day. Pure.
static func banner_line(om: Dictionary) -> String:
	if om.is_empty():
		return "Тихий день: примет нет"
	var line := String(om.get("line", ""))
	# QA-05: name and line are translated apart (the glued line has no row).
	return Loc.t("Примета: %s") % Loc.t(String(om.get("name", ""))) + ((" — " + Loc.t(line)) if line != "" else "")

## The omen sign's body: "sun" in a day location (owner 2026-11-30: day
## locations; the sky has no moon there) unless the omen is a moon phase,
## else "full" for «Полнолуние» and "sickle" otherwise. Pure.
## E.g. sign_kind("sorochiy", "day") == "sun"; sign_kind("novolunie", "day") == "sickle".
static func sign_kind(id: String, time: String) -> String:
	if id == "polnolunie":
		return "full"
	if time == "day" and id != "novolunie":
		return "sun"
	return "sickle"

## The omen sign at `c` (scale `k`, alpha `a`): a sun by day, else the moon
## (full for «Полнолуние», a sickle otherwise).
func _moon(c: Vector2, k: float, a: float, id: String) -> void:
	var w := RoosterHut.world_of(self) as World
	var kind := sign_kind(id, w.time_of_day if w else TimeOfDay.DEFAULT)
	if kind == "sun":
		for i in 8:
			var d := Vector2.from_angle(TAU * float(i) / 8.0)
			PaintFx.line(self, c + d * 17.0 * k, c + d * 27.0 * k, Color(INK, a), 6.0 * k, true)
			PaintFx.line(self, c + d * 18.0 * k, c + d * 25.0 * k, Color("#ffd36a", a), 3.0 * k, true)
		PaintFx.circle(self, c, 16.0 * k, Color(INK, a))
		PaintFx.circle(self, c, 13.0 * k, Color("#ffe08a", a))
		return
	PaintFx.circle(self, c, 22.0 * k, Color(INK, a))
	PaintFx.circle(self, c, 18.0 * k, Color("#e8e4ff", a))
	if kind != "full":
		PaintFx.circle(self, c + Vector2(9, -4) * k, 16.0 * k, Color(0.05, 0.05, 0.1, a))

func _draw_event(sz: Vector2) -> void:
	var ev := features.event
	var st := features.ev_state
	var k := BiomeEventRules.strength(ev, st)
	if k <= 0.0:
		return
	var font := UiFont.get_font()
	if String(st.state) == BiomeEventRules.WARN:
		draw_string(font, Vector2(0, 90), Loc.t(String(ev.get("name", "")) + "…"), HORIZONTAL_ALIGNMENT_CENTER, sz.x, UiFont.px(22), Color(0.85, 0.88, 1.0, 0.4 + k))
	match String(ev.get("id", "")):
		"fog_wave":
			# Owner 2026-11-30: the screen-space fog discs (grey-blue circles
			# with an ink rim over the frame and the HUD) are removed; the wave
			# reads by its warning line and the Навь it adds (dark_add, thins the ward).
			pass
		"likho_eye":
			# The painted evil eye of Лихо (PhaseFx.draw_evil_eye), the same one
			# as at his phase change and over his arena: it opens with the
			# event, blinks, and its iris roams the room.
			var c2 := Vector2(sz.x * 0.5, sz.y * 0.16)
			var open := k * PhaseFx.eye_open(1.0, _t)
			PhaseFx.draw_evil_eye(self, c2, 200.0, open, Vector2(sin(_t * 0.7), 0.25 * sin(_t * 0.43)), k, Color("#ff5a2a"))
		"blizzard":
			# Bug 17: under a roof or underground only a little snow drifts by.
			var pl: Player = features.world.player if features.world else null
			if pl and is_instance_valid(pl) and features.sheltered(pl.position, features.lr.room_at(pl.position)):
				k *= 0.2
			PaintFx.rect(self, Rect2(Vector2.ZERO, sz), Color(0.85, 0.9, 1.0, 0.1 * k))
			for j in 90:
				var x := fmod(j * 137.0 - _t * 900.0, sz.x + 200.0)
				if x < -200.0:
					x += sz.x + 200.0
				var y2 := fmod(j * 71.0 + _t * 260.0, sz.y)
				PaintFx.line(self, Vector2(x, y2), Vector2(x + 46, y2 - 10), Color(1, 1, 1, 0.55 * k), 2.0)
		"fire_rain":
			PaintFx.rect(self, Rect2(Vector2.ZERO, sz), Color(1.0, 0.45, 0.15, 0.1 * k))
		"chains":
			for j in 5:
				var top := Vector2(sz.x * (0.1 + j * 0.2), -10)
				var ang := sin(_t * 0.9 + j * 1.3) * 0.25
				var dir := Vector2(sin(ang), cos(ang))
				# forged links: an open oval, then one seen edge-on, in turn
				for n in 16:
					var p := top + dir * (n * 22.0)
					if n % 2 == 0:
						draw_set_transform(p, ang, Vector2(0.62, 1.0))
						PaintFx.arc(self, Vector2.ZERO, 13.0, 0.0, TAU, 16, Color(INK, 0.9 * k), 7.0)
						PaintFx.arc(self, Vector2.ZERO, 13.0, 0.0, TAU, 16, Color(0.42, 0.42, 0.46, 0.95 * k), 3.5)
						PaintFx.arc(self, Vector2.ZERO, 13.0, PI * 1.1, PI * 1.5, 6, Color(0.82, 0.84, 0.92, 0.7 * k), 1.5)
						draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
					else:
						PaintFx.line(self, p - dir * 12.0, p + dir * 12.0, Color(INK, 0.9 * k), 9.0)
						PaintFx.line(self, p - dir * 11.0, p + dir * 11.0, Color(0.36, 0.36, 0.4, 0.95 * k), 4.5)
