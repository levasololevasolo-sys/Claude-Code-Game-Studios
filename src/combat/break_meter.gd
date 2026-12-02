## Надлом (overhaul plan Б-1): a meter under the hp of elites, the knight and
## bosses. Parries, wall and ground slams, flying limbs, a strong Flare and
## (a little) plain strikes fill it. A full meter breaks the enemy for
## `broken_time` s: it takes `broken_mult` damage and is staggered; killing it
## then is the Добивание (Enemy emits Events.break_finished; the hero gets
## i-frames, charge and a light shard). A boss may take the break itself
## (LairBoss.on_break(): the fairy-tale finisher of the boss thread).
## Data: tuning.json "break". Pure logic: Enemy owns one and drives it.
class_name BreakMeter
extends RefCounted

const DEFAULTS: Dictionary = {
	"parry": 0.35, "parry_boss_k": 1.5, "wall": 0.2, "slam": 0.15, "limb": 0.25, "flare_strong": 0.4,
	"flare": 0.15, "flare_strong_at": 1.5, "strike": 0.02, "projectile": 0.05, "nick": 0.1,
	"broken_time": 2.0, "broken_mult": 1.5, "stagger": 0.6,
	"idle_delay": 3.0, "decay": 0.1,
	"finish_inv": 0.6, "finish_charge": 40.0, "finish_heal": 5.0,
	"kinds": ["knight"],
}

## 0..1.
var fill: float = 0.0
## Seconds left of the broken state (0 = not broken).
var broken_t: float = 0.0
var _idle: float = 0.0
var cfg: Dictionary = DEFAULTS

## A meter with tuning.json "break" over the defaults.
static func make(tune: Dictionary) -> BreakMeter:
	var m := BreakMeter.new()
	m.cfg = DEFAULTS.duplicate(true)
	m.cfg.merge(tune.get("break", {}) if tune.get("break") is Dictionary else {}, true)
	return m

## True for the enemies that carry the meter: bosses, elites (a mark) and the
## kinds listed in "kinds". Pure.
static func carries(is_boss: bool, mark: String, kind_id: String, tune: Dictionary) -> bool:
	if is_boss or mark != "":
		return true
	var b: Dictionary = tune.get("break", {}) if tune.get("break") is Dictionary else {}
	return (b.get("kinds", DEFAULTS.kinds) as Array).has(kind_id)

## Fill a hit of `kind` adds (`flare_power` for a Flare, `limb` = a flying cut
## part). Pure on cfg.
func fill_for(kind: Hit.Kind, flare_power: float = 1.0, limb: bool = false) -> float:
	match kind:
		Hit.Kind.STRIKE:
			return float(cfg.strike)
		Hit.Kind.WALL:
			return float(cfg.wall)
		Hit.Kind.SLAM:
			return float(cfg.slam)
		Hit.Kind.FLARE:
			return float(cfg.flare_strong) if flare_power >= float(cfg.flare_strong_at) else float(cfg.flare)
		Hit.Kind.PROJECTILE:
			return float(cfg.limb) if limb else float(cfg.projectile)
	return 0.0

## Fill of a parry: cfg.parry, × cfg.parry_boss_k on a boss (GD-07: a boss
## parry fills the meter faster). Pure on cfg.
func parry_fill(is_boss: bool) -> float:
	return float(cfg.parry) * (float(cfg.get("parry_boss_k", 1.0)) if is_boss else 1.0)

func broken() -> bool:
	return broken_t > 0.0

## Adds `x`; true when this fills the meter (it then empties). Nothing fills
## while broken.
func add(x: float) -> bool:
	if x <= 0.0 or broken():
		return false
	_idle = 0.0
	fill += x
	if fill >= 1.0 - 0.0001:
		fill = 0.0
		return true
	return false

## Starts the broken state.
func open() -> void:
	broken_t = float(cfg.broken_time)

## Damage multiplier now.
func mult() -> float:
	return float(cfg.broken_mult) if broken() else 1.0

## Time: the broken state runs out; an idle meter drains after idle_delay.
func tick(dt: float) -> void:
	if broken_t > 0.0:
		broken_t = maxf(0.0, broken_t - dt)
		return
	_idle += dt
	if _idle > float(cfg.idle_delay):
		fill = maxf(0.0, fill - float(cfg.decay) * dt)
