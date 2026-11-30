## Whole-game look preset (visuals.json "looks"): a named set of overrides laid
## over the per-location presentation, so a brighter moonlit look can be tried
## and compared without touching the location rows. Picked by `--look=<name>` on
## the command line, else the project setting navi/art/look ("" = none).
## Overrides: dk_mult (darkness × this, after «Глубина тьмы»), post {key: value}
## laid over the location's "post" block, grade {key: value} over "layer_grade",
## night_hue [r, g, b] over the location's night_hue.
class_name VisualLook
extends RefCounted

const SETTING: String = "navi/art/look"

static var _look: String = "?"

## Name of the active look ("" = none).
static func current_name() -> String:
	if _look == "?":
		_look = name_from(OS.get_cmdline_user_args(), String(ProjectSettings.get_setting(SETTING, "")))
	return _look

## Sets the active look (tests, settings). "" turns it off.
static func use(n: String) -> void:
	_look = n

## `--look=<name>` from `args`, else `fallback`. Pure.
static func name_from(args: PackedStringArray, fallback: String) -> String:
	for a in args:
		if a.begins_with("--look="):
			return a.substr(7)
	return fallback

## The active look's override row ({} when none or unknown).
static func row() -> Dictionary:
	var n := current_name()
	if n == "":
		return {}
	return (Tune.table("visuals").get("looks", {}) as Dictionary).get(n, {})

## `base` with the keys of `over` laid on top. Pure.
static func merged(base: Dictionary, over: Variant) -> Dictionary:
	var out := base.duplicate()
	if over is Dictionary:
		for k: Variant in over:
			if not String(k).begins_with("_"):
				out[k] = over[k]
	return out

## A location "post" block with the active look laid over it.
static func post(base: Dictionary) -> Dictionary:
	return merged(base, row().get("post", {}))

## The "layer_grade" block with the active look laid over it.
static func grade(base: Dictionary) -> Dictionary:
	return merged(base, row().get("grade", {}))

## Darkness multiplier of the active look (1 = unchanged).
static func dk_mult() -> float:
	return float(row().get("dk_mult", 1.0))

## The location night_hue with the active look's own over it.
static func night_hue(base: Variant) -> Variant:
	return row().get("night_hue", base)
