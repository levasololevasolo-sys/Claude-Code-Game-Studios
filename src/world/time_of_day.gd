## Time of day of a location (owner 2026-11-30: no darkness, a juicy picture,
## day and night locations, not only night). Each location has a "time" in
## locations.json: "day", "dusk" or "night" (the base Застава takes
## visuals.json time_of_day.base). One room look is resolved once per room:
##   - every key of a visuals.json style (and of each of its layers) that has a
##     `<key>_<time>` twin takes the twin's value (tex_list_day, post_day,
##     particles_day, ambient_day, top_night...), so a location can carry its
##     own art and numbers per time;
##   - the style's "post" and the backdrop "grade" are laid over the time row
##     (visuals.json time_of_day.<time>.post / .grade), so a day location reads
##     warm and bright and a night one moonlit, before the location's own keys;
##   - "sky_body" names the light in the sky (moon / sun / none) and "rays" the
##     sun shafts over the far layers (SunRays), both from the time row unless
##     the style sets its own.
## Pure helpers, no state. Data: visuals.json "time_of_day", locations.json "time".
class_name TimeOfDay
extends RefCounted

const TIMES: Array[String] = ["day", "dusk", "night"]
const DEFAULT: String = "night"

## The time of location row `loc` (locations.json); `base` = the haven/base yard,
## which takes visuals.json time_of_day.base. Unknown -> "night". Pure on `tod`.
## E.g. of_loc({"time": "day"}, false, {}) == "day".
static func of_loc(loc: Dictionary, base: bool, tod: Dictionary) -> String:
	var t := String(tod.get("base", "day")) if base else String(loc.get("time", DEFAULT))
	return t if t in TIMES else DEFAULT

## The visuals.json "time_of_day" table.
static func table() -> Dictionary:
	return Tune.table("visuals").get("time_of_day", {}) as Dictionary

## The row of `time` in `tod` ({} when none).
static func row(time: String, tod: Dictionary) -> Dictionary:
	var v: Variant = tod.get(time, {})
	return v if v is Dictionary else {}

## `d` with every key that has a `<key>_<time>` twin replaced by the twin; twins
## of every time are dropped from the copy. Shallow, pure.
## E.g. pick({"a": 1, "a_day": 2, "a_night": 3}, "day") == {"a": 2}.
static func pick(d: Dictionary, time: String) -> Dictionary:
	var out := {}
	for k: Variant in d:
		var ks := String(k)
		if _is_twin(ks):
			continue
		out[k] = d[ks + "_" + time] if d.has(ks + "_" + time) else d[k]
	# A twin with no plain key (post_day alone) still applies.
	for k: Variant in d:
		var ks := String(k)
		var suffix := "_" + time
		if ks.ends_with(suffix):
			var plain := ks.substr(0, ks.length() - suffix.length())
			if not out.has(plain):
				out[plain] = d[k]
	return out

static func _is_twin(k: String) -> bool:
	for t in TIMES:
		if k.ends_with("_" + t):
			return true
	return false

## `over` laid on `base` (keys starting with "_" are notes and skipped). Pure.
static func layered(base: Dictionary, over: Variant) -> Dictionary:
	var out := base.duplicate()
	if over is Dictionary:
		for k: Variant in over:
			if not String(k).begins_with("_"):
				out[k] = over[k]
	return out

## A visuals.json style resolved for `time`: twins picked on the style and on
## each layer, "post" = time row post < the style's post, "grade" = `grade`
## (the global layer_grade with the look) < time row grade < the style's grade,
## "sky_body" / "rays" from the style or else the time row; "time" = `time`.
## Pure on its arguments.
static func resolve(vis: Dictionary, time: String, tod: Dictionary, grade: Dictionary) -> Dictionary:
	var r := row(time, tod)
	var out := pick(vis, time)
	var layers: Array = []
	for l: Variant in out.get("layers", []):
		layers.append(pick(l as Dictionary, time) if l is Dictionary else l)
	out["layers"] = layers
	out["post"] = layered(layered({}, r.get("post", {})), out.get("post", {}))
	out["grade"] = layered(layered(grade, r.get("grade", {})), out.get("grade", {}))
	for k: String in ["sky_body", "rays", "ambient"]:
		if not out.has(k) and r.has(k):
			out[k] = r[k]
	out["time"] = time
	return out

## The light in the sky of `time`: "moon", "sun" or "none" (Backdrop.sky_body).
static func sky_body(time: String) -> String:
	return String(row(time, table()).get("sky_body", "moon"))
