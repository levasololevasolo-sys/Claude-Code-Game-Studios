## Camera follow for the side view (owner 2026-11-30: «камера должна следовать
## за героем»; visual-upgrade-plan §2.7, level-structure §3.5). Pure state +
## math, no nodes: World feeds it the hero each frame and puts the camera at
## `center`. Rules, in order:
## 1. focus = hero feet + (look-ahead, -rise + fall lead); look-ahead eases
##    toward face × look_ahead, the fall lead toward fall_lead while falling
##    faster than fall_speed;
## 2. dead zone: the target moves only when the focus leaves a box of
##    dead_x × dead_up / dead_down round the current centre (× dead_k);
## 3. room bounds: the target is held inside `bounds` (a room smaller than the
##    view is centred on that axis), so the view shows the room, not the stone;
## 4. smoothing: the centre eases toward the target at rate_x / rate_y per s
##    (the target leads by vel.x / rate_x × lag_comp to cancel the x lag,
##    and by vel.y / rate_fall × lag_comp in a fast fall)
##    (rate_fall while falling), frame-rate independent (1 - exp(-rate dt));
## 5. hard frame guard, last and above the bounds: the hero's feet stay at
##    least pad_x / pad_top / pad_bottom px inside the view, so neither room
##    limits nor smoothing lag can push the hero to the frame edge.
## 6. but while the hero is inside the room the view never shows more than
##    bound_slack px past the room (the room's own floor is always framed).
## A jump of the hero by more than snap_dist px (teleport, room load) snaps.
## Tuning: assets/data/visuals.json "camera".
class_name CameraFollow
extends RefCounted

## Current view centre, world px.
var center: Vector2 = Vector2.ZERO
## Current look-ahead (x) and fall lead (y), world px.
var lead: Vector2 = Vector2.ZERO
## Room bounds the view keeps to (world px); empty size = no bounds.
var bounds: Rect2 = Rect2()
## Dead zone scale (LevelFlow: 0.5 in shafts, level-structure §3.5).
var dead_k: float = 1.0
## Tuning (visuals.json "camera"); missing keys take the defaults below.
var cfg: Dictionary = {}
var _hero_prev: Vector2 = Vector2.ZERO
var _started: bool = false

func _init(p_cfg: Dictionary = {}) -> void:
	cfg = p_cfg

func _f(key: String, def: float) -> float:
	return float(cfg.get(key, def))

## Forgets the history: the next step() snaps onto the hero.
func reset() -> void:
	_started = false

## One frame: `hero` = feet (world px), `vel` = its velocity, `face` = ±1,
## `view` = visible world size, `dt` s. Returns the new centre.
func step(hero: Vector2, vel: Vector2, face: int, view: Vector2, dt: float) -> Vector2:
	var snap := not _started or hero.distance_to(_hero_prev) > _f("snap_dist", 400.0)
	_hero_prev = hero
	var falling := vel.y > _f("fall_speed", 600.0)
	var want := Vector2(float(signi(face)) * _f("look_ahead", 140.0), _f("fall_lead", 120.0) if falling else 0.0)
	if snap:
		lead = Vector2(want.x, 0.0)
	else:
		lead.x += (want.x - lead.x) * ease_k(dt, 1.0 / maxf(_f("look_time", 0.4), 0.01))
		lead.y += (want.y - lead.y) * ease_k(dt, 1.0 / maxf(_f("fall_lead_time", 0.25), 0.01))
	var focus := hero + Vector2(lead.x, -_f("rise", 120.0) + lead.y)
	var target := focus if snap else dead_zone(center, focus, Vector2(_f("dead_x", 40.0), _f("dead_up", 80.0)) * dead_k, _f("dead_down", 40.0) * dead_k)
	# Feed-forward of the run speed cancels the smoothing lag, so the
	# look-ahead is really ahead while running (lag_comp 0 = off).
	if not snap:
		target.x += vel.x / maxf(_f("rate_x", 6.0), 0.01) * _f("lag_comp", 1.0)
		if falling:  # the same for a fast fall: the view goes down with the hero
			target.y += vel.y / maxf(_f("rate_fall", 14.0), 0.01) * _f("lag_comp", 1.0)
	target = clamp_to_bounds(target, bounds, view)
	if snap:
		center = target
		_started = true
	else:
		var ry := _f("rate_fall", 14.0) if falling else _f("rate_y", 6.0)
		center.x += (target.x - center.x) * ease_k(dt, _f("rate_x", 6.0))
		center.y += (target.y - center.y) * ease_k(dt, ry)
	center = keep_in_frame(center, hero, view, Vector2(_f("pad_x", 260.0), _f("pad_top", 220.0)), _f("pad_bottom", 150.0))
	# 6. While the hero is inside the room the view stays in the room (plus
	# bound_slack px of its floor / walls), even if that brings the hero
	# closer to the edge than the pads; outside the room the guard rules.
	if bounds.size.x > 0.0 and bounds.size.y > 0.0 and bounds.grow(1.0).has_point(hero):
		center = clamp_to_bounds(center, bounds.grow(_f("bound_slack", 120.0)), view)
	return center

## Share of the way an exponential ease covers in `dt` s at `rate` per s
## (frame-rate independent). Pure.
static func ease_k(dt: float, rate: float) -> float:
	return 1.0 - exp(-maxf(rate, 0.0) * maxf(dt, 0.0))

## The centre needed so `focus` stays inside a dead box round `c`: half-width
## dz.x, dz.y above, `down` below. Pure.
static func dead_zone(c: Vector2, focus: Vector2, dz: Vector2, down: float) -> Vector2:
	var out := c
	if focus.x > c.x + dz.x:
		out.x = focus.x - dz.x
	elif focus.x < c.x - dz.x:
		out.x = focus.x + dz.x
	if focus.y > c.y + down:
		out.y = focus.y - down
	elif focus.y < c.y - dz.y:
		out.y = focus.y + dz.y
	return out

## Centre `c` held so a view of `view` stays inside room `r`; on an axis where
## the room is smaller than the view the view is centred on the room. No
## bounds (zero size) = `c`. Pure.
static func clamp_to_bounds(c: Vector2, r: Rect2, view: Vector2) -> Vector2:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return c
	var out := c
	var h := view / 2.0
	out.x = r.get_center().x if r.size.x <= view.x else clampf(c.x, r.position.x + h.x, r.end.x - h.x)
	out.y = r.get_center().y if r.size.y <= view.y else clampf(c.y, r.position.y + h.y, r.end.y - h.y)
	return out

## Centre `c` moved the least so `hero` (feet) is at least pad.x from the
## left / right view edges, pad.y from the top and `pad_bottom` from the
## bottom. Pads are capped at 45% of the view. Pure.
static func keep_in_frame(c: Vector2, hero: Vector2, view: Vector2, pad: Vector2, pad_bottom: float) -> Vector2:
	var h := view / 2.0
	var px := minf(pad.x, view.x * 0.45)
	var pt := minf(pad.y, view.y * 0.45)
	var pb := minf(pad_bottom, view.y * 0.45)
	var out := c
	out.x = clampf(out.x, hero.x - h.x + px, hero.x + h.x - px)
	out.y = clampf(out.y, hero.y + pb - h.y, hero.y + h.y - pt)
	return out
