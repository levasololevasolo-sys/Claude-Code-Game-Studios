## Two hands of the hero (overhaul plan Б-2). The hero carries a second main
## weapon (`spare`); the swap key trades the hands, at most once per cfg.cd s.
## Pure state + a timer, no nodes: Player owns one and acts on what press()
## reports. Numbers: tuning.json "hand_swap".
class_name HandSwap
extends RefCounted

## The second main weapon (null = one hand only, the swap does nothing).
var spare: Weapon
## tuning.json "hand_swap" (defaults filled by make()).
var cfg: Dictionary = {}
## Seconds until the next swap is allowed.
var cd: float = 0.0

const DEFAULTS: Dictionary = { "cd": 0.25 }

## A HandSwap with the "hand_swap" block of `tune` over DEFAULTS.
static func make(tune: Dictionary) -> HandSwap:
	var h := HandSwap.new()
	h.cfg = DEFAULTS.duplicate()
	var b: Variant = tune.get("hand_swap")
	if b is Dictionary:
		for k: String in b:
			if not k.begins_with("_"):
				h.cfg[k] = b[k]
	return h

## The swap key was pressed. False when no swap happens (no spare, cooldown);
## true starts the cooldown and the caller trades Player.weapon with `spare`.
func press() -> bool:
	if spare == null or cd > 0.0:
		return false
	cd = float(cfg.cd)
	return true

## Advances the cooldown by dt.
func tick(dt: float) -> void:
	cd -= dt
