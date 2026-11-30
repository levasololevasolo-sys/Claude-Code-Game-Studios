## HUD health bar of the hero (design/ux/hud.md §2 «Здоровье»): the painted
## log bar (approved art, tools/asset-pipeline/navart/ui.py), lit up to the
## hero's health, with "84/100" inside; the blue shield bar under it only
## while the hero has shield (HudReveal.shield). Display only: reads the injected Player. Falls back
## to plain bars when the art is missing. Laid out in 1080p screen px.
class_name HeroBars
extends Control

const W: float = 420.0
## Painted fill span of the bar texture, as fractions of its width.
const FILL_X0: float = 0.0625
const FILL_X1: float = 0.9
## Right edge of the left end cap (the diamond), as a fraction of the width: the
## cap is always drawn whole and lit (user 2026-11-30: «половинка значка» was the
## cap cut at FILL_X0 on an empty bar).
const CAP_L: float = 0.135

var hero: Player
var _hp_tex: Texture2D
var _sh_tex: Texture2D
## Height the shield row adds under the health bar while it is hidden (UX-2:
## the run loot line under the bars moves up into its place), px; 0 when shown.
var lift: float = 0.0
## Shown health, easing to the real value (the lost part drains away).
var _shown: float = -1.0
## Seconds since the hero last had shield (HudReveal.shield linger).
var _since_shield: float = 1.0e9

func _ready() -> void:
	# loaded here, not in _draw (a texture first loaded in _draw stays blank)
	_hp_tex = UiArt.texture("bar_hp")
	_sh_tex = UiArt.texture("bar_shield")
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Height the shield bar adds below the health bar for a bar texture of
## `tex_size` (Vector2.ZERO = the plain 14 px fallback bar), px. Pure.
static func shield_row_h(tex_size: Vector2) -> float:
	var sh := 14.0 if tex_size.x <= 0.0 else tex_size.y * W / tex_size.x
	return maxf(sh - 4.0, 0.0)

## Fraction 0..1 of `v` of `cap` (pure).
static func frac(v: float, cap: float) -> float:
	return clampf(v / maxf(cap, 0.001), 0.0, 1.0)

func _process(dt: float) -> void:
	if hero and is_instance_valid(hero):
		var hp := hero.hp
		_shown = hp if _shown < 0.0 or hp > _shown else move_toward(_shown, hp, Legacy.max_hp() * dt * 1.5)
		_since_shield = 0.0 if hero.shield > 0.0 else _since_shield + dt
	queue_redraw()

func _bar(tex: Texture2D, y: float, k: float, ghost: float, empty: Color = Color(0.32, 0.3, 0.3, 0.95)) -> float:
	var h := tex.get_height() * W / tex.get_width()
	var r := Rect2(0, y, W, h)
	var tw := float(tex.get_width())
	draw_texture_rect(tex, r, false, empty)
	if ghost > k:  # the part just lost, pale, draining
		var gx := FILL_X0 + (FILL_X1 - FILL_X0) * ghost
		draw_texture_rect_region(tex, Rect2(0, y, W * gx, h), Rect2(0, 0, tw * gx, tex.get_height()), Color(1.6, 1.4, 1.3, 0.55))
	var x := FILL_X0 + (FILL_X1 - FILL_X0) * k
	draw_texture_rect_region(tex, Rect2(0, y, W * x, h), Rect2(0, 0, tw * x, tex.get_height()))
	# both end caps stay whole and lit
	draw_texture_rect_region(tex, Rect2(0, y, W * CAP_L, h), Rect2(0, 0, tw * CAP_L, tex.get_height()))
	draw_texture_rect_region(tex, Rect2(W * FILL_X1, y, W * (1.0 - FILL_X1), h),
		Rect2(tw * FILL_X1, 0, tw * (1.0 - FILL_X1), tex.get_height()))
	return h

func _draw() -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var cap := Legacy.max_hp()
	var k := frac(hero.hp, cap)
	var font := UiFont.get_font()
	var h := 30.0
	if _hp_tex:
		h = _bar(_hp_tex, 0.0, k, frac(_shown, cap))
	else:
		draw_rect(Rect2(0, 0, W, h), Color(0.1, 0.05, 0.05, 0.8))
		draw_rect(Rect2(0, 0, W * k, h), Color("#c0282e"))
	var txt := "%d/%d" % [int(ceil(minf(hero.hp, cap))), int(cap)]  # a test driver's 1e6 never shows
	var low := k < 0.25
	var col := Color("#ffd0c0") if not low else Color(1, 0.5 + 0.5 * absf(sin(Time.get_ticks_msec() * 0.006)), 0.5)
	draw_string_outline(font, Vector2(0, h * 0.5 + 8), Loc.t(txt), HORIZONTAL_ALIGNMENT_RIGHT, W * FILL_X1 - 10, UiFont.px(22), 5, Color(0.1, 0.03, 0.02))
	draw_string(font, Vector2(0, h * 0.5 + 8), Loc.t(txt), HORIZONTAL_ALIGNMENT_RIGHT, W * FILL_X1 - 10, UiFont.px(22), col)
	# The shield bar only while there is shield (user 2026-11-30; it replaced
	# the always-shown empty bar of the 2026-11-28 report).
	if not HudReveal.shield(hero.shield, _since_shield, HudReveal.live()):
		lift = shield_row_h(_sh_tex.get_size() if _sh_tex else Vector2.ZERO)
		return
	lift = 0.0
	var sk := frac(hero.shield, cap)
	var sy := h - 4.0
	var sh := 14.0
	if _sh_tex:
		sh = _bar(_sh_tex, sy, sk, sk, Color(0.16, 0.16, 0.18, 0.9))
	else:
		draw_rect(Rect2(0, sy + 6, W, 10), Color(0.05, 0.08, 0.12, 0.8))
		draw_rect(Rect2(0, sy + 6, W * sk, 10), Color("#3a7ee0"))
	var stxt := "Щит %d" % int(ceil(maxf(hero.shield, 0.0)))
	var scol := Color("#bcd8ff") if hero.shield > 0.0 else Color(0.8, 0.85, 0.95, 0.85)  # UX review 2026-11-29: was 18 px at 55%
	draw_string_outline(font, Vector2(0, sy + sh * 0.5 + 8), Loc.t(stxt), HORIZONTAL_ALIGNMENT_RIGHT, W * FILL_X1 - 10, UiFont.px(22), 5, Color(0.02, 0.04, 0.08))
	draw_string(font, Vector2(0, sy + sh * 0.5 + 8), Loc.t(stxt), HORIZONTAL_ALIGNMENT_RIGHT, W * FILL_X1 - 10, UiFont.px(22), scol)
