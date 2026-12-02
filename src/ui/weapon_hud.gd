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
	# The U slot shows only with a sub in hand (user 2026-11-30).
	var show_u := HudReveal.sub_slot(s != null)
	if w:
		wide = maxf(wide, TEXT_X + font.get_string_size(Loc.t(w.title()), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(26)).x)
		wide = maxf(wide, TEXT_X + 70.0 + font.get_string_size(Loc.t(kind), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(SMALL)).x)
	if s:
		wide = maxf(wide, TEXT_X + font.get_string_size(Loc.t(s.title()), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(24)).x + 70.0)
	wide = minf(wide + 14.0, W)
	_wide = wide
	_plate(Rect2(0, 0, wide, (124 if show_u else 64) * _k))
	key_cap(self, font, Vector2(8, 18 * _k), _key("strike", "J"))
	if w:
		if _wi:
			draw_texture_rect(_wi, Rect2(40, 4 * _k, ICON, ICON), false)
		draw_string(font, Vector2(TEXT_X, 28 * _k), Loc.t(w.title()), HORIZONTAL_ALIGNMENT_LEFT, W - TEXT_X, UiFont.px(26), w.colour() if w.q < 3 else Color("#ffd27a"))
		WeaponDrop.draw_stars(self, Vector2(TEXT_X, 44 * _k), w.q, 8.0)
		draw_string(font, Vector2(TEXT_X + 70, 54 * _k), Loc.t(kind), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(SMALL), Color(0.95, 0.93, 0.87, 0.92))
	_draw_spare(font)
	if not show_u:
		return
	key_cap(self, font, Vector2(8, 80 * _k), _key("sub", "U"))
	if _si:
		draw_texture_rect(_si, Rect2(40, 66 * _k, ICON, ICON), false)
	# RX-81 (visual-audit 2026-12-02): a long name with an affix steps down in
	# size so it ends before the stars instead of running under them.
	var room := wide - TEXT_X - 78.0
	var sfs := 24
	while sfs > 16 and font.get_string_size(Loc.t(s.title()), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(sfs)).x > room:
		sfs -= 1
	draw_string(font, Vector2(TEXT_X, 92 * _k), Loc.t(s.title()), HORIZONTAL_ALIGNMENT_LEFT, room, UiFont.px(sfs), s.colour() if s.q < 3 else Color("#ffd27a"))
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
	# RX-75 (visual-audit 2026-12-02): the name gets its own line under the key
	# cap, inside the plate (it used to touch the cap and hang off the bottom).
	_plate(Rect2(x, 0, 300 * _k, 68 * _k))
	key_cap(self, font, Vector2(x + 8, 6 * _k), _key("swap", "Tab"), 16)
	draw_string(font, Vector2(x + 12, 56 * _k), Loc.t(hs.spare.title()), HORIZONTAL_ALIGNMENT_LEFT, 280 * _k, UiFont.px(SMALL), hs.spare.colour().lerp(Color(0.6, 0.6, 0.7), 0.35))
	draw_string(font, Vector2(x + 64, 26 * _k), Loc.t("запасная рука"), HORIZONTAL_ALIGNMENT_LEFT, 228 * _k, UiFont.px(18), Color(0.85, 0.82, 0.72, 0.8))

## The painted HUD plate under a slot (UX-01, visual-audit 2026-12-02): the
## menu skin's panel_card 9-slice, the old flat translucent box as fallback.
func _plate(r: Rect2) -> void:
	if not UiArt.draw_nine(self, r, "panel_card", 0.25, Color(1, 1, 1, 0.92)):
		draw_rect(r, Color(0.03, 0.05, 0.06, 0.72))

## The key bound to `action` on the device in use (UX-02: the caps followed
## rebinding and the pad only in the settings screen), `def` when none.
static func _key(action: String, def: String) -> String:
	var k := GameSettings.key_label(action)
	return k if k != "" else def

## A key drawn as a small key cap at `pos` (top left), so «I» or «J» never read
## as a bare stroke (review r2 D11). Static: other HUD pieces reuse it.
static func key_cap(ci: CanvasItem, font: Font, pos: Vector2, key: String, fs: int = 18) -> void:
	var w := maxf(26.0, font.get_string_size(Loc.t(key), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs)).x + 12.0)
	var r := Rect2(pos, Vector2(w, 26))
	ci.draw_rect(r, Color(0.9, 0.86, 0.76, 0.16))
	ci.draw_rect(r, Color(0.9, 0.86, 0.76, 0.75), false, 2.0)
	ci.draw_string(font, Vector2(pos.x, pos.y + 19), Loc.t(key), HORIZONTAL_ALIGNMENT_CENTER, w, UiFont.px(fs), Color(1, 0.97, 0.9))
