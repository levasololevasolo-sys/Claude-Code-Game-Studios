## Pure rules of the five runes that used to be data only (ТЗ SD-04):
## Навья дань (veles_p wisps), Тлеющий остаток (linger), Эхо Вспышки (echo),
## Прыжок Финиста (moth) and Тяга добычи (magnet). Every number is read from
## the rune rows of runes.json through RunBuild; the nodes (Player, GodPowers,
## RunDirector) only call these and act on the answers.
class_name RodRunes
extends RefCounted

## Charge left in the amulet after a Flare with linger held (0 without it),
## kept under `ready_at` so the next Flare still needs new charge.
static func linger_keep(b: RunBuild, ready_at: float) -> float:
	if b == null:
		return 0.0
	return clampf(b.value("linger", "keep", 0.0), 0.0, maxf(0.0, ready_at - 1.0))

## Queues the echo of a released Flare in `queue` when echo is held: at `at`,
## power `p` × echo power, the same `element` and shape, after echo_gap s.
## An echo (`is_echo`) never queues another one. True when queued.
static func echo_schedule(queue: Array[Dictionary], b: RunBuild, at: Vector2, p: float, element: String, is_echo: bool) -> bool:
	if is_echo or b == null or not b.has("echo") or p <= 0.0:
		return false
	var r := b.row("echo")
	queue.append({ "at": at, "p": p * b.value("echo", "power", 0.5), "element": element,
		"size": float(r.get("echo_size", 0.8)), "t": float(r.get("echo_gap", 1.0)) })
	return true

## Counts the queued echoes down by `dt` and takes out the due ones (each once).
static func echo_due(queue: Array[Dictionary], dt: float) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	for e in queue:
		e.t = float(e.t) - dt
		if float(e.t) <= 0.0:
			due.append(e)
	for e in due:
		queue.erase(e)
	return due

## False for a kill made by an echo Flare (hit.mods.echo): it does not charge
## the amulet (kill charge of Узел, «Голодный огонь»).
static func kill_charges(mods: Dictionary) -> bool:
	return not bool(mods.get("echo", false))

## Extra air jumps of moth at its level (0 without it).
static func air_jumps(b: RunBuild) -> int:
	return int(b.value("moth", "jumps", 0.0)) if b else 0

## True when an air jump throws Finist's feathers (moth at feather_lvl+).
static func feathers_on(b: RunBuild) -> bool:
	return b != null and b.has("moth") and b.level("moth") >= int(b.row("moth").get("feather_lvl", 2))

## Feather burst of moth: {k, r, down} (k × strike_dmg in r px, pushed down).
static func feathers(b: RunBuild) -> Dictionary:
	var r := b.row("moth") if b else {}
	return { "k": float(r.get("feather_k", 0.25)), "r": float(r.get("feather_r", 90.0)), "down": float(r.get("feather_down", 420.0)) }

## Embers multiplier of magnet on kill embers (1 without it). The caller puts
## it inside Difficulty.cap_embers, so the economy ceiling holds.
static func loot_mult(b: RunBuild) -> float:
	return b.value("magnet", "loot", 1.0) if b else 1.0

## Pick-up reach multiplier of magnet (1 without it).
static func reach_mult(b: RunBuild) -> float:
	return b.value("magnet", "reach_mult", 1.0) if b else 1.0

## Wisps a dying enemy releases with veles_p: its level's count while it is
## cursed and not a boss, none when the killing hit was a wisp's (`mods`
## wisp_depth ≥ 1), and never more than wisp_max alive (`alive` now).
static func wisp_count(b: RunBuild, cursed: bool, boss: bool, mods: Dictionary, alive: int) -> int:
	if b == null or not b.has("veles_p") or not cursed or boss or int(mods.get("wisp_depth", 0)) >= 1:
		return 0
	var room := int(b.row("veles_p").get("wisp_max", 8)) - alive
	return clampi(int(b.value("veles_p", "wisps", 0.0)), 0, maxi(room, 0))

## One wisp's numbers: {r, speed, life, dmg, curse}; dmg = wisp_k × `strike_dmg`.
static func wisp(b: RunBuild, strike_dmg: float) -> Dictionary:
	var r := b.row("veles_p") if b else {}
	return { "r": float(r.get("wisp_r", 400.0)), "speed": float(r.get("wisp_speed", 520.0)), "life": float(r.get("wisp_life", 1.6)),
		"dmg": float(r.get("wisp_k", 0.35)) * strike_dmg, "curse": float(r.get("wisp_curse", 0.5)) }
