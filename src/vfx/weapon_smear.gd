## Light smear behind the swinging weapon (fix-plan P2-6, Dead Cells-style
## wide arc): a ribbon from `inner` to the tip over the last `span` of the
## swing, bright at the weapon and fading to nothing at the tail. Child of the
## Player, drawn behind the Player's own _draw (over the hero sprite, under the
## weapon). Data: visuals.json "smear" (samples, span, alpha, inner, col_mix,
## width per body: inner share of the reach; blend "mix" or "add"; lead = alpha share on the weapon itself).
class_name WeaponSmear
extends Node2D

const DEFAULTS: Dictionary = {
	"samples": 12, "span": 0.55, "alpha": 0.85, "col_mix": 0.8, "col": "#fff2cc", "blend": "mix", "lead": 0.35,
	"inner": { "blade": 0.45, "hammer": 0.55, "spear": 0.6, "staff": 0.2, "sickles": 0.35 },
}

## The Player whose swing is smeared.
var hero: Player
var spec: Dictionary = DEFAULTS

func _ready() -> void:
	var v: Dictionary = Tune.table("visuals").get("smear", {}) if Tune.data else {}
	spec = DEFAULTS.duplicate(true)
	spec.merge(v, true)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if String(spec.get("blend", "mix")) == "add" else CanvasItemMaterial.BLEND_MODE_MIX
	# unshaded: the arc is light, nothing must swallow it
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = m
	# Above the room layer like the hero rim.
	z_as_relative = false
	z_index = Ward.Z + 1

func _process(_dt: float) -> void:
	queue_redraw()

## Quads of a ribbon around `hand`: for each consecutive pair of directions in
## `dirs` (newest first) the four corners inner/outer at `r0`/`r1`. Returns
## the corner list, 4 points per quad. Pure (tested).
static func ribbon(hand: Vector2, dirs: Array, r0: float, r1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in dirs.size() - 1:
		var a: Vector2 = dirs[i]
		var b: Vector2 = dirs[i + 1]
		out.append_array([hand + a * r0, hand + a * r1, hand + b * r1, hand + b * r0])
	return out

## Alpha of sample `i` of `n` (0 = on the weapon): faint (`lead` x top) on
## the weapon itself, `top` just behind it, 0 at the tail.
static func fade(i: int, n: int, top: float, lead: float = 0.35) -> float:
	if i == 0:
		return top * lead
	return top * (1.0 - float(i - 1) / float(maxi(n - 1, 1)))

func _draw() -> void:
	if hero == null or hero.weapon == null or hero.atk_t <= 0.0:
		return
	var n := maxi(2, int(spec.samples))
	var dirs: Array = hero.swing_dirs(n, float(spec.span))
	if dirs.size() < 2:
		return
	var length := hero.weapon.reach() * 0.72
	var inner: Dictionary = spec.inner
	var r0 := length * float(inner.get(hero.weapon.body_id(), 0.3))
	var col := hero.weapon.colour().lerp(Color(String(spec.col)), float(spec.col_mix))
	col = BuildTint.for_hero(hero, col, "smear_mix")  # А-6: the dominant god's colour
	var hand := hero.weapon_hand()
	var pts := ribbon(hand, dirs, r0, length)
	var q := pts.size() / 4
	for i in q:
		var a0 := fade(i, q, float(spec.alpha), float(spec.lead))
		var a1 := fade(i + 1, q, float(spec.alpha), float(spec.lead))
		# the outer edge carries the light, the inner edge fades out
		var cols := PackedColorArray([Color(col, a0 * 0.25), Color(col, a0), Color(col, a1), Color(col, a1 * 0.25)])
		# TA-02 (visual-audit 2026-12-02): the ribbon carries the painted
		# dry-brush stroke (u along the swing, v across), flat when it is missing.
		var st := PaintFx.tex("fx_stroke") if PaintFx.enabled else null
		if st:
			var u0 := float(i) / float(q)
			var u1 := float(i + 1) / float(q)
			draw_primitive(pts.slice(i * 4, i * 4 + 4), cols, PackedVector2Array([Vector2(u0, 0.95), Vector2(u0, 0.05), Vector2(u1, 0.05), Vector2(u1, 0.95)]), st)
		else:
			draw_primitive(pts.slice(i * 4, i * 4 + 4), cols, PackedVector2Array())
