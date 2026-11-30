## HUD panel of the hero's two weapon slots (GDD weapons-and-loot §3.5 «В HUD»,
## §6 HUD): main weapon name in its rarity colour with the affix prefix and
## ★☆☆ stars; secondary weapon with stars, a cooldown bar and its key. The god
## whose status it carries (edge case 8) moved to the pause «Сборка» page (P1-11). Drawn in 1080p screen px.
class_name WeaponHud
extends Control

var hero: Player

const W: float = 420.0
## Weapon icon size, px, and the text column right of it.
const ICON: float = 54.0
const TEXT_X: float = 102.0
## Smallest text size on the panel, 1080p px (UX review 2026-11-29).
const SMALL: int = 22
## Empty secondary slot line.
const NO_SUB: String = "доп. оружия нет"
const ICONS: String = "res://assets/art/icons/weapons/weapon_icons.json"
static var _icons: Dictionary = {}

## Painted icon of weapon `id` (tools/asset-pipeline/navart/icons.py), null when none.
static func icon(id: String) -> Texture2D:
	if _icons.is_empty():
		var d: Variant = null
		if FileAccess.file_exists(ICONS):
			d = JSON.parse_string(FileAccess.get_file_as_string(ICONS))
		_icons = d if d is Dictionary else { "_": true }
	var p := String(_icons.get(id, ""))
	return load(p) as Texture2D if p != "" and ResourceLoader.exists(p) else null

## Icons of the current weapons, loaded outside _draw (a texture first loaded
## inside _draw stays blank on the compatibility renderer).
var _wi: Texture2D
var _si: Texture2D

func _process(_dt: float) -> void:
	if hero and is_instance_valid(hero):
		_wi = icon(hero.weapon.id) if hero.weapon else null
		_si = icon(hero.sub.id) if hero.sub else null
	queue_redraw()

var _wide: float = 0.0

## Vertical layout factor: the text scale (UX-1), so taller lines push the
## rows down instead of overlapping.
var _k: float = 1.0

func _draw() -> void:
	if hero == null or not is_instance_valid(hero):
		return
	# UX review 2026-11-29: the icon sits right beside the name (it floated at
	# the far edge), the panel hugs its content, small texts at 22 px or more
	# (about 15 px at 720p).
	_k = GameSettings.text_mult
	var font := UiFont.get_font()
	var w := hero.weapon
	var s := hero.sub
	var kind := String(w.row().get("kind_name", w.body().get("name", ""))) if w else ""
	var wide := TEXT_X + 120.0
	# UX-2: the U slot shows with a sub in hand or after the «sub» lesson.
	var show_u := s != null or HudReveal.sub_slot(HudReveal.staged(), false, HudReveal.flags(), HudReveal.live())
	if w:
		wide = maxf(wide, TEXT_X + font.get_string_size(Loc.t(w.title()), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(26)).x)
		wide = maxf(wide, TEXT_X + 70.0 + font.get_string_size(Loc.t(kind), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(SMALL)).x)
	if s:
		wide = maxf(wide, TEXT_X + font.get_string_size(Loc.t(s.title()), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(24)).x + 70.0)
	elif show_u:
		wide = maxf(wide, 40.0 + 24.0 * (GameSettings.text_mult - 1.0) + font.get_string_size(Loc.t(NO_SUB), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(SMALL)).x)
	wide = minf(wide + 14.0, W)
	_wide = wide
	draw_rect(Rect2(0, 0, wide, (124 if show_u else 64) * _k), Color(0.03, 0.05, 0.06, 0.72))
	key_cap(self, font, Vector2(8, 18 * _k), "J")
	if w:
		if _wi:
			draw_texture_rect(_wi, Rect2(40, 4 * _k, ICON, ICON), false)
		draw_string(font, Vector2(TEXT_X, 28 * _k), Loc.t(w.title()), HORIZONTAL_ALIGNMENT_LEFT, W - TEXT_X, UiFont.px(26), w.colour() if w.q < 3 else Color("#ffd27a"))
		WeaponDrop.draw_stars(self, Vector2(TEXT_X, 44 * _k), w.q, 8.0)
		draw_string(font, Vector2(TEXT_X + 70, 54 * _k), Loc.t(kind), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(SMALL), Color(0.95, 0.93, 0.87, 0.92))
	_draw_spare(font)
	if not show_u:
		return
	key_cap(self, font, Vector2(8, 80 * _k), "U")
	if s == null:
		draw_string(font, Vector2(40 + 24.0 * (_k - 1.0), 101 * _k), Loc.t(NO_SUB), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(SMALL), Color(0.95, 0.93, 0.87, 0.85))
		return
	if _si:
		draw_texture_rect(_si, Rect2(40, 66 * _k, ICON, ICON), false)
	draw_string(font, Vector2(TEXT_X, 92 * _k), Loc.t(s.title()), HORIZONTAL_ALIGNMENT_LEFT, W - TEXT_X - 70, UiFont.px(24), s.colour() if s.q < 3 else Color("#ffd27a"))
	WeaponDrop.draw_stars(self, Vector2(wide - 70, 86 * _k), s.q, 7.0)
	var k := clampf(1.0 - hero.sub_cd / maxf(s.cooldown(), 0.01), 0.0, 1.0)
	var bw := wide - TEXT_X - 14.0
	draw_rect(Rect2(TEXT_X, 104 * _k, bw, 8), Color(1, 1, 1, 0.15))
	draw_rect(Rect2(TEXT_X, 104 * _k, bw * k, 8), Color("#ffd27a") if k >= 1.0 else Color(0.8, 0.8, 0.8, 0.7))

## The second hand (overhaul plan Б-2): its key, its name, and a bar of
## «свежая рука» while it lasts.
## Screen x of the panel's right edge (with the spare box when it shows), so
## the top-centre timer can keep clear of it at large text (UX-1).
func right_edge() -> float:
	if not visible or hero == null or not is_instance_valid(hero):
		return 0.0
	var r := _wide
	if hero.hands != null and hero.hands.spare != null:
		r = _wide + 8.0 + 300.0 * _k
	return global_position.x + r

func _draw_spare(font: Font) -> void:
	var hs := hero.hands
	if hs == null or hs.spare == null:
		return
	# a box to the right of the main panel (under it, it covered the HP bar)
	var x := _wide + 8.0
	var fresh := hs.fresh()
	draw_rect(Rect2(x, 0, 300 * _k, (52 if not fresh else 66) * _k), Color(0.03, 0.05, 0.06, 0.72))
	key_cap(self, font, Vector2(x + 8, 6 * _k), "Tab", 16)
	draw_string(font, Vector2(x + 8, 46 * _k), Loc.t(hs.spare.title()), HORIZONTAL_ALIGNMENT_LEFT, 284 * _k, UiFont.px(SMALL), hs.spare.colour().lerp(Color(0.6, 0.6, 0.7), 0.35))
	draw_string(font, Vector2(x + 64, 26 * _k), Loc.t("запасная рука"), HORIZONTAL_ALIGNMENT_LEFT, 228 * _k, UiFont.px(18), Color(0.85, 0.82, 0.72, 0.8))
	if fresh:
		var k := hs.fresh_t / maxf(float(hs.cfg.fresh_time), 0.01)
		draw_rect(Rect2(x + 8, 54 * _k, 150, 6), Color(0.05, 0.04, 0.03, 0.8))
		draw_rect(Rect2(x + 8, 54 * _k, 150 * k, 6), Color("#7fe3ff"))
		draw_string(font, Vector2(x + 166, 62 * _k), Loc.t("свежая рука"), HORIZONTAL_ALIGNMENT_LEFT, 130 * _k, UiFont.px(18), Color("#7fe3ff"))

## A key drawn as a small key cap at `pos` (top left), so «I» or «J» never read
## as a bare stroke (review r2 D11). Static: other HUD pieces reuse it.
static func key_cap(ci: CanvasItem, font: Font, pos: Vector2, key: String, fs: int = 18) -> void:
	var w := maxf(26.0, font.get_string_size(Loc.t(key), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs)).x + 12.0)
	var r := Rect2(pos, Vector2(w, 26))
	ci.draw_rect(r, Color(0.9, 0.86, 0.76, 0.16))
	ci.draw_rect(r, Color(0.9, 0.86, 0.76, 0.75), false, 2.0)
	ci.draw_string(font, Vector2(pos.x, pos.y + 19), Loc.t(key), HORIZONTAL_ALIGNMENT_CENTER, w, UiFont.px(fs), Color(1, 0.97, 0.9))
