## Balance model of a run (balance pass 2026-11-29, design/balance/balance-pass-2026-11-29.md).
## Pure static functions over the shipped data tables: no nodes, no autoloads,
## so a gdUnit test and the headless runner (tools/balance/run_sim.gd) call it
## the same way. `T` is a dictionary of parsed tables keyed by file name
## (tuning, runes, rune_rarity, weapons, enemies, bosses, mini_bosses,
## ash, fates, crossroads, gifts, peddler, armor, difficulty, locations, base)
## plus "model" = tools/balance/model_cfg.json (the player-behaviour assumptions:
## blows a second, uptime, hit chance, career depth). Every gameplay number is
## read from the tables; only the behaviour assumptions live in model_cfg.json.
class_name BalanceModel
extends RefCounted

## Value of `v` (a per-level array or a scalar) at rune level `lv` (1..).
static func at_level(v: Variant, lv: int) -> float:
	if v is Array:
		var a: Array = v
		if a.is_empty():
			return 0.0
		return float(a[clampi(lv - 1, 0, a.size() - 1)])
	return float(v)

## A rune number with rarity applied by its key's mode (rune_rarity.json modes):
## scale v*m, bonus 1+(v-1)*m, less 1-(1-v)*m held at less_floor, count v+add.
static func rarity_apply(key: String, v: float, m: float, add: int, rr: Dictionary) -> float:
	match String((rr.get("modes", {}) as Dictionary).get(key, "")):
		"scale":
			return v * m
		"bonus":
			return 1.0 + (v - 1.0) * m
		"less":
			return maxf(1.0 - (1.0 - v) * m, float(rr.get("less_floor", 0.2)))
		"count":
			return v + float(add)
	return v

## Rune `id`'s number `key` for a held entry {lv, rarity} ({} = not held → `none`).
static func rv(T: Dictionary, held: Dictionary, id: String, key: String, none: float) -> float:
	if not held.has(id):
		return none
	var row: Dictionary = (T.runes as Dictionary).get(id, {})
	if not row.has(key):
		return none
	var e: Dictionary = held[id]
	var tier: Dictionary = ((T.rune_rarity as Dictionary).get("tiers", {}) as Dictionary).get(String(e.get("rarity", "simple")), {})
	return rarity_apply(key, at_level(row[key], int(e.get("lv", 1))), float(tier.get("m", 1.0)), int(tier.get("add", 0)), T.rune_rarity)

## The enemy row with its `base` chain merged under it (enemies.json "base").
static func enemy_row(T: Dictionary, id: String) -> Dictionary:
	var tbl: Dictionary = T.enemies
	var row: Dictionary = (tbl.get(id, {}) as Dictionary).duplicate()
	var guard := 0
	while row.has("base") and guard < 4:
		var b: Dictionary = (tbl.get(String(row.base), {}) as Dictionary).duplicate()
		row.erase("base")
		b.merge(row, true)
		row = b
		guard += 1
	return row

## The biggest single hit an enemy row deals (contact, shot, spit, dmg).
static func enemy_hit(row: Dictionary) -> float:
	var best := 0.0
	for k: String in row:
		if (k == "contact" or k == "dmg" or k.ends_with("_dmg")) and (row[k] is float or row[k] is int):
			best = maxf(best, float(row[k]))
	return best

## Mean {hp, embers, hit} of the location `tier` roster (locations.json roster).
static func roster_mean(T: Dictionary, tier: int) -> Dictionary:
	var ids: Array = ((T.locations as Dictionary).get(str(tier), {}) as Dictionary).get("roster", [])
	var hp := 0.0
	var em := 0.0
	var hit := 0.0
	for id: Variant in ids:
		var r := enemy_row(T, String(id))
		hp += float(r.get("hp", 0))
		em += float(r.get("embers", 0))
		hit += enemy_hit(r)
	var n := maxf(1.0, float(ids.size()))
	return { "hp": hp / n, "embers": em / n, "hit": hit / n }

## Location hp/dmg multiplier (Enemy.tier_mult): 1 + (tier-1) × per_tier.
static func tier_mult(tier: int, per_tier: float) -> float:
	return 1.0 + float(maxi(tier, 1) - 1) * per_tier

## Difficulty multiplier `key` of level `lv` (difficulty.json levels).
static func diff(T: Dictionary, lv: String, key: String) -> float:
	return float((((T.difficulty as Dictionary).get("levels", {}) as Dictionary).get(lv, {}) as Dictionary).get(key, 1.0))

## Пепел ranks `v` ({vow id: rank}) multiplier of `key` (Ash.mult_of).
static func ash_mult(T: Dictionary, v: Dictionary, key: String) -> float:
	var m := 1.0
	var vows: Dictionary = (T.ash as Dictionary).get("vows", {})
	for id: String in v:
		var eff: Dictionary = (vows.get(id, {}) as Dictionary).get("effects", {})
		if eff.has(key):
			m *= maxf(0.0, 1.0 + float(eff[key]) * float(v[id]))
	return m

## Пепел points of `v` (Ash.points_of) and its embers bonus 1 + per_point × points.
static func ash_points(T: Dictionary, v: Dictionary) -> int:
	var n := 0
	var vows: Dictionary = (T.ash as Dictionary).get("vows", {})
	for id: String in v:
		n += int((vows.get(id, {}) as Dictionary).get("weight", 1)) * int(v[id])
	return n

## Hero damage a second against one target (`target` "room" or "boss") of
## build `b` = {weapon, q (quality mult), runes {id: {lv, rarity}}, legend,
## mods (combined Перекрёсток/Доля/Гостинец mods)}. Returns the parts too.
static func dps(T: Dictionary, b: Dictionary, target: String = "boss") -> Dictionary:
	var tu: Dictionary = T.tuning
	var mc: Dictionary = T.model
	var R: Dictionary = b.get("runes", {})
	var mods: Dictionary = b.get("mods", {})
	var leg: Dictionary = (T.runes as Dictionary).get(String(b.get("legend", "")), {})
	var boss := target == "boss"
	var hit := float(tu.strike_dmg) * float(((T.weapons as Dictionary).get(String(b.get("weapon", "blade")), {}) as Dictionary).get("dmg", 1.0)) * float(b.get("q", 1.0))
	var aps := float(mc.blows_per_s) * rv(T, R, "stribog_p", "swing", 1.0)
	# statuses on Удар / Рывок from the slot runes and the legend's adds
	var s_st := _slot_status(T, R, "strike")
	var d_st := _slot_status(T, R, "dash")
	var f_st := _slot_status(T, R, "flare")
	for k: String in ((leg.get("adds", {}) as Dictionary).get("strike", {}) as Dictionary):
		s_st[k] = float(s_st.get(k, 0.0)) + float(leg.adds.strike[k])
	for k: String in ((leg.get("adds", {}) as Dictionary).get("dash", {}) as Dictionary):
		d_st[k] = float(d_st.get(k, 0.0)) + float(leg.adds.dash[k])
	var dash_cd := float(tu.dash_cooldown) * rv(T, R, "stribog_d", "dash_cd_mult", 1.0) * rv(T, R, "swift", "cd", 1.0) \
		* float(leg.get("dash_cd_mult", 1.0)) * float(mods.get("dash_cd_mult", 1.0))
	dash_cd = maxf(dash_cd, float(tu.dash_cd_floor))
	var dash_rate := float(mc.dash_use) / (dash_cd + float(tu.dash_gap))
	var charge_m := rv(T, R, "kindling", "charge", 1.0) * float(mods.get("charge_mult", 1.0))
	var flare_rate := aps * float(tu.charge_per_hit) * charge_m / float(tu.charge_ready)
	# uptimes of the debuffs on the target
	var curse_up := 0.0
	if s_st.has("curse"):
		curse_up = 1.0
	elif d_st.has("curse"):
		curse_up = minf(1.0, dash_rate * float(tu.curse_time) * float(d_st.curse))
	if f_st.has("curse"):
		curse_up = maxf(curse_up, minf(1.0, flare_rate * float(tu.curse_time) * float(f_st.curse)))
	var burn_up := 0.0
	if s_st.has("burn"):
		burn_up = 1.0
	if f_st.has("burn"):
		burn_up = maxf(burn_up, minf(1.0, flare_rate * float(tu.burn_time) * float(f_st.burn)))
	var m_all := 1.0 + (float(tu.curse_mult) - 1.0) * curse_up
	var heat := rv(T, R, "kupala_p", "heat", 1.0)
	var m_heat := 1.0 + (heat - 1.0) * burn_up
	# reaper: share of time stunned or rooted
	var cc := float((mc.cc_base as Dictionary)[target])
	if s_st.has("root"):
		var dur := float(tu.root_time) * float(s_st.root) * rv(T, R, "zhiva_p", "root_mult", 1.0) * float(leg.get("root_mult", 1.0))
		if boss:
			dur *= float(tu.boss_root_mult)
		var every := 3.0 if R.has("zhiva_s") and bool((T.runes.zhiva_s as Dictionary).get("finisher_only", false)) and not leg.has("adds") else 1.0
		cc += dur / (dur + maxf(float(tu.root_immune), every / aps))
	cc = minf(cc, 0.9)
	var reaper := rv(T, R, "reaper", "mult", 1.0)
	var on_hit := not s_st.is_empty() or not d_st.is_empty()
	var clean := 1.0 if not on_hit else float(mc.edge_clean_share)
	var edge := rv(T, R, "edge", "mult", 1.0)
	var pact := rv(T, R, "chernobog_s", "dmg", 1.0)
	var lowhp := 1.0 - float(mc.hp_frac_avg)
	var yar := 1.0 + rv(T, R, "yarilo_s", "k", 0.0) * lowhp
	if leg.has("yar_k") and not R.has("yarilo_s"):
		yar = 1.0 + float(leg.yar_k) * lowhp
	var expose := 1.0
	if s_st.has("expose") or d_st.has("expose"):
		expose = 1.0 + (float(tu.expose_back) - 1.0) * float(mc.back_share)
	var s_mult := m_all * m_heat * (1.0 + (reaper - 1.0) * cc) * (1.0 + (edge - 1.0) * clean) * pact * yar * expose
	var parts := {}
	parts["strike"] = hit * aps * s_mult * level_k(T, R, "strike")
	parts["burn"] = float(tu.burn_dps) * burn_up * m_all
	var shock_n := float(s_st.get("shock", 0.0)) * aps + float(d_st.get("shock", 0.0)) * dash_rate
	parts["shock"] = shock_n / float(tu.shock_stacks) * float(tu.shock_dmg) * m_all
	var wet_rate := (aps if s_st.has("wet") else 0.0) + (dash_rate if d_st.has("wet") else 0.0)
	var steam_k := rv(T, R, "kupala_d", "steam_k", 1.0) * float(leg.get("steam_mult", 1.0))
	parts["steam"] = minf(1.0 / float(tu.steam_cd), wet_rate) * burn_up * float(tu.steam_dmg) * steam_k * m_all
	parts["boom"] = aps / maxf(1.0, float((T.runes.khors_s as Dictionary).get("every", 3))) * rv(T, R, "khors_s", "boom", 0.0) \
		* rv(T, R, "khors_s", "boom_k", 0.0) * hit * float(tu.halo_mult) * m_all
	parts["dog"] = (float(tu.dog_dmg) / (float(tu.dog_cd) * rv(T, R, "semargl_p", "dog_cd", 1.0)) if R.has("semargl_s") else 0.0) * m_all
	parts["flare"] = flare_rate * float(tu.flare_dmg) * rv(T, R, "chernobog_f", "power", 1.0) * m_all * level_k(T, R, "flare")
	parts["dash"] = (dash_rate * float(tu.rune_dash_dmg) * rv(T, R, "chernobog_d", "dash_dmg", 1.0) if not d_st.is_empty() else 0.0) * m_all * level_k(T, R, "dash")
	# cuts burst on a wall slam (Enemy._check_slams; bosses take no part)
	var slams := float(mc.wall_slams_per_s)
	var cut_in := float(s_st.get("cuts", 0.0)) * aps + float(d_st.get("cuts", 0.0)) * dash_rate
	parts["cuts"] = 0.0 if boss or slams <= 0.0 else slams * float(tu.cut_burst) * minf(float(tu.cut_max), cut_in / slams) * m_all
	var total := 0.0
	for k: String in parts:
		total += float(parts[k])
	return { "dps": total, "parts": parts }

## Statuses {status: amount} the rune in slot `slot` of the build puts on a hit.
## RunBuild.level_k: tuning rune_level_dmg at the level of the build's rune in
## combat `slot` (1.0 when the slot is empty or the key is absent).
static func level_k(T: Dictionary, R: Dictionary, slot: String) -> float:
	var ks: Array = (T.tuning as Dictionary).get("rune_level_dmg", [])
	if ks.is_empty():
		return 1.0
	for id: String in R:
		if String(((T.runes as Dictionary).get(id, {}) as Dictionary).get("slot", "")) == slot:
			return float(ks[clampi(int((R[id] as Dictionary).get("lv", 1)), 1, ks.size()) - 1])
	return 1.0

static func _slot_status(T: Dictionary, R: Dictionary, slot: String) -> Dictionary:
	var out := {}
	for id: String in R:
		var row: Dictionary = (T.runes as Dictionary).get(id, {})
		if String(row.get("slot", "")) == slot and row.has("status"):
			out[String(row.status)] = rv(T, R, id, "amount", 1.0)
	return out

## Boss weakness multiplier, «Чем светить» (CD-5 / SD-02): the mean of the
## light window over a long fight, 1 + (dmg_mult − 1) × T_win / (T_win + cd),
## T_win = t0 + weak_step_t × min(n_weak, n_max); n_weak = held gods in the
## boss weak_tags (+1 with the trophy Слово). A Flare opens it with no rune
## too, so a bare build still gets the 3 s window. Resists are left out (they
## only touch the resisted hits). Assumes the boss is lit when struck in melee.
static func weak_mult(T: Dictionary, boss_id: String, gods: Array, trophy: bool) -> float:
	var bw: Variant = T.get("boss_weak")
	if not bw is Dictionary:
		bw = BossWeakRules.from_enemies(T.enemies)
	var row: Dictionary = ((bw as Dictionary).get("bosses", {}) as Dictionary).get(boss_id, {})
	if row.is_empty():
		return 1.0
	var n := 1 if trophy else 0
	for g: Variant in gods:
		if String(g) in (row.get("weak_tags", []) as Array):
			n += 1
	var eff: Dictionary = ((T.tuning.get("lore", {}) as Dictionary).get("effects", {}) as Dictionary).get("boss_open", {})
	var t := BossWeakRules.window_time(n, float(eff.get("time", 3.0)), bw)
	return BossWeakRules.mean_mult(t, float(eff.get("dmg_mult", 1.3)), float(eff.get("cd", 8.0)))

## Lair boss max hp at `tier` (Enemy._load_stats order): row hp × tier_mult ×
## difficulty enemy_hp × Пепел enemy_hp × Пепел boss_hp, that product held at
## difficulty.json boss_hp_cap.
static func boss_hp(T: Dictionary, boss_id: String, tier: int, lv: String, vows: Dictionary) -> float:
	var hp := float(((T.bosses as Dictionary).get(boss_id, {}) as Dictionary).get("hp", 0))
	return hp * tier_mult(tier, float(T.tuning.tier_hp)) * cap(T, diff(T, lv, "enemy_hp") * ash_mult(T, vows, "enemy_hp") * ash_mult(T, vows, "boss_hp"), "boss_hp_cap")

## Difficulty.cap_for over the sim's tables (difficulty.json caps, balance pass 3).
static func cap(T: Dictionary, k: float, key: String) -> float:
	return minf(k, maxf(1.0, float((T.difficulty as Dictionary).get(key, INF))))

## Mini-boss max hp of row `id` (its own tier) at difficulty `lv` with Пепел `vows`.
static func mini_hp(T: Dictionary, id: String, lv: String, vows: Dictionary) -> float:
	var r: Dictionary = (T.mini_bosses as Dictionary).get(id, {})
	return float(r.get("hp", 0)) * tier_mult(int(r.get("tier", 1)), float(T.tuning.tier_hp)) * cap(T, diff(T, lv, "enemy_hp") * ash_mult(T, vows, "enemy_hp"), "enemy_hp_cap")

## Seconds to kill `hp` at `dps` with uptime `up` and a damage factor `m`.
static func ttk(hp: float, dps_v: float, up: float, m: float = 1.0) -> float:
	return hp / maxf(dps_v * up * m, 0.001)

## Every embers multiplier of one ordinary kill, stacked as the game stacks them
## (RunDirector._on_enemy_killed): tuning embers_mult × difficulty embers ×
## Пепел (1 + per_point × points) × the combined mods embers_mult (Перекрёсток
## gift, Доля gift and M_fate, Гостинец, Пепел mods). `fate` = Доля card id,
## `cross` = Перекрёсток gift ids held, `gift` = [Гостинец id, level].
static func embers_stack(T: Dictionary, lv: String, vows: Dictionary, fate: String, cross: Array, gift: Array) -> Dictionary:
	var d := float(T.tuning.embers_mult) * diff(T, lv, "embers")
	var ash := 1.0 + float((T.ash as Dictionary).get("embers_per_point", 0.1)) * ash_points(T, vows)
	var mods := 1.0
	var fates: Dictionary = T.fates
	if fate != "":
		var c: Dictionary = (fates.cards as Dictionary).get(fate, {})
		mods *= float(((c.get("gift", {}) as Dictionary).get("mods", {}) as Dictionary).get("embers_mult", 1.0))
		mods *= float(((c.get("flaw", {}) as Dictionary).get("mods", {}) as Dictionary).get("embers_mult", 1.0))
		mods *= minf(1.0 + float(fates.burden_k) * float((c.get("flaw", {}) as Dictionary).get("burden", 0)), float(fates.m_cap))
	for g: Variant in cross:
		var cr: Dictionary = ((T.crossroads as Dictionary).get("curses", {}) as Dictionary).get(String(g), {})
		mods *= float(((cr.get("gift", {}) as Dictionary).get("mods", {}) as Dictionary).get("embers_mult", 1.0))
	if gift.size() == 2:
		var arr: Variant = (((T.gifts as Dictionary).get(String(gift[0]), {}) as Dictionary).get("mods", {}) as Dictionary).get("embers_mult", [])
		if arr is Array and not (arr as Array).is_empty():
			mods *= at_level(arr, int(gift[1]))
	var raw := mods
	var cap: Array = ((T.crossroads as Dictionary).get("mod_caps", {}) as Dictionary).get("embers_mult", [0.0, INF])
	mods = clampf(mods, float(cap[0]), float(cap[1]))
	var total := minf(d * ash * mods, float((T.difficulty as Dictionary).get("embers_cap", INF)))
	return { "diff": d, "ash": ash, "mods_raw": raw, "mods": mods, "raw": d * ash * raw, "total": total }

## Armor full set price {embers, res {id: n}} over every slot and tier
## (ShopRules.armor_price, armor.json).
static func armor_total(T: Dictionary) -> Dictionary:
	var cfg: Dictionary = T.armor
	var em := 0
	var res := {}
	for slot: String in cfg.slots:
		var s: Dictionary = cfg.slots[slot]
		for t in range(1, int(cfg.max_tier) + 1):
			em += roundi(float(cfg.e1) * pow(float(cfg.g), t - 1) * float(cfg.cost_scale))
			var rid := String(s.res1 if t == 1 else s.res)
			res[rid] = int(res.get(rid, 0)) + roundi(float(cfg.r1) * pow(float(cfg.gr), t - 1) * float(cfg.cost_scale))
			var h: Array = cfg.hearts
			if t - 1 < h.size() and int(h[t - 1]) > 0:
				res[String(cfg.hearts_res)] = int(res.get(String(cfg.hearts_res), 0)) + int(h[t - 1])
	return { "embers": em, "res": res }

## Embers and resources one location `tier` gives on average (before banking),
## from `kills` ordinary kills and `chests` chests (LevelGen sample), at the
## kill multiplier `k_mult` and the flat multiplier `f_mult` (difficulty × Пепел,
## the one chests, bosses and Удаль use). Returns {embers, res, cores, parts}.
static func location_income(T: Dictionary, tier: int, kills: float, chests: float, k_mult: float, f_mult: float, boss_killed: bool) -> Dictionary:
	var tu: Dictionary = T.tuning
	var mc: Dictionary = T.model
	var rm := roster_mean(T, tier)
	var p := {}
	p["kills"] = kills * rm.embers * k_mult
	p["chests"] = chests * float(tu.chest_embers) * f_mult
	p["loot"] = float(mc.loot_rooms_per_loc) * float(tu.loot_embers) * f_mult
	var rw: Dictionary = (T.mini_bosses as Dictionary).get("reward", {})
	p["mini"] = float(mc.mini_share) * float(rw.get("mini_embers", 0)) * f_mult
	var udal: Dictionary = tu.udal
	var u := 0.0
	var udal_n := (udal.embers as Array).size() if bool(udal.get("enabled", false)) else 0  # Удаль cut (ТЗ «Что вырезать»)
	for i in udal_n:
		u += float((mc.udal_p as Array)[i]) * float(udal.embers[i])
	p["udal"] = u * float(mc.fights_per_loc) * k_mult
	p["curios"] = float(mc.curio_embers) * f_mult
	var sec: Dictionary = ((T.get("mutators", {}) as Dictionary).get("secrets", {}) as Dictionary)
	p["cursed"] = float(sec.get("cursed_chance", 0.0)) * float(mc.vow_kept) * float(sec.get("bonus_embers", 0)) * f_mult
	p["boss"] = float(tu.lair_embers) * f_mult if boss_killed else 0.0
	var tot := 0.0
	for k: String in p:
		tot += float(p[k])
	var res := kills * float(tu.res_drop) + float(mc.loot_rooms_per_loc) * float(tu.loot_res) + float(mc.mini_share) * float(rw.get("mini_res", 0)) \
		+ chests * float(tu.chest_res) + (float(tu.lair_res) if boss_killed else 0.0)
	return { "embers": tot, "res": res, "cores": float(tu.lair_hearts) if boss_killed else 0.0, "parts": p }

## Share of the run's embers banked: all on a win, death_keep otherwise.
static func banked(run_embers: float, won: bool, keep: float) -> float:
	return run_embers if won else run_embers * keep

## Mod dictionaries combined as CrossroadsRules.combine does (*_mult multiply,
## over_spill replaces, the rest adds); mirrored so the model needs no autoload.
static func combine(list: Array) -> Dictionary:
	var out := {}
	for m: Dictionary in list:
		for k: String in m:
			var v := float(m[k])
			if k == "over_spill" or not out.has(k):
				out[k] = v
			elif k.ends_with("_mult"):
				out[k] = float(out[k]) * v
			else:
				out[k] = float(out[k]) + v
	return out

## Коробейник price of good `id` at location `tier` (PeddlerRules.price):
## round(price × (1 + per_tier × (tier − 1))).
static func peddler_price(tbl: Dictionary, id: String, tier: int) -> int:
	var g: Dictionary = (tbl.get("goods", {}) as Dictionary).get(id, {})
	return roundi(float(g.get("price", 0)) * (1.0 + float(tbl.get("per_tier", 0.25)) * float(maxi(tier, 1) - 1)))

# ---------------- Витки Нави (balance pass 4) ----------------
# design/gdd/navi-legacy.md §4.1-4.2 and design/balance/audit-2026-11-29/
# systems-designer.md D(N). T needs "navi", "navi_legacy", "tuning", "model".

## Enemy threat of виток `n` against виток 0 (pure): hp step × damage step ×
## elite factor (navi elite p(N), elite hp × dmg, normalised to виток 0) ×
## Подмога (law 12: + reinforce.n of a pack) × Восставшие (law 13: share of
## rising kinds × rise hp, less the tree's rise_hp_cut `cut`). Grants of the
## laws (feint stun, dodge opening, break charge) are not credited.
static func navi_threat(T: Dictionary, n: int, cut: float = 0.0) -> Dictionary:
	var nv: Dictionary = T.navi
	var st: Dictionary = nv.step
	var tu: Dictionary = T.tuning
	var m: Dictionary = T.model.navi
	var hp_k := 1.0 + float(st.enemy_hp) * n
	var dmg_k := 1.0 + float(st.enemy_dmg) * n
	var el: Dictionary = nv.elite
	var ex := float(tu.elite_hp) * float(tu.elite_dmg) - 1.0
	var p0 := float(tu.elite_chance)
	var p := minf(float(el.chance_cap), p0 + float(el.chance_per_level) * n + (float(el.chance_from_6) if n >= 6 else 0.0))
	var e_k := (1.0 + p * ex) / (1.0 + p0 * ex)
	var rf: Dictionary = nv.reinforce
	var r_k := 1.0 + (float(rf.n) / float(m.pack) if n >= int(m.reinforce_from) else 0.0)
	var ra: Dictionary = nv.behaviours.rise_again
	var rise := maxf(minf(float(ra.rise_hp), float(ra.get("rise_hp_min", 0.1))), float(ra.rise_hp) - cut)
	var u_k := 1.0 + (float(m.rise_share) * rise if n >= int(ra.from) else 0.0)
	return { "hp": hp_k, "dmg": dmg_k, "elite": e_k, "reinforce": r_k, "rise": u_k,
		"d": hp_k * dmg_k * e_k * r_k * u_k }

## Ranks of the tree a player holds entering виток `n` (pure): every rank
## whose rank_from <= n (the tree is held by витки, navi-legacy §4.4); of an
## `excl` pair only the node listed first in the table (Вторая нить).
static func tree_ranks(T: Dictionary, n: int) -> Dictionary:
	var out := {}
	var seen := {}
	for nd: Dictionary in T.navi_legacy.nodes:
		seen[String(nd.id)] = true
		var ex := String(nd.get("excl", ""))
		if ex != "" and seen.has(ex):
			out[String(nd.id)] = 0
			continue
		var r := 0
		for lv: Variant in nd.rank_from:
			if int(lv) <= n:
				r += 1
		out[String(nd.id)] = r
	return out

## Hero power of виток `n` against the first win (pure, navi-legacy §4.2):
## P = DMG · L / L_ref · C · A with the shipped node effects; armor tier 3
## (model navi.hp_ref, dr_head, arms), «Крепкая нить» (revive_base).
static func tree_power(T: Dictionary, n: int) -> Dictionary:
	var m: Dictionary = T.model.navi
	var rk := tree_ranks(T, n)
	var fx := {}
	for nd: Dictionary in T.navi_legacy.nodes:
		var r := int(rk.get(String(nd.id), 0))
		for k: String in nd.effects:
			fx[k] = float(fx.get(k, 0.0)) + float(nd.effects[k]) * r
	var arms := float(m.arms)
	var q := 1.0
	var sq := int(fx.get("start_quality", 0.0))
	if sq >= 1:
		q *= float(m.q_two_star)
	if sq >= 2:
		q *= float(m.q_three_star)
	q *= 1.0 + float(m.q_per_quality) * float(fx.get("quality", 0.0))
	var dmg := (1.0 + arms + float(fx.get("hero_dmg", 0.0))) / (1.0 + arms) \
		* (1.0 + float(m.boss_share) * float(fx.get("boss_dmg", 0.0))) \
		* (1.0 + float(m.finisher_share) * float(fx.get("finisher_dmg", 0.0))) * q \
		* (1.0 + float(m.flare_share) * float(fx.get("flare_dmg", 0.0))) \
		* (1.0 + float(m.sub_share) * float(fx.get("sub_dmg", 0.0)))
	var hp := float(m.hp_ref) + float(fx.get("hero_hp", 0.0))
	var heal := float(m.heal_run) * (1.0 + float(fx.get("heal", 0.0))) + float(m.havens) * float(fx.get("haven_heal", 0.0))
	var rv := float(m.revive_base) + float(fx.get("revive_hp", 0.0)) + float(T.navi_legacy.revive_hp_frac) * float(fx.get("revives", 0.0))
	var l_ref := float(m.hp_ref) * (1.0 + float(m.heal_run) + float(m.revive_base)) / (1.0 - float(m.dr_head))
	var l := hp * (1.0 + heal + rv) / ((1.0 - float(m.dr_head)) * (1.0 - float(fx.get("hero_dr", 0.0))))
	var c := 1.0
	var cm: Dictionary = m.choice
	for id: String in cm:
		c *= pow(float(cm[id]), int(rk.get(id, 0)))
	var a_tbl: Array = m.armor4
	var a := 1.0 if n <= 0 else float(a_tbl[mini(n, a_tbl.size()) - 1])
	return { "dmg": dmg, "life": l / l_ref, "choice": c, "armor4": a, "p": dmg * l / l_ref * c * a, "fx": fx }

## r(N) = P(N) / D(N) (pure): how far the tree keeps ahead of виток `n`.
static func navi_ratio(T: Dictionary, n: int) -> float:
	var p := tree_power(T, n)
	var d := navi_threat(T, n, float((p.fx as Dictionary).get("rise_hp_cut", 0.0)))
	return float(p.p) / float(d.d)
