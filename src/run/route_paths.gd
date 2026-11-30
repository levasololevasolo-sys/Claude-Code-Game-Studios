## «Тёмная тропа» (ТЗ GD-05): at the rest stop after a location (tiers listed
## in route_paths.<id>.from_tiers) a second door leads into the same next
## location by a darker path. The chosen path is RunState.path for the whole
## next location: darker rooms (dark_add, never stacked with the room's own
## `dark` mutator: the larger of the two counts), more elites (elite_add),
## the location's first rune offer one rarity step up (rar_bump), embers ×
## embers_mult, and surica_extra more guaranteed Сурица doors. Pure rules on
## tuning.json "route_paths"; the director applies them.
class_name RoutePaths
extends RefCounted

## Tuning key of the table.
const KEY: String = "route_paths"
## The dark path id (RunState.path); "" = the ordinary path.
const DARK: String = "dark"

## Embers multiplier of the path in play, read by Difficulty.embers_mult()
## (inside its cap). The director sets it on every room entry; 1 = none.
static var embers_k: float = 1.0

## Row of path `path` in tuning `t` ({} for "" or an unknown path).
## E.g. cfg("dark", Tune.data).dark_add == 0.15.
static func cfg(path: String, t: Dictionary) -> Dictionary:
	if path == "":
		return {}
	return ((t.get(KEY, {}) as Dictionary).get(path, {}) as Dictionary)

## Darkness a room adds on path `path`: the path's dark_add and the room
## mutator's own add `mut_add` (0 when the room has no `dark` mutator, or the
## mutator no longer exists) do not stack, the larger counts.
## E.g. room_dark_add("dark", 0.18, t) == 0.18, room_dark_add("dark", 0.0, t) == 0.15.
static func room_dark_add(path: String, mut_add: float, t: Dictionary) -> float:
	return maxf(float(cfg(path, t).get("dark_add", 0.0)), mut_add)

## Elite chance `base` on path `path` (base + elite_add, held to 0..1).
static func elite_chance(base: float, path: String, t: Dictionary) -> float:
	return clampf(base + float(cfg(path, t).get("elite_add", 0.0)), 0.0, 1.0)

## Embers multiplier of path `path` (1 = none).
static func embers_mult(path: String, t: Dictionary) -> float:
	return float(cfg(path, t).get("embers_mult", 1.0))

## Guaranteed Сурица doors of a location on path `path` (1 + surica_extra).
static func surica_need(path: String, t: Dictionary) -> int:
	return 1 + int(cfg(path, t).get("surica_extra", 0))

## Rarity steps the location's first rune offer goes up on path `path`.
static func rar_bump(path: String, t: Dictionary) -> int:
	return int(cfg(path, t).get("rar_bump", 0))

## True when the rest stop of location `tier` offers path `path`'s door.
static func offered(path: String, tier: int, t: Dictionary) -> bool:
	var from: Array = cfg(path, t).get("from_tiers", [])
	return from.any(func(x: Variant) -> bool: return int(x) == tier)

## Rarities `rar` ({id: rarity}, RuneRarity.roll_offer) each `steps` steps up
## the table's order, held at the top one. Pure.
## E.g. bump({"a": "simple", "b": "epic"}, 1, tbl) == {"a": "light", "b": "epic"}.
static func bump(rar: Dictionary, steps: int, tbl: Dictionary) -> Dictionary:
	var order := RuneRarity.order(tbl)
	var out := {}
	for id: Variant in rar:
		var i := order.find(String(rar[id]))
		out[id] = order[clampi(i + steps, 0, order.size() - 1)] if i >= 0 else rar[id]
	return out
