## Пепел (fix-plan P1-9, economy-and-meta §3.9): modular difficulty after the
## first win, in the manner of a pact of vows. The player takes vows at the
## Пророк; every rank costs Ash points (cap grows with wins) and multiplies a
## difficulty key. The ONE place that turns the chosen vows into numbers:
## Difficulty.f / heal / embers_mult multiply Ash.mult(key); Enemy wind-ups,
## the haven heal, the elite chance and the ward read it too.
## Separate from the difficulty level: both multiply. Data: assets/data/ash.json.
## `vows` (id -> rank) is set by the Game autoload from meta.story.vows.
class_name Ash
extends RefCounted

## Vows in force (id -> rank). Game sets it on load and on change; tests set it.
static var vows: Dictionary = {}

## The Ash table (assets/data/ash.json).
static func table() -> Dictionary:
	return Tune.table("ash")

## Vow ids in menu order.
static func order(t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: Variant in t.get("order", (t.get("vows", {}) as Dictionary).keys()):
		out.append(String(id))
	return out

## Ash points of `v` (sum of weight × rank). Pure.
static func points_of(v: Dictionary, t: Dictionary) -> int:
	var n := 0
	var rows: Dictionary = t.get("vows", {})
	for id: String in v:
		n += int((rows.get(id, {}) as Dictionary).get("weight", 1)) * int(v[id])
	return n

## Points allowed after `wins` victories with `bosses` lair bosses beaten
## (БЛ-2: the first vow opens after the first boss kill):
## min(cap_max, cap_first_boss × [bosses > 0] + cap_per_win × wins). Pure.
static func cap(wins: int, t: Dictionary, bosses: int = 0) -> int:
	var first := int(t.get("cap_first_boss", 0)) if bosses > 0 or wins > 0 else 0
	return mini(int(t.get("cap_max", 14)), first + int(t.get("cap_per_win", 3)) * maxi(wins, 0))

## Multiplier of `key` under `v`: product of (1 + per_rank × rank), never below 0. Pure.
static func mult_of(key: String, v: Dictionary, t: Dictionary) -> float:
	var m := 1.0
	var rows: Dictionary = t.get("vows", {})
	for id: String in v:
		var fx: Dictionary = (rows.get(id, {}) as Dictionary).get("effects", {})
		if fx.has(key):
			m *= maxf(0.0, 1.0 + float(fx[key]) * int(v[id]))
	return m

## «Навь гуще» steps added by `v` (effect `dark` × rank; each thins the ward). Pure.
static func dark_of(v: Dictionary, t: Dictionary) -> int:
	var n := 0
	var rows: Dictionary = t.get("vows", {})
	for id: String in v:
		n += int(((rows.get(id, {}) as Dictionary).get("effects", {}) as Dictionary).get("dark", 0)) * int(v[id])
	return n

## Embers multiplier of `v`: 1 + embers_per_point × points. Pure.
static func embers_of(v: Dictionary, t: Dictionary) -> float:
	return 1.0 + float(t.get("embers_per_point", 0.1)) * points_of(v, t)

## Next rank of vow `id` when picked: +1, or back to 0 past its max or when the
## next rank would pass the cap. Pure.
static func next_rank(v: Dictionary, id: String, wins: int, t: Dictionary, bosses: int = 0) -> int:
	var row: Dictionary = (t.get("vows", {}) as Dictionary).get(id, {})
	var r := int(v.get(id, 0)) + 1
	if r > int(row.get("max", 1)):
		return 0
	var after := v.duplicate()
	after[id] = r
	return r if points_of(after, t) <= cap(wins, t, bosses) else 0

## Picks vow `id` in `meta` (cycles its rank) and stores vows and points in
## meta.story; returns the new rank.
static func pick(meta: MetaState, id: String, t: Dictionary) -> int:
	var v: Dictionary = (meta.story.get("vows", {}) as Dictionary).duplicate()
	var r := next_rank(v, id, meta.wins, t, meta.bosses_beaten())
	if r == 0:
		v.erase(id)
	else:
		v[id] = r
	meta.story["vows"] = v
	meta.story["ash"] = points_of(v, t)
	return r

## Sum of additive rule effect `key` (effect × rank) under `v`. Pure.
static func add_of(key: String, v: Dictionary, t: Dictionary) -> float:
	var n := 0.0
	var rows: Dictionary = t.get("vows", {})
	for id: String in v:
		n += float(((rows.get(id, {}) as Dictionary).get("effects", {}) as Dictionary).get(key, 0.0)) * int(v[id])
	return n

## Перекрёсток-style mods of the rule vows in `v` (CrossroadsRules.combine). Pure.
static func mods_of(v: Dictionary, t: Dictionary) -> Dictionary:
	var list: Array = []
	var rows: Dictionary = t.get("vows", {})
	for id: String in v:
		if int(v[id]) > 0 and (rows.get(id, {}) as Dictionary).has("mods"):
			list.append((rows[id] as Dictionary).mods)
	return CrossroadsRules.combine(list)

## Sum of additive rule effect `key` under the vows in force.
static func add(key: String) -> float:
	return add_of(key, vows, table()) if not vows.is_empty() else 0.0

## Rule-vow mods in force.
static func mods() -> Dictionary:
	return mods_of(vows, table()) if not vows.is_empty() else {}

## Multiplier of `key` under the vows in force.
static func mult(key: String) -> float:
	return mult_of(key, vows, table()) if not vows.is_empty() else 1.0

## «Навь гуще» steps under the vows in force (Ward.ash_level).
static func dark() -> int:
	return dark_of(vows, table()) if not vows.is_empty() else 0

## Embers multiplier under the vows in force.
static func embers() -> float:
	return embers_of(vows, table()) if not vows.is_empty() else 1.0

## Ash points in force.
static func points() -> int:
	return points_of(vows, table()) if not vows.is_empty() else 0
