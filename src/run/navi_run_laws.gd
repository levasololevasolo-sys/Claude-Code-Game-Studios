## Run-level laws of the витки Нави (design/gdd/navi-turns.md §3.2, §3.5, F3-F5,
## edge cases 7, 12): elites by виток (laws 6 and 14), reinforcements (law 12),
## the omen post of the boss laws (3, 7, 11, 15), darkness (law 9) and the boss
## hp step. Pure rules over the виток `n` and the navi.json table `t`; the
## no-argument wrappers read Navi.level and Navi.table(). Виток 0 is identity:
## every helper returns its input, 1.0, false or "".
class_name NaviRunLaws
extends RefCounted

# ---------------- law lookup ----------------

## Виток of the first law whose fx[`key`] equals `value` (any value when
## `value` is null); 99 when no law has it. Pure.
static func law_from(t: Dictionary, key: String, value: Variant = null) -> int:
	for row: Variant in t.get("levels", []):
		if not (row is Dictionary):
			continue
		var fx: Dictionary = (row as Dictionary).get("fx", {})
		if fx.has(key) and (value == null or (typeof(fx[key]) == typeof(value) and fx[key] == value)):
			return int((row as Dictionary).get("n", 99))
	return 99

static func _elite(t: Dictionary) -> Dictionary:
	return t.get("elite", {}) if t.get("elite") is Dictionary else {}

## Виток from which law 6 (Закон Отметин) holds: elite.first_room_elite_from,
## else the law with fx.elite "from_6".
static func from6(t: Dictionary) -> int:
	var e := _elite(t)
	return int(e.get("first_room_elite_from", law_from(t, "elite", "from_6")))

# ---------------- elites (law 6 and 14, F3) ----------------

## F3: chance of an elite at виток `n` given the base chance `c0` (tuning
## elite_chance, already × Пепел): min(cap, c0 + c1·n + c6·[n ≥ 6]). Виток 0
## returns `c0` untouched. Pure.
static func elite_chance(c0: float, n: int, t: Dictionary) -> float:
	if n <= 0:
		return c0
	var e := _elite(t)
	var p := c0 + float(e.get("chance_per_level", 0.0)) * n
	if n >= from6(t):
		p += float(e.get("chance_from_6", 0.0))
	return minf(float(e.get("chance_cap", 1.0)), p)

## Elite chance multiplier for code that multiplies the base chance (room mode
## elite_mult): elite_chance(c0) / c0. Pure.
static func elite_chance_mult(c0: float, n: int, t: Dictionary) -> float:
	if n <= 0 or c0 <= 0.0:
		return 1.0
	return elite_chance(c0, n, t) / c0

## Location tier from which elites come: `base` (tuning elite_from_tier), from
## виток 6 elite.from_tier_from_6. Pure.
static func elite_from_tier(base: int, n: int, t: Dictionary) -> int:
	if n <= 0 or n < from6(t):
		return base
	return mini(base, int(_elite(t).get("from_tier_from_6", base)))

## Elites per pack: `base` (tuning elite_max), from виток 6 + elite.max_add_from_6. Pure.
static func elite_max(base: int, n: int, t: Dictionary) -> int:
	if n <= 0 or n < from6(t):
		return base
	return base + int(_elite(t).get("max_add_from_6", 0))

## True when elites may appear: the old gate (tier ≥ elite_from_tier after the
## first boss win) or, on a виток, tier ≥ elite_from_tier(...) (a виток above 0
## means a win already). Pure.
static func elites_ok(tier: int, base_from: int, bosses_beaten: int, n: int, t: Dictionary) -> bool:
	if n <= 0:
		return tier >= base_from and bosses_beaten > 0
	return tier >= elite_from_tier(base_from, n, t)

## True when the first combat room of each location holds a guaranteed elite (law 6). Pure.
static func first_room_elite(n: int, t: Dictionary) -> bool:
	return n > 0 and n >= from6(t)

## True when elites may carry a second mark at виток `n` (law 14). Pure.
static func second_mark_on(n: int, t: Dictionary) -> bool:
	return n > 0 and n >= int(_elite(t).get("second_mark_from", 99))

## Law 14: the second mark of an elite of `kind` whose first mark is `first`:
## with second_mark_chance a mark of tune "elite_marks" not in elite_forbid[kind]
## and not equal to `first`; "" otherwise (and always below second_mark_from).
## Draws from `rng` only when the law holds, so lower витки keep their streams.
static func second_mark(rng: RandomNumberGenerator, kind: String, first: String, n: int, t: Dictionary, tune: Dictionary) -> String:
	if first == "" or not second_mark_on(n, t):
		return ""
	if rng.randf() >= float(_elite(t).get("second_mark_chance", 0.0)):
		return ""
	var pool := second_pool(kind, first, tune)
	if pool.is_empty():
		return ""
	return pool[rng.randi_range(0, pool.size() - 1)]

## Marks a second mark may be for `kind` after `first`: every elite_marks key not
## in elite_forbid[kind] and not `first`. Pure.
static func second_pool(kind: String, first: String, tune: Dictionary) -> Array[String]:
	var forbid: Array = (tune.get("elite_forbid", {}) as Dictionary).get(kind, [])
	var out: Array[String] = []
	for m: String in (tune.get("elite_marks", {}) as Dictionary):
		if m != first and not m in forbid:
			out.append(m)
	return out

## True when elites carry the haste aura at виток `n` (law 14). Pure.
static func aura_on(n: int, t: Dictionary) -> bool:
	return n > 0 and n >= int(_elite(t).get("aura_from", 99))

## The haste aura of law 14: {r, haste, cd_mult, pulse} ({} below aura_from). Pure.
static func aura(n: int, t: Dictionary) -> Dictionary:
	if not aura_on(n, t):
		return {}
	var e := _elite(t)
	return { "r": float(e.get("aura_r", 240.0)), "haste": float(e.get("aura_haste", 1.0)),
		"cd_mult": float(e.get("aura_cd_mult", 1.0)), "pulse": float(e.get("aura_pulse", 0.25)) }

# ---------------- reinforcements (law 12) ----------------

## True when law 12 (fx.reinforce) holds at виток `n`. Pure.
static func reinforce_on(n: int, t: Dictionary) -> bool:
	return n > 0 and n >= law_from(t, "reinforce", true)

## The reinforce block of navi.json. Pure.
static func reinforce_cfg(t: Dictionary) -> Dictionary:
	return t.get("reinforce", {}) if t.get("reinforce") is Dictionary else {}

## True when a room's reinforcements are due now: the law holds, not used yet in
## this room, the room spawned ≥ min_room and the living drop to `trigger` (but
## the room is not empty). Pure.
static func reinforce_due(n: int, t: Dictionary, used: bool, spawned: int, alive: int) -> bool:
	if used or not reinforce_on(n, t):
		return false
	var c := reinforce_cfg(t)
	return spawned >= int(c.get("min_room", 3)) and alive > 0 and alive <= int(c.get("trigger", 1))

## True when room tags `tags` (any of "boss", "mini_boss", "shrine",
## "first_run") rule reinforcements out by reinforce.not_in. Pure.
static func reinforce_blocked(tags: Array, t: Dictionary) -> bool:
	for tag: Variant in reinforce_cfg(t).get("not_in", []):
		if tag in tags:
			return true
	return false

## The reinforcement pool: the location `roster` plus the navi kinds open now
## (Navi.kinds_at keys), each once, in a stable order. Pure.
static func reinforce_pool(roster: Array, navi_kinds: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k: Variant in roster:
		if not String(k) in out:
			out.append(String(k))
	var extra: Array = navi_kinds.keys()
	extra.sort()
	for k: Variant in extra:
		if not String(k) in out:
			out.append(String(k))
	return out

## The navi.json `location` key of location tier `tier`: reinforce.loc_keys[tier],
## else the location's lib ("swamp", "forest", "frost"). Pure.
static func location_key(tier: int, loc_row: Dictionary, t: Dictionary) -> String:
	var keys: Dictionary = reinforce_cfg(t).get("loc_keys", {})
	if keys.has(str(tier)):
		return String(keys[str(tier)])
	return String(loc_row.get("lib", ""))

## X of the two view edges where reinforcements walk in: just inside the view
## (by `inset`) and inside [lo, hi]. [left, right]. Pure.
static func edge_xs(view_c: float, view_w: float, inset: float, lo: float, hi: float) -> Array[float]:
	var l := clampf(view_c - view_w / 2.0 + inset, lo, hi)
	var r := clampf(view_c + view_w / 2.0 - inset, lo, hi)
	var out: Array[float] = [l, r]
	return out

# ---------------- darkness (law 9) ----------------

## Product of fx.world[`key`] of every law of витки 1..n (1.0 when none). Pure.
static func world_mult_at(key: String, n: int, t: Dictionary) -> float:
	if n <= 0:
		return 1.0
	var m := 1.0
	for row: Variant in t.get("levels", []):
		if not (row is Dictionary) or int((row as Dictionary).get("n", 99)) > n:
			continue
		var w: Variant = ((row as Dictionary).get("fx", {}) as Dictionary).get("world")
		if w is Dictionary and (w as Dictionary).has(key):
			m *= float(w[key])
	return m

## Law 9 at the current виток: multiplier of the world key `key`
## (amulet_light_mult, brazier_r_mult, nav_reveal_mult).
static func world_mult(key: String) -> float:
	if Navi.level <= 0:
		return 1.0
	return world_mult_at(key, Navi.level, Navi.table())

## Amulet light radius multiplier now (law 9, amulet_light_mult). Like Пепел
## «Навь темнее» it stacks with the other darkness; Лихо's light cap still wins.
static func light_mult() -> float:
	return world_mult("amulet_light_mult")

# ---------------- bosses (F4, F5) ----------------

## Hp step of an enemy at виток `n`: bosses 1 + step.boss_hp·n, the rest
## 1 + step.enemy_hp·n (Navi.mult_at). Pure.
static func hp_step(is_boss: bool, n: int, t: Dictionary) -> float:
	return Navi.mult_at("boss_hp" if is_boss else "enemy_hp", n, t)

## F5: the виток's extra wind-up factor for a boss. `base_total` = the boss's
## total wind-up multiplier without the виток (difficulty × Пепел × ng_wind),
## `navi_w` = the виток's wind_k. The total base_total × navi_w never goes under
## boss_wind_total_floor because of the виток (a total already under the floor
## at виток 0 is kept, never raised). Returns the factor to use instead of
## navi_w. Pure.
static func boss_wind_k(base_total: float, navi_w: float, t: Dictionary) -> float:
	if is_equal_approx(navi_w, 1.0) or base_total <= 0.0:
		return navi_w
	var fl := float((t.get("step", {}) as Dictionary).get("boss_wind_total_floor", 0.0))
	var total := maxf(base_total * navi_w, minf(fl, base_total))
	return total / base_total

# ---------------- omen (boss laws) ----------------

## The boss whose omen stands in the first combat room of a run on виток `n`:
## the law of exactly `n` is a boss law with fx.omen; among its boss_stages the
## boss of `first_boss` (the run's first location) wins, else the first one.
## The id is a key of boss_stages ("koschei_2" -> "koschei"). "" when none. Pure.
## A law with fx.omen_boss "first_land" and no boss_stages (law 15 zloba) gives
## `first_boss` (its sign is the first land's boss). `roll` >= 0 (e.g. the run
## count) rotates the omen among the law's bosses (law 3: Кикимора, Лихо, Яга),
## so each boss's omen shows; -1 keeps the first-land rule. Bosses in `absent`
## (absent_bosses: Яга on Лихо's turn and back) are left out of the rotation.
static func omen_boss(n: int, t: Dictionary, first_boss: String = "", roll: int = -1, absent: Array = []) -> String:
	if n <= 0:
		return ""
	var law := Navi.law_of(n, t)
	var fx: Dictionary = law.get("fx", {})
	if not bool(fx.get("omen", false)):
		return ""
	var ids: Array[String] = []
	for b: Variant in fx.get("boss_stages", []):
		ids.append(stage_boss(String(b), t))
	if ids.is_empty():
		return first_boss if String(fx.get("omen_boss", "")) == "first_land" else ""
	# review2 logic B7: a boss who does not hold its lair this run is not named
	var here := ids.filter(func(b: String) -> bool: return not b in absent)
	if not here.is_empty():
		ids.assign(here)
	if roll >= 0:
		return ids[roll % ids.size()]
	return first_boss if first_boss in ids else ids[0]

## The key of the omen line on виток `n` (navi_lines.json "omen_<key>"): the
## law's id for a law without boss stages (law 15: "zloba"), the raw
## boss_stages entry otherwise ("koschei_2" on law 19, so its own omen shows,
## not the виток 11 one) — `boss` (omen_boss) picks the entry. "" when none. Pure.
static func omen_key(n: int, t: Dictionary, boss: String) -> String:
	if boss == "":
		return ""
	var law := Navi.law_of(n, t)
	var fx: Dictionary = law.get("fx", {})
	var raw: Array = fx.get("boss_stages", [])
	if raw.is_empty():
		return String(law.get("id", boss))
	for b: Variant in raw:
		if stage_boss(String(b), t) == boss:
			return String(b)
	return boss

## Boss key in boss_stages for a law's entry ("koschei_2" -> "koschei"). Pure.
static func stage_boss(id: String, t: Dictionary) -> String:
	var bs: Dictionary = t.get("boss_stages", {})
	if bs.has(id):
		return id
	var cut := id.rfind("_")
	return id.substr(0, cut) if cut > 0 and bs.has(id.substr(0, cut)) else id

## The omen line of `boss` at виток `n`: navi_lines.json `omen_<boss>` (a string,
## an array of strings, {text}, or a row of `lines` with id/key omen_<boss>),
## else the line of the boss stage opened at `n` (or the last open stage). Pure.
## `boss` may be an omen_key ("koschei_2", "zloba"): its stage fallback reads
## the stage_boss of it, a law without stages falls back to the law's desc.
static func omen_line(boss: String, n: int, t: Dictionary, lines_t: Dictionary) -> String:
	var key := "omen_" + boss
	var v: Variant = lines_t.get(key)
	var s := _text_of(v)
	if s != "":
		return s
	for row: Variant in lines_t.get("lines", []):
		if row is Dictionary and (String((row as Dictionary).get("id", "")) == key or String((row as Dictionary).get("key", "")) == key):
			s = _text_of(row)
			if s != "":
				return s
	var stages := Navi.boss_stages_at(stage_boss(boss, t), n, t)
	if stages.is_empty() and String(Navi.law_of(n, t).get("id", "")) == boss:
		return String(Navi.law_of(n, t).get("desc", ""))
	for st: Dictionary in stages:
		if int(st.get("from", 0)) == n:
			return String(st.get("line", ""))
	return String((stages[-1] as Dictionary).get("line", "")) if not stages.is_empty() else ""

static func _text_of(v: Variant) -> String:
	if v is String:
		return v
	if v is Array and not (v as Array).is_empty():
		return _text_of((v as Array)[0])
	if v is Dictionary:
		var d: Dictionary = v
		# "ru" first: navi_lines.json rows carry "text" as the localisation key
		# (OMEN_ZLOBA), so "text" before "ru" showed the key on the omen post.
		for k in ["ru", "text", "line"]:
			if d.get(k) is String:
				return d[k]
		if d.get("lines") is Array:
			return _text_of(d.lines)
	return ""

## The glyph the omen post carries for `boss` (navi.json omen.glyphs, "eye" by default). Pure.
static func omen_glyph(boss: String, t: Dictionary) -> String:
	return String(((t.get("omen", {}) as Dictionary).get("glyphs", {}) as Dictionary).get(boss, "eye"))

# ---------------- HUD ----------------

## The run HUD tag of виток `n` («Виток 6»), "" at виток 0. Pure.
static func hud_tag(n: int) -> String:
	return "Виток %d" % n if n > 0 else ""

## Bosses absent from the next run (review2 logic B7): for each location row
## of `locations` with an "alt_boss", the one of the pair that does not hold
## the lair now (RunDirector.alt_turn over `bosses`, meta.bosses). Pure.
static func absent_bosses(locations: Dictionary, bosses: Dictionary) -> Array:
	var out: Array = []
	for k: String in locations:
		var row: Variant = locations[k]
		if not (row is Dictionary) or not (row as Dictionary).has("alt_boss"):
			continue
		var alt := String(((row as Dictionary).alt_boss as Dictionary).get("boss", ""))
		out.append(String((row as Dictionary).get("boss", "")) if RunDirector.alt_turn(row, bosses) else alt)
	return out
