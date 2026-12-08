## Which enemy kinds make up a pack, and the factory from kind id to node.
## Pure logic except make(). Rules: GDD enemies-and-elites §3.2 (at most
## max_flyers_per_pack flyers in a pack), §3.3 (roster + late kinds), prototype genWaves.
class_name EnemyRoster
extends RefCounted

## Kind id -> script. A new kind = one file + one line here + one row in enemies.json.
const KINDS: Dictionary = {
	"crawler": preload("res://src/enemies/crawler.gd"),
	"bat": preload("res://src/enemies/bat.gd"),
	"sentry": preload("res://src/enemies/sentry.gd"),
	"thrower": preload("res://src/enemies/thrower.gd"),
	"bloat": preload("res://src/enemies/bloat.gd"),
	"knight": preload("res://src/enemies/knight.gd"),
	"ringer": preload("res://src/enemies/ringer.gd"),
	"rootling": preload("res://src/enemies/rootling.gd"),
	"wolf": preload("res://src/enemies/wolf.gd"),
	"jelly": preload("res://src/enemies/cold_spirit.gd"),
	"balvan": preload("res://src/enemies/balvan.gd"),
	"shishiga": preload("res://src/enemies/shishiga.gd"),
	"bognitsa": preload("res://src/enemies/bognitsa.gd"),
	"vodyanitsa": preload("res://src/enemies/vodyanitsa.gd"),
	"karachun": preload("res://src/enemies/karachun.gd"),
	"snezhnitsa": preload("res://src/enemies/snezhnitsa.gd"),
	"sosulnik": preload("res://src/enemies/sosulnik.gd"),
	"mara": preload("res://src/enemies/mara.gd"),
	"suchkovik": preload("res://src/enemies/suchkovik.gd"),
	"lesavka": preload("res://src/enemies/lesavka.gd"),
	# Locations 4-5 (bestiary §3.5, package 17): each a base kind's script plus its own move.
	"zmeyonysh": preload("res://src/enemies/zmeyonysh.gd"),
	"letavets": preload("res://src/enemies/letavets.gd"),
	"polkan": preload("res://src/enemies/polkan.gd"),
	"ognevitsa": preload("res://src/enemies/ognevitsa.gd"),
	"anchutka": preload("res://src/enemies/anchutka.gd"),
	"shulikun": preload("res://src/enemies/shulikun.gd"),
	"bone_warrior": preload("res://src/enemies/bone_warrior.gd"),
	"bone_archer": preload("res://src/enemies/bone_archer.gd"),
	"vran": preload("res://src/enemies/vran.gd"),
	"kladovik": preload("res://src/enemies/kladovik.gd"),
	"statue": preload("res://src/enemies/statue.gd"),
	"kostnik": preload("res://src/enemies/kostnik.gd"),
}

## New, not yet set up enemy of `kind` (null for an unknown kind). A kind with
## its own script in KINDS runs it; a reskin (enemies.json row with "base") is
## the base kind's script under its own id.
static func make(kind: String) -> Enemy:
	var b := kind if KINDS.has(kind) else base_of(kind, Tune.table("enemies"))
	if not KINDS.has(b):
		push_error("EnemyRoster: unknown kind '%s'" % kind)
		return null
	var e := (KINDS[b] as GDScript).new() as Enemy
	if b != kind:
		e.skin_id = kind
		e.kind_id = kind
	return e

## Script kind of `kind`: its row's "base" when set, else itself (pure).
static func base_of(kind: String, table: Dictionary) -> String:
	var row: Variant = table.get(kind, {})
	return String((row as Dictionary).get("base", kind)) if row is Dictionary else kind

## Roster of location `tier` (enemies-and-elites §3.3): {roster, late, intro}
## from locations.json, falling back to tuning swamp_roster / swamp_late.
## intro (bestiary §3.6) = kind -> first room k; {} = the old roster rules.
## Витки Нави (navi-turns.md §3.4): the kinds opened for the location's land at
## виток `navi_n` (-1 = Navi.level) join roster and intro from room 1; at виток 0
## the locations.json lists themselves come back, unchanged.
## The row is the location the active route plays at `tier` (RunRoute.key,
## TZ LD-4); with no run bound that is str(tier).
static func for_tier(tier: int, locs: Dictionary, t: Dictionary, navi_n: int = -1) -> Dictionary:
	var row: Dictionary = locs.get(RunRoute.key(tier), {})
	var out := { "roster": row.get("roster", t.get("swamp_roster", [])), "late": row.get("late", t.get("swamp_late", [])),
		"intro": row.get("intro", {}) }
	var nk := navi_kinds(tier, locs, navi_n)
	if nk.is_empty():
		return out
	# Copies: the locations table is cached and shared.
	var roster: Array = (out.roster as Array).duplicate()
	var intro: Dictionary = (out.intro as Dictionary).duplicate()
	for id: String in nk:
		if not roster.has(id):
			roster.append(id)
		if not intro.is_empty() and not intro.has(id):
			intro[id] = 1
	out.roster = roster
	out.intro = intro
	return out

## Land id of location `tier` (locations.json "land" = navi.json kinds
## "location"); "" when the row has none. Pure.
static func land_of(tier: int, locs: Dictionary) -> String:
	var row: Variant = locs.get(RunRoute.key(tier), {})
	return String((row as Dictionary).get("land", "")) if row is Dictionary else ""

## Navi kinds of location `tier` at виток `navi_n` (-1 = Navi.level; `nt` {} =
## Navi.table()): id -> roster weight. {} at виток 0.
static func navi_kinds(tier: int, locs: Dictionary, navi_n: int = -1, nt: Dictionary = {}) -> Dictionary:
	var n := Navi.level if navi_n < 0 else navi_n
	if n <= 0:
		return {}
	var land := land_of(tier, locs)
	if land == "":
		return {}
	return Navi.kinds_at(land, n, nt if not nt.is_empty() else Navi.table())

## «First meeting» kinds of location `tier` at виток `n`: the Navi kinds that
## arrive exactly on виток n (navi.json kinds.*.from == n), in table order. They
## lead the first packs of room 1 (navi-turns.md §3.2 «Первая комната»). Pure.
static func navi_first(tier: int, locs: Dictionary, n: int, nt: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if n <= 0:
		return out
	var rows: Dictionary = nt.get("kinds", {})
	for id: String in Navi.kinds_at(land_of(tier, locs), n, nt):
		if int((rows.get(id, {}) as Dictionary).get("from", 99)) == n:
			out.append(id)
	return out

## Navi context of a pack build at the current виток: {w: id -> weight,
## first: navi_first}; both empty at виток 0.
static func navi_pack_ctx(tier: int) -> Dictionary:
	if Navi.level <= 0:
		return { "w": {}, "first": [] }
	var locs := Tune.table("locations")
	var nt := Navi.table()
	return { "w": navi_kinds(tier, locs, Navi.level, nt), "first": navi_first(tier, locs, Navi.level, nt) }

## True when a random pick of `id` is kept: a Navi kind of weight w is kept
## with chance w (`roll` in [0, 1)); any other kind always. Pure.
static func navi_keep(id: String, weights: Dictionary, roll: float) -> bool:
	return not weights.has(id) or roll < float(weights[id])

## Kind id with spawn spot `spot` (enemies.json "spot", e.g. "bog") among the
## keys of `intro`; "" = none.
static func spot_kind(intro: Dictionary, table: Dictionary, spot: String) -> String:
	for id: String in intro:
		var row: Dictionary = table.get(id, {})
		if String(row.get("spot", "")) == spot:
			return id
	return ""

## Pack of a location with an `intro` map (bestiary §3.6-3.7): kinds open from
## their room k; the lead cycles through them; caps per pack: pack_role_max by
## enemies.json pack_role (support/ranged/bruiser/flyer/ambusher), a support
## only from pack_support_min members, pack_min of a kind (Шишиги by 2), at most
## pack_kinds_max[tier] distinct kinds; the rest is filled from the k = 1 row.
## Kinds with a spawn spot stay out of packs while `spot_ok` (the room places
## them on its markers); without spots they join packs already surfaced.
## `navi` = a navi_pack_ctx dictionary (null = the current виток's): a Navi kind
## picked at random stays with its weight, and the kinds arriving on this виток
## lead the first packs of room 1. At виток 0 the rng draws are the old ones.
static func pack_kinds_intro(rng: RandomNumberGenerator, size: int, pack_i: int, k: int, tier: int,
		intro: Dictionary, table: Dictionary, t: Dictionary, spot_ok: bool = true, navi: Variant = null) -> Array[String]:
	var nv: Dictionary = navi if navi is Dictionary else navi_pack_ctx(tier)
	var nw: Dictionary = nv.get("w", {})
	var nfirst: Array = nv.get("first", [])
	var out: Array[String] = []
	var open: Array[String] = []
	var first: Array[String] = []
	for id: String in intro:
		var row: Dictionary = table.get(id, {})
		if String(row.get("spot", "")) != "" and (spot_ok or bool(row.get("spot_only", false))):
			continue
		if int(intro[id]) <= k:
			open.append(id)
			if int(intro[id]) <= 1:
				first.append(id)
	if open.is_empty():
		return out
	if first.is_empty():
		first = open
	var lead: String = open[(k + pack_i) % open.size()]
	if k == 1 and pack_i < nfirst.size() and open.has(String(nfirst[pack_i])):
		lead = String(nfirst[pack_i])
	_add_kind(out, lead, size, tier, table, t)
	var guard := 0
	while out.size() < size and guard < 48:
		guard += 1
		var pool: Array[String] = open if guard < 24 else first
		var pick: String = pool[rng.randi_range(0, pool.size() - 1)]
		if nw.has(pick) and not navi_keep(pick, nw, rng.randf()):
			continue
		_add_kind(out, pick, size, tier, table, t)
	while out.size() < size:
		var added := false
		for id: String in out.duplicate() + first:
			if _add_kind(out, id, size, tier, table, t) > 0:
				added = true
				break
		if not added:
			break
	return out

## How many of `id` can join `out` now under the §3.7 caps (0 = none).
static func kind_fits(out: Array[String], id: String, size: int, tier: int, table: Dictionary, t: Dictionary) -> int:
	var row: Dictionary = table.get(id, {})
	var role := String(row.get("pack_role", "fodder"))
	var kinds := {}
	var same_role := 0
	for o: String in out:
		kinds[o] = true
		if String((table.get(o, {}) as Dictionary).get("pack_role", "fodder")) == role:
			same_role += 1
	var kmax_arr: Array = t.get("pack_kinds_max", [99])
	if not kinds.has(id) and kinds.size() >= int(kmax_arr[clampi(tier - 1, 0, kmax_arr.size() - 1)]):
		return 0
	if role == "support" and size < int(t.get("pack_support_min", 3)):
		return 0
	var caps: Dictionary = t.get("pack_role_max", {})
	var n := maxi(1, int(row.get("pack_min", 1)) - out.count(id))
	if bool(row.get("pack_pairs", false)):
		n = 2  # Снежные волки only in pairs (bestiary §3.7 item 4).
	# §3.7.2: some roles are capped per kind (two ambushers of one kind), not per role.
	var per_kind: Array = t.get("pack_role_per_kind", [])
	var have := out.count(id) if per_kind.has(role) else same_role
	if caps.has(role) and have + n > int(caps[role]):
		return 0
	if out.size() + n > size:
		return 0
	return n

static func _add_kind(out: Array[String], id: String, size: int, tier: int, table: Dictionary, t: Dictionary) -> int:
	var n := kind_fits(out, id, size, tier, table, t)
	for i in n:
		out.append(id)
	return n

## Kinds of the `size` members of pack number `pack_i` (0-based) in room k of `tier`.
## `table` is the enemy table (flies flags), `t` the tuning dictionary.
static func pack_kinds(rng: RandomNumberGenerator, size: int, pack_i: int, k: int, tier: int,
		roster: Array, late: Array, table: Dictionary, t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if roster.is_empty():
		return out
	if tier == 1 and k == 1:
		for i in size:
			out.append(String(roster[0]))
		return out
	var pool: Array = roster.duplicate()
	if k >= int(t.get("late_from_room", 3)) or tier >= int(t.get("late_from_tier", 2)):
		pool.append_array(late)
	var max_fly := int(t.get("max_flyers_per_pack", 2))
	var flyers := 0
	var lead := String(roster[(k + pack_i) % roster.size()])
	out.append(lead)
	if _flies(lead, table):
		flyers += 1
	var ground: Array = pool.filter(func(id: Variant) -> bool: return not _flies(String(id), table))
	while out.size() < size:
		var id := String(pool[rng.randi_range(0, pool.size() - 1)])
		if _flies(id, table):
			if flyers >= max_fly:
				if ground.is_empty():
					break
				id = String(ground[rng.randi_range(0, ground.size() - 1)])
			else:
				flyers += 1
		out.append(id)
	return out

static func _flies(id: String, table: Dictionary) -> bool:
	var row: Variant = table.get(id)
	return row is Dictionary and bool((row as Dictionary).get("flies", false))
