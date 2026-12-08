## Difficulty level (GDD design/gdd/difficulty.md): «Сказка», «Былина», «Навь».
## The ONE place that turns the chosen level into numbers; every caller (Enemy
## setup and dmg_mult, Player and RunDirector heals, RunDirector embers, Player
## revive) asks this class, never a literal. Levels live in
## assets/data/difficulty.json; a missing level or key reads as identity (1.0,
## 0 revives), so «Былина» is exactly the game before difficulty existed.
## Separate from Пепел (economy-and-meta, src/core/ash.gd): both multiply; the
## current-level helpers (f, heal, embers_mult) include it.
## `current` is set by the Game autoload from MetaState.difficulty.
class_name Difficulty
extends RefCounted

## Level used when the save has none or an unknown id.
const DEFAULT: String = "bylina"
## Keys whose missing value is 0 instead of the identity 1.0.
const ZERO_KEYS: Array[String] = ["revives"]

## The level in force (Game sets it on load and on change; tests set it directly).
static var current: String = DEFAULT

## The difficulty table (assets/data/difficulty.json).
static func table() -> Dictionary:
	return Tune.table("difficulty")

## Level ids in menu order.
static func order(t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: Variant in t.get("order", [DEFAULT]):
		out.append(String(id))
	return out

## `id` if the table knows it, else the table default (old or broken saves).
static func normalize(id: String, t: Dictionary) -> String:
	var levels: Dictionary = t.get("levels", {})
	return id if levels.has(id) else String(t.get("default", DEFAULT))

## Value of `key` at `level`: identity (1.0, or 0 for ZERO_KEYS) when missing.
static func value(level: String, key: String, t: Dictionary) -> float:
	var levels: Dictionary = t.get("levels", {})
	var row: Dictionary = levels.get(normalize(level, t), {})
	return float(row.get(key, 0.0 if key in ZERO_KEYS else 1.0))

## Value of `key` at the current level, times the Пепел vows (Ash) and the виток (Navi).
static func f(key: String) -> float:
	return value(current, key, table()) * Ash.mult(key) * Navi.mult(key)

## Display name of `level` («Былина»).
static func name_of(level: String, t: Dictionary) -> String:
	var levels: Dictionary = t.get("levels", {})
	return String((levels.get(normalize(level, t), {}) as Dictionary).get("name", level))

## Heal amount after the level's heal multiplier (F3).
static func heal_for(amount: float, level: String, t: Dictionary) -> float:
	return amount * value(level, "heal", t)

## Heal at the current level (and the Пепел vow «Скупая вода»), then the
## Родовое древо «Живая вода» (navi-legacy _effects.heal: × (1 + heal) after both).
static func heal(amount: float) -> float:
	return heal_for(amount, current, table()) * Ash.mult("heal") * Legacy.mult("heal")

## Embers multiplier: tuning embers_mult × level embers (F4).
static func embers_mult_for(base_mult: float, level: String, t: Dictionary) -> float:
	return base_mult * value(level, "embers", t)

## Embers multiplier at the current level, times the Пепел bonus, held to the
## table's embers_cap (balance pass 2026-11-29).
## The armor cloak (Legacy embers_drop, balance pass 3) is inside the cap too,
## and so is the «Тёмная тропа» path (RoutePaths.embers_k, GD-05).
static func embers_mult() -> float:
	return cap_embers(embers_mult_for(Tune.f("embers_mult"), current, table()) * Ash.embers() * Navi.mult("embers") * Legacy.mult("embers_drop") * RoutePaths.embers_k, table())

## Total embers multiplier `m` held at table `t`'s embers_cap (absent = no cap):
## difficulty × Пепел × the run mods (Доля, Перекрёсток gift, Гостинец) never
## stack past it. Pure. E.g. cap_embers(4.08, {"embers_cap": 3.0}) == 3.0.
static func cap_embers(m: float, t: Dictionary) -> float:
	return minf(m, float(t.get("embers_cap", INF)))

## Total multiplier `k` (difficulty x Пепел x виток, and NG+ for a boss) held at
## table `t`'s cap `key`: enemy_hp_cap, boss_hp_cap, enemy_dmg_cap (balance pass
## 3; absent = no cap). Never below 1 by the cap. Pure.
## E.g. cap_for(3.1, "boss_hp_cap", {"boss_hp_cap": 1.6}) == 1.6.
static func cap_for(k: float, key: String, t: Dictionary) -> float:
	return minf(k, maxf(1.0, float(t.get(key, INF))))

## Damage multiplier of the current level x Пепел x виток, held at enemy_dmg_cap.
static func enemy_dmg() -> float:
	return cap_for(f("enemy_dmg"), "enemy_dmg_cap", table())

## The wind-up factor `extra` (Пепел x виток) of an ordinary enemy, lowered so the
## total level_w x extra never falls under table `t`'s mob_wind_floor (balance
## pass 3, the bosses' boss_wind_total_floor for mobs). A level that is faster
## on its own keeps its own value. Pure. E.g. level 0.88, extra 0.62, floor 0.72
## -> 0.818 (total 0.72).
static func mob_wind_k(level_w: float, extra: float, t: Dictionary) -> float:
	var fl := float(t.get("mob_wind_floor", 0.0))
	if level_w <= 0.0 or fl <= 0.0:
		return extra
	return maxf(level_w * extra, minf(fl, level_w)) / level_w

## Revive tokens of one run at `level` (F5).
static func revives_for(level: String, t: Dictionary) -> int:
	return maxi(0, roundi(value(level, "revives", t)))

## True for a stat key that is an attack wind-up time ("wind", "*_wind").
## min_windup is not one: it is the readability floor and never shrinks.
static func is_windup_key(key: String, t: Dictionary) -> bool:
	var keys: Array = t.get("windup_keys", ["wind"])
	if key in keys:
		return true
	for suf: Variant in t.get("windup_suffixes", [t.get("windup_suffix", "_wind")]):
		if key.ends_with(String(suf)):
			return true
	return false

## Copy of an enemy stats row with every wind-up key × windup (F2). The input
## row is never changed (it is the shared Tune row). Identity returns `stats`.
## `extra` multiplies on top (the Пепел vow «Быстрый замах»).
## A shortened wind-up never ends under table `t`'s wind_abs_floor seconds
## (balance pass 3), unless the row's own value is already shorter.
static func scale_windups(stats: Dictionary, level: String, t: Dictionary, extra: float = 1.0) -> Dictionary:
	var m := value(level, "windup", t) * extra
	if is_equal_approx(m, 1.0):
		return stats
	var fl := float(t.get("wind_abs_floor", 0.0))
	var out := stats.duplicate(true)
	for k: String in out:
		if is_windup_key(k, t) and (out[k] is float or out[k] is int):
			var v := float(out[k])
			out[k] = maxf(v * m, minf(v, fl)) if m < 1.0 else v * m
	return out
