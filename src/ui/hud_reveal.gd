## Staged reveal of the run HUD (ux-designer ТЗ UX-2): a HUD element appears at
## the player's first contact with it. Thresholds live in
## assets/data/unlock_flow.json "hud" (the same table as the lessons). Every
## rule is pure on its arguments; `staged` is UnlockFlow.enforce — a real run —
## so -check runs and tests see the full HUD unless they pass --unlock-flow.
class_name HudReveal
extends RefCounted

## Fallbacks for a table without "hud".
const DEFAULTS: Dictionary = {
	"res_always_from_run": 3, "omen_from_run": 1, "timer_from_room": 2,
	"timer_always_from_run": 1,
	"timer_hint_s": 4.0, "timer_hint": "Когда пропоют петухи, Навь станет злее",
	"omen_line_s": 5.0, "ember_pop_s": 0.3, "empty_slots_from_run": 1,
	"shield_always_from_run": 1, "sub_lesson": "sub",
}

static var _src: Dictionary = {}
static var _cfg: Dictionary = {}

## The "hud" block of unlock-flow table `t` over DEFAULTS. Pure.
static func cfg(t: Dictionary) -> Dictionary:
	var c := DEFAULTS.duplicate()
	var h: Variant = t.get("hud", {})
	if h is Dictionary:
		c.merge(h as Dictionary, true)
	return c

## cfg() of the live table, cached while the table object stays the same.
static func live() -> Dictionary:
	var t := UnlockFlow.table()
	if not is_same(t, _src) or _cfg.is_empty():
		_src = t
		_cfg = cfg(t)
	return _cfg

## True in a real run (the reveal applies).
static func staged() -> bool:
	return UnlockFlow.enforce

## Finished runs of the save in play.
static func runs() -> int:
	return UnlockFlow.runs

## The save's story flags (lesson_*, hint_*), {} without a Game autoload.
static func flags() -> Dictionary:
	var tl := Engine.get_main_loop() as SceneTree
	var game := tl.root.get_node_or_null("Game") if tl else null
	if game == null or game.get("meta") == null:
		return {}
	return (game.meta as MetaState).story.get("flags", {})

## «Угли N»: from the first ember of the run (`seen` = had one already). Pure.
static func embers(is_staged: bool, n: int, seen: bool) -> bool:
	return not is_staged or n > 0 or seen

## The location resource at 0 (RunHud `always`): only from run res_always_from_run. Pure.
static func res_always(is_staged: bool, n_runs: int, c: Dictionary) -> bool:
	return not is_staged or n_runs >= int(c.res_always_from_run)

## The shield bar: in the first runs only while the hero has shield. Pure.
static func shield(is_staged: bool, n_runs: int, amount: float, c: Dictionary) -> bool:
	return not is_staged or n_runs >= int(c.shield_always_from_run) or amount > 0.0

## The U slot: with a sub weapon in hand, or once lesson `sub_lesson` was taught. Pure.
static func sub_slot(is_staged: bool, has_sub: bool, f: Dictionary, c: Dictionary) -> bool:
	return not is_staged or has_sub or f.has("lesson_" + String(c.sub_lesson))

## «До третьих петухов»: in the first runs (before timer_always_from_run
## finished runs) from the timer_from_room-th room entered, later from the
## start — so the omen's moon icon (omen_from_run) always stands by the timer
## (UX-2 п.5 is a first-run rule, п.6 puts the moon next to the timer). Pure.
static func timer(is_staged: bool, rooms_seen: int, c: Dictionary, n_runs: int = 0) -> bool:
	return not is_staged or n_runs >= int(c.timer_always_from_run) or rooms_seen >= int(c.timer_from_room)

## An omen rolls (and its banner shows) from run omen_from_run. Pure.
static func omen(is_staged: bool, n_runs: int, c: Dictionary) -> bool:
	return not is_staged or n_runs >= int(c.omen_from_run)

## Empty rune slots of the build bar are drawn from run empty_slots_from_run. Pure.
static func empty_slots(is_staged: bool, n_runs: int, c: Dictionary) -> bool:
	return not is_staged or n_runs >= int(c.empty_slots_from_run)

## Scale of an element `t` s after it appeared, popping over `dur` s (1 after;
## 1 always with reduced motion). Pure.
static func pop_scale(t: float, dur: float, reduce_motion: bool = false) -> float:
	if reduce_motion or dur <= 0.0 or t >= dur or t < 0.0:
		return 1.0
	return 1.0 + 0.35 * sin(PI * t / dur)
