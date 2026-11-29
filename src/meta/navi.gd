## Витки Нави (design/gdd/navi-turns.md, contract navi-turns-contract.md):
## snowballing difficulty after each win, in the manner of Rogue Legacy.
## Виток N = 0..max. A win on виток N opens N+1 and picks it at once (the
## snowball); the Пророк can step back down to any opened виток. Виток N holds
## every law of витки 1..N. Виток 0 is identity: every helper returns 1.0, false
## or an empty list, so the game before the витки is unchanged.
## The ONE place that turns the виток into numbers and switches. Save: the
## MetaState `extra` dictionary key "navi" = {max, pick} (kept by MetaState as an
## unknown field, so the save format of MetaState itself does not change).
## Data: assets/data/navi.json. `level` is set by the Game autoload from the save.
class_name Navi
extends RefCounted

## Save key of the витки state inside MetaState.extra.
const SAVE_KEY: String = "navi"

## Виток in force (Game sets it on load, on a win and on a pick; tests set it).
static var level: int = 0

## The витки table (assets/data/navi.json).
static func table() -> Dictionary:
	return Tune.table("navi")

## Highest виток of the table.
static func cap(t: Dictionary) -> int:
	return int(t.get("max", 15))

## The saved state {max, pick} of `meta` (a fresh dictionary on an old save).
static func state(meta: MetaState) -> Dictionary:
	var s: Variant = meta.extra.get(SAVE_KEY)
	if not (s is Dictionary):
		# A save from before the витки: a veteran's wins open up to 3 витков
		# (navi-turns.md edge case: old saves), a new save starts on 0.
		var v := mini(meta.wins, 3)
		s = { "max": v, "pick": v }
		meta.extra[SAVE_KEY] = s
		# review3 logic N6: the Пророк still explains the виток the save opens on
		# (w3: the Хозяева's Навья стадия), as if the win had just opened it.
		NaviStory.note_new(meta, 0, v)
	var d: Dictionary = s
	d["max"] = maxi(0, int(d.get("max", 0)))
	d["pick"] = clampi(int(d.get("pick", d.max)), 0, int(d.max))
	return d

## Highest opened виток of `meta`.
static func reached(meta: MetaState) -> int:
	return int(state(meta).max)

## Picked виток of `meta` (the one the next run is played on).
static func picked(meta: MetaState) -> int:
	return int(state(meta).pick)

## A win on the picked виток: opens the next one (up to cap) and picks it.
## Returns the new picked виток. Pure over `meta`.
static func on_win(meta: MetaState, t: Dictionary) -> int:
	var s := state(meta)
	var won := int(s.pick)
	var nxt := mini(won + 1, cap(t))
	s["max"] = maxi(int(s.max), nxt)
	s["pick"] = nxt if nxt > won else int(s.pick)
	(meta.story.flags as Dictionary)["navi_%d" % nxt] = true
	var best: Dictionary = meta.story.get("navi_wins", {})
	best[str(won)] = int(best.get(str(won), 0)) + 1
	meta.story["navi_wins"] = best
	return int(s.pick)

## Picks виток `n` (clamped to 0..max). Returns the picked виток.
static func pick(meta: MetaState, n: int) -> int:
	var s := state(meta)
	s["pick"] = clampi(n, 0, int(s.max))
	return int(s.pick)

## Wins scored on виток `n` exactly (story gates «победить на витке N»).
static func wins_on(meta: MetaState, n: int) -> int:
	return int((meta.story.get("navi_wins", {}) as Dictionary).get(str(n), 0))

# ---------------- numbers ----------------

## Multiplier of difficulty key `key` at виток `n`: enemy_hp, enemy_dmg, windup
## (with its floor), embers (reward), anything else in `step` linearly. Pure.
static func mult_at(key: String, n: int, t: Dictionary) -> float:
	if n <= 0:
		return 1.0
	var step: Dictionary = t.get("step", {})
	if not step.has(key):
		return 1.0
	var m := 1.0 + float(step[key]) * n
	if key == "windup":
		m = maxf(float(step.get("windup_floor", 0.88)), m)
	return maxf(0.0, m)

## Multiplier of `key` at the current виток.
static func mult(key: String) -> float:
	if level <= 0:
		return 1.0
	return mult_at(key, level, table())

# ---------------- laws ----------------

## The law rows of витки 1..n, in order (each виток adds one).
static func laws_at(n: int, t: Dictionary) -> Array:
	var out: Array = []
	for row: Variant in t.get("levels", []):
		if row is Dictionary and int(row.get("n", 0)) <= n and int(row.get("n", 0)) >= 1:
			out.append(row)
	return out

## The law of exactly виток `n` ({} when none).
static func law_of(n: int, t: Dictionary) -> Dictionary:
	for row: Variant in t.get("levels", []):
		if row is Dictionary and int(row.get("n", 0)) == n:
			return row
	return {}

## True when behaviour `id` is on at виток `n` (its `from` reached). Pure.
static func behaviour_on_at(id: String, n: int, t: Dictionary) -> bool:
	var b: Variant = (t.get("behaviours", {}) as Dictionary).get(id)
	return b is Dictionary and n >= int((b as Dictionary).get("from", 99))

## True when behaviour `id` is on at the current виток.
static func behaviour_on(id: String) -> bool:
	return level > 0 and behaviour_on_at(id, level, table())

## Parameters of behaviour `id` ({} when unknown).
static func behaviour(id: String) -> Dictionary:
	return (table().get("behaviours", {}) as Dictionary).get(id, {})

## Behaviour ids on for enemy kind `kind` (or its `base` kind) at виток `n`.
## "*" in `kinds` means every kind except `not_kinds`. Keys starting with "_"
## are notes. Pure.
static func behaviours_for_at(kind: String, n: int, t: Dictionary, base: String = "") -> Array[String]:
	var out: Array[String] = []
	if n <= 0:
		return out
	var rows: Dictionary = t.get("behaviours", {})
	for id: String in rows:
		if id.begins_with("_") or not (rows[id] is Dictionary):
			continue
		var b: Dictionary = rows[id]
		if n < int(b.get("from", 99)):
			continue
		var ks: Array = b.get("kinds", [])
		var hit := kind in ks or (base != "" and base in ks)
		if "*" in ks and not kind in (b.get("not_kinds", []) as Array) and not (base != "" and base in (b.get("not_kinds", []) as Array)):
			hit = true
		if hit:
			out.append(id)
	return out

## Behaviour ids on for `kind` at the current виток (base kind from enemies.json).
static func behaviours_for(kind: String) -> Array[String]:
	if level <= 0:
		return []
	var row: Dictionary = Tune.table("enemies").get(kind, {}) if Tune.table("enemies").get(kind) is Dictionary else {}
	return behaviours_for_at(kind, level, table(), String(row.get("base", "")))

## True when behaviour `id` is on for an enemy of `kind` at the current виток.
static func has(kind: String, id: String) -> bool:
	return level > 0 and id in behaviours_for(kind)

## New kinds opened for `location` at виток `n`: id -> weight. Pure.
static func kinds_at(location: String, n: int, t: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if n <= 0:
		return out
	var rows: Dictionary = t.get("kinds", {})
	for id: String in rows:
		if id.begins_with("_") or not (rows[id] is Dictionary):
			continue
		var k: Dictionary = rows[id]
		if String(k.get("location", "")) == location and n >= int(k.get("from", 99)):
			out[id] = float(k.get("weight", 1.0))
	return out

## Elite chance multiplier at виток `n`: 1 + chance_per_level × n. Pure.
static func elite_mult_at(n: int, t: Dictionary) -> float:
	if n <= 0:
		return 1.0
	return 1.0 + float((t.get("elite", {}) as Dictionary).get("chance_per_level", 0.0)) * n

## True when elites carry two marks at виток `n`.
static func double_marks_at(n: int, t: Dictionary) -> bool:
	var e: Dictionary = t.get("elite", {})
	return n > 0 and e.has("double_from") and n >= int(e.double_from)

## Boss stages of `boss` opened at виток `n`, in order of `from`. Pure.
static func boss_stages_at(boss: String, n: int, t: Dictionary) -> Array:
	var out: Array = []
	if n <= 0:
		return out
	var rows: Variant = (t.get("boss_stages", {}) as Dictionary).get(boss, [])
	if not (rows is Array):
		return out
	for row: Variant in rows:
		if row is Dictionary and n >= int(row.get("from", 99)):
			out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.from) < int(b.from))
	return out

## Boss stages of `boss` at the current виток.
static func boss_stages(boss: String) -> Array:
	return boss_stages_at(boss, level, table())

## Mini-boss scaling at виток `n`: {hp, dmg} multipliers. Pure.
static func mini_mult_at(id: String, n: int, t: Dictionary) -> Dictionary:
	var rv: Variant = (t.get("mini_bosses", {}) as Dictionary).get(id, {})
	var r: Dictionary = rv if rv is Dictionary else {}
	if n <= 0 or r.is_empty():
		return { "hp": 1.0, "dmg": 1.0 }
	return { "hp": 1.0 + float(r.get("hp_per_level", 0.0)) * n, "dmg": 1.0 + float(r.get("dmg_per_level", 0.0)) * n }

## Display name of виток `n` («Виток 3 · Шишиги поют»).
static func title_of(n: int, t: Dictionary) -> String:
	if n <= 0:
		return "Явь"
	var law := law_of(n, t)
	return "Виток %d · %s" % [n, String(law.get("name", ""))] if not law.is_empty() else "Виток %d" % n
