## «Трофей хозяина» and the rest of the mini-boss rewards
## (design/gdd/mini-boss-rewards.md, redesign-plan БС-1). Pure rules on the
## mini_bosses.json table ("reward" block, each row's "trophy"), plus thin
## readers of the run's trophies for the code sites that apply a passive.
## A held trophy is a RunState.trophies entry {id: mini-boss id, zavet: bool}.
class_name TrophyRules
extends RefCounted

# ---------------- pure (tests/unit/run/trophy_rules_test.gd) ----------------

## Надлом fill the location boss starts with: cfg.break_start with the Слово, else 0.
static func break_start(has: bool, cfg: Dictionary) -> float:
	return float(cfg.get("break_start", 0.35)) if has else 0.0

## Phase from which the weakness label shows: 1 with the Слово, else `last`.
static func weak_phase(has: bool, last: int) -> int:
	return 1 if has else last

## С-14 weakness multiplier with the Слово's bonus, held to lo..hi.
static func weak_mult(base: float, bonus: float, lo: float, hi: float) -> float:
	return clampf(base + bonus, lo, hi)

## A copy of boss row `row` with `mods` applied at strength `mult`: each mod is
## a multiplier m of the row's number (a dictionary of numbers: each of them),
## taken as 1 + (m - 1) × mult (the «заветный» trophy doubles it). Keys starting
## with "_" and keys the row lacks are skipped. The input is not changed.
static func apply_boss_mods(row: Dictionary, mods: Dictionary, mult: float) -> Dictionary:
	var out := row.duplicate(true)
	for k: String in mods:
		if k.begins_with("_") or not out.has(k):
			continue
		var m := 1.0 + (float(mods[k]) - 1.0) * mult
		var v: Variant = out[k]
		if v is Dictionary:
			var d: Dictionary = v
			for kk: Variant in d:
				if d[kk] is float or d[kk] is int:
					d[kk] = float(d[kk]) * m
		elif v is float or v is int:
			out[k] = float(v) * m
	return out

## Door rules: never on the save's first run (`runs` finished = 0), never in
## the fork of the Перекрёсток door, once per location.
static func door_allowed(runs: int, fork_has_cross: bool, shown_tiers: Array, tier: int) -> bool:
	return runs > 0 and not fork_has_cross and not tier in shown_tiers

## «Хозяйская доля»: {embers, res}. Embers (mini_embers, + mini_first_bonus on
## the first kill) × embers_mult; res flat.
static func reward(first: bool, cfg: Dictionary, embers_mult: float) -> Dictionary:
	var e := float(cfg.get("mini_embers", 35)) + (float(cfg.get("mini_first_bonus", 25)) if first else 0.0)
	return { "embers": roundi(e * embers_mult), "res": int(cfg.get("mini_res", 6)) }

## Mini-boss id whose trophy targets location boss `boss_id` ("" when none).
static func trophy_for(boss_id: String, table: Dictionary) -> String:
	for id: String in table:
		var r: Variant = table[id]
		if r is Dictionary and (r as Dictionary).has("trophy") and String(r.trophy.get("target", "")) == boss_id:
			return id
	return ""

## True once every Хозяин is sealed (Хозяйский выбор): `n` distinct ids.
static func choice_open(hosts: Array, n: int = 5) -> bool:
	var seen := {}
	for h: Variant in hosts:
		seen[String(h)] = true
	return seen.size() >= n

## The held entry of trophy `id` in `trophies`, {} when not held.
static func held_entry(trophies: Array, id: String) -> Dictionary:
	for t: Variant in trophies:
		if t is Dictionary and String(t.get("id", "")) == id:
			return t
	return {}

## The passive row of kind `pid` from the held trophies (a «заветный» one has
## no passive), {} when none.
static func passive_of(trophies: Array, table: Dictionary, pid: String) -> Dictionary:
	for t: Variant in trophies:
		if not t is Dictionary or bool(t.get("zavet", false)):
			continue
		var r: Dictionary = table.get(String(t.get("id", "")), {})
		var p: Dictionary = (r.get("trophy", {}) as Dictionary).get("passive", {})
		if String(p.get("id", "")) == pid:
			return p
	return {}

# ---------------- drawing ----------------

## The trophy badge on a boss bar: a small inked medallion in the trophy's
## colour at `at` (its centre) and the name to its left, right-aligned.
static func draw_badge(ci: CanvasItem, at: Vector2, name: String, col: Color, icon: String = "") -> void:
	var ink := Color("#0e0a08")
	var art := TrophyPickup.trophy_art(icon)
	if art != null:
		# texture audit 2026-12-08: the painted trophy instead of a coloured disc
		var h := 34.0
		var w := h * art.get_width() / float(art.get_height())
		ci.draw_texture_rect(art, Rect2(at - Vector2(w, h) * 0.5, Vector2(w, h)), false)
	else:
		ci.draw_circle(at, 13.0, ink)
		ci.draw_circle(at, 10.0, col)
		ci.draw_circle(at + Vector2(-3, -3), 3.5, Color(1, 1, 1, 0.55))
		ci.draw_line(at + Vector2(-5, 4), at + Vector2(5, 4), ink, 2.0)
	var font: Font = UiFont.get_font()
	var tp := at + Vector2(-300.0, 5.0)
	ci.draw_string_outline(font, tp, Loc.t(name), HORIZONTAL_ALIGNMENT_RIGHT, 282.0, UiFont.px(18), 4, ink)
	ci.draw_string(font, tp, Loc.t(name), HORIZONTAL_ALIGNMENT_RIGHT, 282.0, UiFont.px(18), col.lightened(0.3))

# ---------------- run readers ----------------

## The trophies of the run `world` plays ([] outside a run).
static func held(world: Node) -> Array:
	if world == null or not is_instance_valid(world):
		return []
	var d: Variant = world.get("director")
	if d == null or not is_instance_valid(d):
		return []
	var run: Variant = (d as Node).get("run")
	return (run as RunState).trophies if run is RunState else []

## The run passive `pid` in force for `world` ({} = none).
static func passive(world: Node, pid: String) -> Dictionary:
	var h := held(world)
	if h.is_empty():
		return {}
	return passive_of(h, Tune.table(MiniBossRules.TABLE), pid)

## Arms location boss `b` (already set up) against the trophy that targets it:
## the Слово (Надлом start, weakness label from phase 1, the trophy on the
## bar) and the boss mods; and the run passive «water» on its bog water.
## Returns the trophy's mini-boss id ("" when none is held for it).
static func arm_boss(b: LairBoss, trophies: Array) -> String:
	var tbl := Tune.table(MiniBossRules.TABLE)
	var cfg: Dictionary = tbl.get("reward", {})
	var w := passive_of(trophies, tbl, "water")
	if not w.is_empty() and b.stats.has("water_slow"):
		b.stats["water_slow"] = float(w.get("slow", b.stats.water_slow))
		b.stats["water_dps"] = float(w.get("dps", b.stats.water_dps))
	var id := trophy_for(b.boss_id, tbl)
	var e := held_entry(trophies, id)
	if id == "" or e.is_empty():
		return ""
	var tr: Dictionary = tbl[id].trophy
	var mult := float(cfg.get("zavet_mult", 2.0)) if bool(e.get("zavet", false)) else 1.0
	b.stats = apply_boss_mods(b.stats, tr.get("boss_mods", {}), mult)
	b.weak_from = weak_phase(true, b.last_phase())
	b.trophy_name = String(tr.get("name", "")) + (" (заветный)" if mult > 1.0 else "")
	b.trophy_colour = Color(String(tr.get("colour", "#ffffff")))
	b.trophy_icon = String(tr.get("icon", ""))
	TrophyPickup.trophy_art(b.trophy_icon)  # loaded here, not first in the bar's _draw
	var bm := b.break_meter()
	if bm:
		bm.fill = maxf(bm.fill, break_start(true, cfg))
	return id
