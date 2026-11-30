## Two hands of the hero and Перехват (overhaul plan Б-2, bundle СВ-4).
## The hero carries a second main weapon (`spare`). The swap key trades the
## hands. A swap inside the combo finisher's window is a Перехват: the new
## weapon's body plays its `swap_strike` (weapon_bodies.json) and «свежая рука»
## follows for fresh_time s (+fresh_dmg damage, ×fresh_charge charge gain).
## A tapped Перехват with charge >= flare_cost spends it and releases a small
## Flare (СВ-4); holding the key past `hold` s makes it free (no charge, no
## flare). Pure state + timers, no nodes: Player owns one and acts on what
## press() / tick() report. Numbers: tuning.json "hand_swap".
## cfg.intercept = false (the shipped default, creative-director ТЗ «Что
## вырезать»): Перехват is off, every swap is a plain hand swap (no swap
## strike, no «свежая рука», no flare). The code stays for a flag-on test.
class_name HandSwap
extends RefCounted

## The second main weapon (null = one hand only, the swap does nothing).
var spare: Weapon
## tuning.json "hand_swap" (defaults filled by make()).
var cfg: Dictionary = {}
## Seconds left of the finisher window (0 = closed).
var win_t: float = 0.0
## Seconds left of «свежая рука».
var fresh_t: float = 0.0
## Seconds until the next swap is allowed.
var cd: float = 0.0
## Seconds the key has been held since a Перехват; < 0 = nothing pending.
var hold_t: float = -1.0
## Seconds left of the «Перехват!» word over the hero.
var word_t: float = 0.0

const DEFAULTS: Dictionary = { "intercept": false, "window": 0.3, "fresh_time": 3.0, "fresh_dmg": 0.15, "fresh_charge": 2.0,
	"flare_cost": 30.0, "flare_scale": 0.35, "flare_dmg_k": 0.35, "flare_power": 1.0, "hold": 0.25, "cd": 0.25, "word_time": 0.7 }

## Results of tick(): nothing, a paid Перехват-зарница, a free Перехват.
const NONE: String = ""
const FLARE: String = "flare"
const FREE: String = "free"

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

## The body's swap_strike row with defaults: mult (damage ×), stun (s),
## kb (knockback ×), lunge (px/s added), name. Pure.
static func strike_row(body: Dictionary) -> Dictionary:
	var out := { "name": "Перехват", "mult": 1.8, "stun": 0.0, "kb": 1.0, "lunge": 0.0 }
	var r: Variant = body.get("swap_strike")
	if r is Dictionary:
		out.merge(r, true)
	return out

## A finisher swing of `swing_s` seconds started: the window lasts the swing
## plus cfg.window after it (stays shut with intercept off).
func open_window(swing_s: float) -> void:
	if intercept_on():
		win_t = swing_s + float(cfg.window)

## True when Перехват is switched on (cfg.intercept).
func intercept_on() -> bool:
	return bool(cfg.get("intercept", false))

## True when a swap now would be a Перехват (never with intercept off).
func in_window() -> bool:
	return intercept_on() and win_t > 0.0

## The swap key was pressed. {} when no swap happens (no spare, cooldown);
## else {"intercept": bool}. The caller trades Player.weapon with `spare`.
func press() -> Dictionary:
	if spare == null or cd > 0.0:
		return {}
	var intercept := in_window()
	cd = float(cfg.cd)
	win_t = 0.0
	if intercept:
		fresh_t = float(cfg.fresh_time)
		hold_t = 0.0
		word_t = float(cfg.word_time)
	return { "intercept": intercept }

## Advances the timers by dt with the swap key `held` and the amulet `charge`.
## Resolves a pending Перехват once: FLARE when the key was let go before
## cfg.hold and charge >= flare_cost (the caller spends it), FREE when held
## that long, NONE otherwise.
func tick(dt: float, held: bool, charge: float) -> String:
	win_t = maxf(0.0, win_t - dt)
	fresh_t = maxf(0.0, fresh_t - dt)
	cd -= dt
	word_t = maxf(0.0, word_t - dt)
	if hold_t < 0.0:
		return NONE
	if held:
		hold_t += dt
		if hold_t >= float(cfg.hold):
			hold_t = -1.0
			return FREE
		return NONE
	hold_t = -1.0
	return FLARE if charge >= float(cfg.flare_cost) else NONE

## True while «свежая рука» lasts.
func fresh() -> bool:
	return fresh_t > 0.0

## Damage multiplier of «свежая рука» (1 when it is over).
func dmg_mult() -> float:
	return 1.0 + float(cfg.fresh_dmg) if fresh() else 1.0

## Charge gain multiplier of «свежая рука» (1 when it is over).
func charge_mult() -> float:
	return float(cfg.fresh_charge) if fresh() else 1.0
