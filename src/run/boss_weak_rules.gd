## «Чем светить» for lair bosses (status/tz CD-5 + SD-02; was С-14 «Слабость
## хозяина»). One rule for every enemy and boss: a weakness works only while
## the target is lit. The Привал names what opens the next location's boss;
## rune and secondary-weapon offer cards whose god / lore_tag matches carry
## «раскрывает X» (or «не раскрывает X» for a resisted one). In the fight a
## remedy hit on a lit boss opens its window (BossLore, tuning lore.effects
## boss_open) for T_win = t0 + weak_step_t × min(n_weak, weak_n_max) s; there
## is no passive spawn multiplier any more. Pure apart from `target` (the boss
## id of the current location, set by the RunDirector for the offer cards).
## Data: enemies.json "_lore".boss_rules (one table with the family rules).
class_name BossWeakRules
extends RefCounted

## Boss id the hero is heading to now ("" = none: base, tests).
static var target: String = ""

## The boss rules block of an enemies table ("_lore".boss_rules), {} when none.
static func from_enemies(enemies: Dictionary) -> Dictionary:
	var l: Variant = enemies.get("_lore", {})
	if not l is Dictionary:
		return {}
	var b: Variant = (l as Dictionary).get("boss_rules", {})
	return b if b is Dictionary else {}

## The table (enemies.json _lore.boss_rules), empty argument -> Tune.
static func table(tbl: Dictionary = {}) -> Dictionary:
	return tbl if not tbl.is_empty() else from_enemies(Tune.table("enemies"))

## Row of boss `id` ({} when it has none).
static func row(id: String, tbl: Dictionary) -> Dictionary:
	return (tbl.get("bosses", {}) as Dictionary).get(id, {})

## Tags of a rune row: its god, or its duo gods.
static func rune_tags(rune_row: Dictionary) -> Array:
	var out: Array = []
	if rune_row.has("god"):
		out.append(String(rune_row.god))
	for g: Variant in rune_row.get("gods", []):
		out.append(String(g))
	return out

## +1 when `tags` meet the boss's weak_tags, -1 when they meet its resist, else 0.
static func verdict(tags: Array, boss_row: Dictionary) -> int:
	for t: Variant in tags:
		if t in (boss_row.get("weak_tags", []) as Array):
			return 1
	for t: Variant in tags:
		if t in (boss_row.get("resist", []) as Array):
			return -1
	return 0

## Offer card mark for `tags` against boss `id`: «раскрывает Кикимору»,
## «не раскрывает Кикимору» or "".
static func mark(tags: Array, id: String, tbl: Dictionary) -> String:
	var r := row(id, tbl)
	if r.is_empty():
		return ""
	var who := String(r.get("accus", r.get("against", id)))
	match verdict(tags, r):
		1:
			return "раскрывает " + who
		-1:
			return "не раскрывает " + who
	return ""

## Status of a hit -> the god it comes from (runes.json "status" of each god).
const STATUS_GODS: Dictionary = {
	"shock": "perun", "cuts": "stribog", "curse": "veles", "root": "zhiva", "burn": "kupala",
	"wet": "kupala", "thread": "mokosh", "blind": "dazhbog", "halo": "khors", "yar": "yarilo",
	"gloom": "chernobog", "prey": "semargl", "expose": "svyatovit",
}

## The tags a hit carries: "flare" for a Flare and its element god, the gods of
## the statuses it puts on, the secondary weapon's lore_tag (Hit.mods). Pure.
static func hit_tags(hit: Hit) -> Array:
	var out: Array = []
	if hit.kind == Hit.Kind.FLARE:
		out.append("flare")
	var el := String(hit.mods.get("flare_element", ""))
	if el != "" and el != FlareElement.PURE:
		out.append(el)
	var lt := String(hit.mods.get("lore_tag", ""))
	if lt != "":
		out.append(lt)
	if hit.burn > 0.0:
		out.append(STATUS_GODS.burn)
	if hit.shock > 0 or hit.discharge:
		out.append(STATUS_GODS.shock)
	if hit.cuts > 0:
		out.append(STATUS_GODS.cuts)
	if hit.curse > 0.0:
		out.append(STATUS_GODS.curse)
	if hit.root > 0.0:
		out.append(STATUS_GODS.root)
	for k: Variant in hit.timers:
		if STATUS_GODS.has(String(k)) and float(hit.timers[k]) > 0.0:
			out.append(String(STATUS_GODS[String(k)]))
	return out

## Verdict of a hit on boss row `boss_row`: a Flare always opens (+1, «Вспышка
## раскрывает любого»), else verdict() of its tags.
static func hit_verdict(hit: Hit, boss_row: Dictionary) -> int:
	if hit.kind == Hit.Kind.FLARE:
		return 1
	return verdict(hit_tags(hit), boss_row)

## n_weak of a build holding runes `rune_rows` and a secondary weapon of
## lore_tag `sub_tag` ("" = none) against boss `id` (+1 with the trophy Слово).
static func n_weak(rune_rows: Array, sub_tag: String, id: String, tbl: Dictionary, word: bool = false) -> int:
	var r := row(id, tbl)
	if r.is_empty():
		return 0
	var n := 1 if word else 0
	for rr: Dictionary in rune_rows:
		n += 1 if verdict(rune_tags(rr), r) > 0 else 0
	if sub_tag != "" and verdict([sub_tag], r) > 0:
		n += 1
	return n

## SD-02: T_win = t0 + weak_step_t × min(n_weak, weak_n_max).
static func window_time(n: int, t0: float, tbl: Dictionary) -> float:
	return t0 + float(tbl.get("weak_step_t", 0.5)) * mini(maxi(n, 0), int(tbl.get("weak_n_max", 4)))

## Mean damage multiplier of the window over a long fight: 1 + (m − 1) ×
## T_win / (T_win + cd) (SD-02: ≈ ×1.11 at the cap, not the old passive ×1.3).
static func mean_mult(t_win: float, dmg_mult: float, cd: float) -> float:
	return 1.0 + (dmg_mult - 1.0) * t_win / maxf(t_win + cd, 0.0001)

## Names of the tags that open boss `id`, in its weak_tags order: god names
## (`gods` = gods.json) and remedy names (`remedies` = tuning lore.remedies).
static func opener_names(id: String, tbl: Dictionary, gods: Dictionary, remedies: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	for t: Variant in row(id, tbl).get("weak_tags", []):
		var k := String(t)
		if gods.get(k) is Dictionary:
			out.append(String((gods[k] as Dictionary).get("name", k)))
		elif remedies.get(k) is Dictionary:
			out.append(String((remedies[k] as Dictionary).get("name", k)))
		else:
			out.append(k)
	return out

## The Привал line about boss `id` ("" when it has no row): the tale and what
## opens it in light («Кикимору раскрывают в свете: Дажбог, Перун, полынь, Вспышка»).
static func haven_line(id: String, boss_name: String, tbl: Dictionary, gods: Dictionary = {}, remedies: Dictionary = {}) -> String:
	var r := row(id, tbl)
	if r.is_empty():
		return ""
	var names := opener_names(id, tbl, gods, remedies)
	names.append("Вспышка")
	return "Говорят про %s: %s\n%s раскрывают в свете: %s." % [boss_name, String(r.get("tale", "")),
		String(r.get("accus", boss_name)), ", ".join(names)]
