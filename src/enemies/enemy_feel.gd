## Enemy body language helpers (redesign-plan А-3 lite, А-2b): the size an
## enemy kind reads at next to the hero, and the hit reaction of its drawn body
## (squash-and-stretch plus a short knockback recoil of the sprite only).
## Pure static functions; data: assets/data/enemy_scale.json and visuals.json
## "hit_react". Visual only except visual_scale, which also scales the hit box
## (Enemy.setup) so what you see is what you hit.
class_name EnemyFeel
extends RefCounted

## Size scale of a kind from its measured drawn idle frame (world px `vis_h`
## tall, `vis_w` wide) so it reads at band [lo, hi] x `hero_h`. A low, long
## body counts `w_k` of its width as height. The scale is clamped to
## [min_s, max_s]. Pure (tested).
static func scale_for(vis_h: float, vis_w: float, hero_h: float, lo: float, hi: float,
		w_k: float, min_s: float, max_s: float) -> float:
	var m := maxf(vis_h, vis_w * w_k)
	if m <= 0.0 or hero_h <= 0.0:
		return 1.0
	var target := clampf(m, lo * hero_h, hi * hero_h)
	return clampf(target / m, min_s, max_s)

## Visual (and hit box) scale of `kind` from the enemy_scale table `t`: an
## explicit "scale" wins, else scale_for() over the row's vis_h / vis_w;
## a reskin without its own row uses its `base` kind's. 1 when absent. Pure (tested).
static func kind_scale(t: Dictionary, kind: String, base: String = "") -> float:
	var kinds: Dictionary = t.get("kinds", {})
	var r: Variant = kinds.get(kind, kinds.get(base, null))
	if not r is Dictionary:
		return 1.0
	var row := r as Dictionary
	if row.has("scale"):
		return float(row.scale)
	return scale_for(float(row.get("vis_h", 0.0)), float(row.get("vis_w", 0.0)), float(t.get("hero_h", 107.0)),
		float(t.get("lo", 0.8)), float(t.get("hi", 1.2)), float(t.get("w_k", 0.75)),
		float(t.get("min_scale", 0.75)), float(t.get("max_scale", 1.5)))

## Hit reaction at `t` s after the hit of a `dur` s reaction: Vector3(sx, sy, dx)
## = horizontal / vertical body scale and the sprite's recoil in px along the
## blow. The body squashes (wide, short) at once, overshoots into a stretch
## and settles; the recoil kicks out to `push` and eases back. Identity
## (1, 1, 0) outside [0, dur). Pure (tested).
static func hit_react(t: float, dur: float, squash: float, push: float) -> Vector3:
	if dur <= 0.0 or t < 0.0 or t >= dur:
		return Vector3(1.0, 1.0, 0.0)
	var u := t / dur
	# Damped spring: -1 at the hit, a small stretch past zero, then rest.
	var s := -cos(u * PI * 1.5) * (1.0 - u) * (1.0 - u)
	var sy := 1.0 + squash * s
	var sx := 1.0 - squash * 0.6 * s
	# Recoil: fast out (first 25 %), slow ease back.
	var d := push * (u / 0.25 if u < 0.25 else pow(1.0 - (u - 0.25) / 0.75, 2.0))
	return Vector3(sx, sy, d)
