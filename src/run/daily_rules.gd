## «Нить дня» (ТЗ GD-09): a run on the day's shared seed. The seed is the
## date as YYYYMMDD; the run draws its 3 Доли, start weapon, levels (forks,
## trails), patrons and rune offers from it, with the Родовое древо bonuses,
## Пепел vows and витки off and the door unlocks fixed (tuning.json "daily"),
## so two starts on one date play the same. The best result of each day
## (tier, time, kills) is kept locally in MetaState.extra.daily. Pure rules;
## the main menu, RunDirector and DailyScreen use them.
class_name DailyRules
extends RefCounted

## MetaState.extra key of the results.
const EXTRA_KEY: String = "daily"
## unlock_flow.json mechanic id that opens the menu item.
const MECHANIC: String = "daily"

## The tuning "daily" table.
static func cfg(t: Dictionary) -> Dictionary:
	return t.get("daily", {})

## Seed of the date `d` ({year, month, day}, Time.get_date_dict_from_system()).
## E.g. seed_of({"year": 2026, "month": 11, "day": 29}) == 20261129.
static func seed_of(d: Dictionary) -> int:
	return int(d.get("year", 2000)) * 10000 + int(d.get("month", 1)) * 100 + int(d.get("day", 1))

## Today's seed (the system's local date).
static func today() -> int:
	return seed_of(Time.get_date_dict_from_system())

## «29.11.2026» for seed 20261129.
static func date_text(day_seed: int) -> String:
	return "%02d.%02d.%04d" % [day_seed % 100, floori(day_seed / 100.0) % 100, floori(day_seed / 10000.0)]

## Finished runs that open the menu item (unlock_flow.json mechanic "daily";
## absent = never). Pure.
static func unlock_run(flow: Dictionary) -> int:
	for m: Dictionary in flow.get("mechanics", []):
		if String(m.get("id", "")) == MECHANIC:
			return int(m.get("run", 0))
	return 1 << 30

## True when a slot summary `s` (SaveSlots.slot_summary) may start the day's
## run: open by its runs, and no run of its own waits at a rest stop (the
## daily run would overwrite that snapshot). Pure.
static func offered(s: Dictionary, flow: Dictionary) -> bool:
	return not s.is_empty() and not s.has("foreign") and not s.has("broken") \
		and int(s.get("runs", 0)) >= unlock_run(flow) and not bool(s.get("run_on", false))

## Start weapon id of day `day_seed`: daily.weapons[seed % size] ("" = none). Pure.
static func weapon(day_seed: int, t: Dictionary) -> String:
	var ws: Array = cfg(t).get("weapons", [])
	return String(ws[posmod(day_seed, ws.size())]) if not ws.is_empty() else ""

## Door unlocks of a day's run: fixed finished runs and bosses (daily.runs,
## daily.bosses), so every save opens the same gods and door types.
static func unlock_args(t: Dictionary) -> Vector2i:
	return Vector2i(int(cfg(t).get("runs", 10)), int(cfg(t).get("bosses", 1)))

## The result of run `r` (RunState.to_dict()): {tier, time, kills}. Pure.
static func result_of(r: Dictionary) -> Dictionary:
	return { "tier": int(r.get("tier", 1)), "time": roundf(float(r.get("time", 0.0)) * 10.0) / 10.0, "kills": int(r.get("kills", 0)) }

## True when result `a` beats `b` ({} = no result): deeper tier first, then
## more kills, then less time. Pure.
static func better(a: Dictionary, b: Dictionary) -> bool:
	if b.is_empty():
		return not a.is_empty()
	if int(a.tier) != int(b.tier):
		return int(a.tier) > int(b.tier)
	if int(a.kills) != int(b.kills):
		return int(a.kills) > int(b.kills)
	return float(a.time) < float(b.time)

## Best result of day `day_seed` in `extra` (MetaState.extra), {} = none.
static func best(extra: Dictionary, day_seed: int) -> Dictionary:
	return ((extra.get(EXTRA_KEY, {}) as Dictionary).get(str(day_seed), {}) as Dictionary)

## Puts result `res` of day `day_seed` into `extra`.daily when it beats the
## day's best; keeps the daily.keep_days newest days. Returns true on a new best.
static func record(extra: Dictionary, day_seed: int, res: Dictionary, t: Dictionary) -> bool:
	var days: Dictionary = (extra.get(EXTRA_KEY, {}) as Dictionary).duplicate()
	var key := str(day_seed)
	var won := better(res, days.get(key, {}) as Dictionary)
	if won:
		days[key] = res.duplicate()
	var keys: Array = days.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(a) > int(b))
	for i in range(int(cfg(t).get("keep_days", 30)), keys.size()):
		days.erase(keys[i])
	extra[EXTRA_KEY] = days
	return won
