## «Свет — это правило» (status/tz creative-director CD-1, CD-2, CD-3, CD-7):
## pure maths of the light that the Darkness layer, enemies and settings share.
## - CD-2 the Flare's light wave: a breath in during the wind-up (0.7 R), then a
##   circle that grows to the whole room (r_room) in `rise` s, holds `hold` s
##   with the darkness × dk_mult, and falls back to the hero's R in `fall` s
##   (ease-out). The wave is a growing circle, never a blink, so it ignores the
##   «Яркие вспышки» setting (that one only dims World.flash).
## - The ready pulse: at 100% the circle breathes ±pulse_amp of R at pulse_hz.
## - CD-3 the wind-up glow: the whole body of a winding enemy lights, r =
##   max(windup_glow_r, windup_glow_k × max(w, h)).
## - CD-7 «Глубина тьмы»: three steps of accessibility.json "dark_depth".
## Data: tuning.json "flare_light", "windup_glow_*"; accessibility.json "dark_depth".
class_name LightRules
extends RefCounted

const WAVE_DEFAULTS: Dictionary = {
	"windup_r": 0.7, "r_room": 1400.0, "rise": 0.12, "hold": 0.6, "fall": 1.2, "dk_mult": 0.15,
	"pulse_amp": 0.06, "pulse_hz": 1.2,
}
## Сумрак / Обычная / Кромешная (CD-7) when accessibility.json has no rows.
const DEPTH_DEFAULTS: Array = [
	{ "id": "dusk", "name": "Сумрак", "dk": 0.65, "r": 1.25, "edge_a": 0.7 },
	{ "id": "normal", "name": "Обычная", "dk": 1.0, "r": 1.0, "edge_a": 0.6 },
	{ "id": "pitch", "name": "Кромешная", "dk": 1.08, "r": 1.0, "edge_a": 0.6 },
]
## Index of «Обычная».
const DEPTH_NORMAL: int = 1

## The "flare_light" block of `tune` over the defaults.
static func wave_cfg(tune: Dictionary) -> Dictionary:
	var c := WAVE_DEFAULTS.duplicate()
	var v: Variant = tune.get("flare_light", {})
	if v is Dictionary:
		c.merge(v as Dictionary, true)
	return c

## Total seconds of one wave (rise + hold + fall).
static func wave_time(cfg: Dictionary) -> float:
	return float(cfg.rise) + float(cfg.hold) + float(cfg.fall)

## The light wave `t` s after a Flare fired, for the hero radius `r_now` now:
## Vector2(radius, darkness multiplier). Outside the wave = (r_now, 1).
static func wave(t: float, r_now: float, cfg: Dictionary) -> Vector2:
	var rise := float(cfg.rise)
	var hold := float(cfg.hold)
	var fall := float(cfg.fall)
	var r_room := maxf(float(cfg.r_room), r_now)
	var dkm := float(cfg.dk_mult)
	if t < 0.0 or t >= rise + hold + fall:
		return Vector2(r_now, 1.0)
	if t < rise:
		var k := t / maxf(rise, 0.0001)
		return Vector2(lerpf(r_now, r_room, k), lerpf(1.0, dkm, k))
	if t < rise + hold:
		return Vector2(r_room, dkm)
	var e := ease_out((t - rise - hold) / maxf(fall, 0.0001))
	return Vector2(lerpf(r_room, r_now, e), lerpf(dkm, 1.0, e))

## Quadratic ease-out 0..1.
static func ease_out(k: float) -> float:
	var x := clampf(k, 0.0, 1.0)
	return 1.0 - (1.0 - x) * (1.0 - x)

## The breath in during the Flare wind-up: the circle shrinks to windup_r × R.
static func windup_radius(r: float, cfg: Dictionary) -> float:
	return r * float(cfg.windup_r)

## The ready pulse of the circle at `time` s (charge at or over 100%).
static func ready_radius(r: float, time: float, cfg: Dictionary) -> float:
	return r * (1.0 + float(cfg.pulse_amp) * sin(TAU * float(cfg.pulse_hz) * time))

## CD-3: radius of the wind-up glow of an enemy `w` × `h` px.
static func windup_glow_r(w: float, h: float, tune: Dictionary) -> float:
	return maxf(float(tune.get("windup_glow_r", 120.0)), float(tune.get("windup_glow_k", 0.9)) * maxf(w, h))

## CD-3: a hit is «unseen» when its source was outside light and not self-lit:
## shots always glow, a wind-up glows for its length plus the grace (`glow_t`),
## and a tick (a floor zone or a status) lands where the hero stands, in his own
## light, whatever lights its owner.
static func unseen(kind: Hit.Kind, src_lit: bool, glow_t: float) -> bool:
	if kind == Hit.Kind.PROJECTILE or kind == Hit.Kind.TICK:
		return false
	return not src_lit and glow_t <= 0.0

## CD-7: the «Глубина тьмы» rows (accessibility.json "dark_depth" or the defaults).
static func depth_rows(access: Dictionary) -> Array:
	var v: Variant = access.get("dark_depth", [])
	return v if v is Array and not (v as Array).is_empty() else DEPTH_DEFAULTS

## Row of depth step `i` (clamped): {dk, r, edge_a, name}.
static func depth(i: int, access: Dictionary) -> Dictionary:
	var rows := depth_rows(access)
	return rows[clampi(i, 0, rows.size() - 1)]

## Darkness after depth step `i`, held under `dk_max`.
static func depth_dk(dk: float, i: int, access: Dictionary, dk_max: float) -> float:
	return minf(dk * float(depth(i, access).get("dk", 1.0)), maxf(dk_max, dk))

## Hero light radius after depth step `i`.
static func depth_r(r: float, i: int, access: Dictionary) -> float:
	return r * float(depth(i, access).get("r", 1.0))

## The night tint after the dark_tint_k depth multiplier (CD-1): rgb × k.
static func tint_k(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a)

## visuals.json "night_hue" ([r, g, b], channels may pass 1.0) as a Color; white
## when absent or malformed. Pure.
static func night_hue(v: Variant) -> Color:
	if v is Array and (v as Array).size() == 3:
		var a: Array = v
		return Color(float(a[0]), float(a[1]), float(a[2]), 1.0)
	return Color.WHITE

## Brightness kept outside every light: (1 − dk) × luma(hue) + dk × luma(tint)
## (the shader's multiply; hue = night_hue, white by default). CD-1 aims at ≤ 0.30
## for every location.
static func keep_outside(dk: float, tint: Color, hue: Color = Color.WHITE) -> float:
	return (1.0 - dk) * hue.get_luminance() + dk * tint.get_luminance()
