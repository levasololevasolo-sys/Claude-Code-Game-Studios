## Purchases at the base (GDD economy-and-meta §3.4, §3.6; armor-and-hero-
## progression §3.2, §3.5, §4.1): paying from the MetaState bank, Потап's armor
## tiers (in order, even-growth rule), Сова's amulets, Капище Рода's rules.
## Pure logic: tables come in as parsed armor.json / base.json.
## A cost is { "embers": n, "res": { res_id: n } }.
class_name ShopRules
extends RefCounted

# ---------------- bank ----------------

## True when the bank holds the whole cost.
static func can_pay(meta: MetaState, cost: Dictionary) -> bool:
	return missing(meta, cost).is_empty()

## What the bank lacks: { "embers": n, res_id: n } (empty = affordable).
static func missing(meta: MetaState, cost: Dictionary) -> Dictionary:
	var out := {}
	var e := int(cost.get("embers", 0))
	if meta.embers < e:
		out["embers"] = e - meta.embers
	var res: Dictionary = cost.get("res", {})
	for k: String in res:
		var have := int(meta.res.get(k, 0))
		if have < int(res[k]):
			out[k] = int(res[k]) - have
	return out

## Takes the cost from the bank; false (and nothing taken) when it falls short.
static func pay(meta: MetaState, cost: Dictionary) -> bool:
	if not can_pay(meta, cost):
		return false
	meta.embers -= int(cost.get("embers", 0))
	var res: Dictionary = cost.get("res", {})
	for k: String in res:
		meta.res[k] = int(meta.res.get(k, 0)) - int(res[k])
	return true

## "угли 150, железо 12" for a cost.
static func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	if int(cost.get("embers", 0)) > 0:
		parts.append(Loc.f("угли %d", [int(cost.embers)]))
	var res: Dictionary = cost.get("res", {})
	for k: String in res:
		parts.append("%s %d" % [Loc.t(RunDirector.res_name(k)), int(res[k])])
	return ", ".join(parts) if not parts.is_empty() else Loc.t("даром")

## Price tags of `cost` against the bank of `meta` (UX review 2026-11-29: the
## weapon rack did not show what the player can afford): one {text, ok} per
## currency; a short one reads «болотное железо 3/8». Pure.
static func price_parts(meta: MetaState, cost: Dictionary) -> Array:
	var out: Array = []
	var e := int(cost.get("embers", 0))
	if e > 0:
		var ok := meta.embers >= e
		out.append({ "text": Loc.f("угли %d", [e]) if ok else Loc.f("угли %d/%d", [meta.embers, e]), "ok": ok })
	var res: Dictionary = cost.get("res", {})
	for k: String in res:
		var need := int(res[k])
		var have := int(meta.res.get(k, 0))
		var ok := have >= need
		var nm := Loc.t(RunDirector.res_name(k))
		var sn := Loc.t(Base.res_short(k))
		out.append({ "text": ("%s %d" % [nm, need]) if ok else ("%s %d/%d" % [nm, have, need]) + where_hint(k, have), "ok": ok,
			"short": ("%s %d" % [sn, need]) if ok else ("%s %d/%d" % [sn, have, need]) })
	return out

# ---------------- armor (Потап) ----------------

## Price of tier `t` (1..max) of `slot` (armor §4.1). From tier `late.tier`
## a slot with a `late` resource (cinder / gold of locations 4-5, LD-5) pays
## `late.n` of it in place of as much of its own res.
static func armor_price(slot: String, t: int, cfg: Dictionary) -> Dictionary:
	var s: Dictionary = cfg.slots[slot]
	var scale := float(cfg.get("cost_scale", 1.0))
	var res := {}
	var own := roundi(float(cfg.r1) * pow(float(cfg.gr), t - 1) * scale)
	var late: Dictionary = cfg.get("late", {})
	var late_id := String(s.get("late", ""))
	if late_id != "" and not late.is_empty() and t >= int(late.get("tier", 99)):
		var n := mini(int(late.get("n", 0)), own)
		if n > 0:
			res[late_id] = n
			own -= n
	if own > 0:
		res[String(s.res1 if t == 1 else s.res)] = own
	var hearts: Array = cfg.get("hearts", [])
	var h := int(hearts[t - 1]) if t - 1 < hearts.size() else 0
	if h > 0:
		res[String(cfg.get("hearts_res", "cores"))] = h
	return { "embers": roundi(float(cfg.e1) * pow(float(cfg.g), t - 1) * scale), "res": res }

## Why the next tier of `slot` cannot be bought ("" = it can), armor §3.5.
static func armor_block(meta: MetaState, slot: String, cfg: Dictionary) -> String:
	var cur := int(meta.armor.get(slot, 0))
	if cur >= int(cfg.get("max_tier", 4)):
		return "Уже на максимуме"
	var t := cur + 1
	var need := t - int(cfg.get("even_gap", 2))
	for s: String in cfg.slots:
		if int(meta.armor.get(s, 0)) < need:
			return Loc.f("Сначала нужен ярус %d для части «%s»", [need, String(cfg.slots[s].name)])
	var miss := missing(meta, armor_price(slot, t, cfg))
	if not miss.is_empty():
		return Loc.t("Не хватает: ") + have_need_text(meta, armor_price(slot, t, cfg), miss)
	return ""

## "угли: есть 49 из 150, болотное железо: есть 11 из 12" for the lacking
## parts `miss` of `cost` (review r2 D3: a bare shortfall "железо 1" read as
## "I have 1 ore").
static func have_need_text(meta: MetaState, cost: Dictionary, miss: Dictionary) -> String:
	var parts: PackedStringArray = []
	var res: Dictionary = cost.get("res", {})
	for k: String in miss:
		var have := meta.embers if k == "embers" else int(meta.res.get(k, 0))
		var need := int(cost.get("embers", 0)) if k == "embers" else int(res.get(k, 0))
		parts.append(Loc.t("%s: есть %d из %d") % [Loc.t("угли") if k == "embers" else Loc.t(RunDirector.res_name(k)), have, need] + where_hint(k, have))
	return ", ".join(parts)

## « (добывается: Калинов мост)» for a location resource the bank has none of
## (game-design review 2026-11-30: the player must see where cinder / gold come
## from); "" otherwise.
static func where_hint(k: String, have: int) -> String:
	if have > 0 or k == "embers" or k == "cores":
		return ""
	var rows: Dictionary = Tune.table("locations")
	for id: String in rows:
		if rows[id] is Dictionary and String(rows[id].get("res", "")) == k and int(id) >= 4:
			return Loc.t(" (добывается: %s)") % Loc.t(String(rows[id].get("name", "")))
	return ""

## The nearest armor goal for the run summary (review P0-8): "Можно купить у
## Потапа: Шлем, ярус 2" when a tier is affordable now, else the one that
## lacks the least embers: "Цель у Потапа: Шлем, ярус 2. Не хватает: угли: есть 10 из 50". "" when
## all is bought. Pure on `meta` and `cfg`.
static func next_goal(meta: MetaState, cfg: Dictionary) -> String:
	var best := ""
	var best_gap := 1 << 30
	for s: String in cfg.get("slots", {}):
		var t := int(meta.armor.get(s, 0)) + 1
		if t > int(cfg.get("max_tier", 4)):
			continue
		var name := String(cfg.slots[s].name)
		var block := armor_block(meta, s, cfg)
		if block == "":
			return Loc.t("Можно купить у Потапа: %s, ярус %d") % [Loc.t(name), t]
		if not block.begins_with(Loc.t("Не хватает: ")):
			continue
		var miss := missing(meta, armor_price(s, t, cfg))
		var gap := int(miss.get("embers", 0)) * 4 + (miss.size() - (1 if miss.has("embers") else 0)) * 50
		if gap < best_gap:
			best_gap = gap
			best = Loc.t("Цель у Потапа: %s, ярус %d. %s") % [Loc.t(name), t, block]
	return best

## Buys the next tier of `slot`; false when armor_block() says no.
static func buy_armor(meta: MetaState, slot: String, cfg: Dictionary) -> bool:
	if armor_block(meta, slot, cfg) != "":
		return false
	var t := int(meta.armor.get(slot, 0)) + 1
	pay(meta, armor_price(slot, t, cfg))
	meta.armor[slot] = t
	if t == 2 or t == 4:
		var pick: Dictionary = meta.armor_pick.get(slot, {})
		pick["t%d" % t] = String(pick.get("t%d" % t, "a"))
		meta.armor_pick[slot] = pick
	return true

## Dresses `visual` (HeroVisual) in `armor`: every part of a slot shows the
## bought tier + 1 (art bible tiers 1-5; missing pictures fall back to tier 1).
static func dress(visual: Node, armor: Dictionary, cfg: Dictionary) -> void:
	if visual == null or not visual.has_method("set_tier"):
		return
	for slot: String in cfg.get("slots", {}):
		for part: String in cfg.slots[slot].parts:
			visual.call("set_tier", part, int(armor.get(slot, 0)) + 1)

# ---------------- amulets (Сова) ----------------

## Price of amulet `id` from base.json `amulets`.
static func amulet_price(id: String, base: Dictionary) -> Dictionary:
	var row: Dictionary = base.get("amulets", {}).get(id, {})
	var res := {}
	for k: String in row:
		if k != "embers":
			res[k] = int(row[k])
	return { "embers": int(row.get("embers", 0)), "res": res }

## Owned (or free) amulet: wears it. Else buys and wears it. False when unaffordable.
static func take_amulet(meta: MetaState, id: String, base: Dictionary) -> bool:
	if not base.get("amulets", {}).has(id):
		return false
	if not meta.lanterns.has(id):
		if not pay(meta, amulet_price(id, base)):
			return false
		meta.lanterns[id] = true
	meta.lantern = id
	return true

# ---------------- Капище Рода (Чур) ----------------

## Price of the next level of rule `id`, -1 when it is at its top level.
static func up_price(meta: MetaState, id: String, base: Dictionary) -> int:
	var prices: Array = base.kapishe[id].prices
	var lvl := int(meta.up.get(id, 0))
	if lvl >= prices.size():
		return -1
	return roundi(float(prices[lvl]) * float(base.get("up_cost_scale", 1.0)))

## Buys the next level of rule `id`; false at the top or when short of embers.
static func buy_up(meta: MetaState, id: String, base: Dictionary) -> bool:
	var p := up_price(meta, id, base)
	if p < 0 or not pay(meta, { "embers": p }):
		return false
	meta.up[id] = int(meta.up.get(id, 0)) + 1
	return true

# ---------------- embers banked at the end of a run (fix-plan P1-6) ----------------

## Share of the run's embers kept on death or quit: tuning `death_keep`, raised
## by the Капище rule «Крепкая сума» (base.kapishe.purse.keep per level).
static func death_keep(meta: MetaState, base: Dictionary, tune_keep: float) -> float:
	var lvl := int(meta.up.get("purse", 0))
	var keep: Array = (base.get("kapishe", {}) as Dictionary).get("purse", {}).get("keep", [])
	return float(keep[mini(lvl, keep.size()) - 1]) if lvl > 0 and not keep.is_empty() else tune_keep

## Embers the bank receives from a run that ends with `outcome` ("win" and
## "home" keep all, "dead" and "quit" keep `keep`), plus Род's `bonus`. Pure.
static func banked_embers(embers: int, outcome: String, keep: float, bonus: float) -> int:
	var share := 1.0 if outcome in ["win", "home"] else keep
	return roundi(float(embers) * share * (1.0 + bonus))

# ---------------- Подношение Роду (endless sink) ----------------

## What left the bank between a snapshot (`embers0`, `res0`) and `meta` now:
## {embers: n, res: {id: n}}, only positive amounts (a net refund is left out). Pure.
static func spent(embers0: int, res0: Dictionary, meta: MetaState) -> Dictionary:
	var res := {}
	for k: String in res0:
		var d := int(res0[k]) - int(meta.res.get(k, 0))
		if d > 0:
			res[k] = d
	return { "embers": maxi(0, embers0 - meta.embers), "res": res }

## Price of the next offering: embers × grow^n (n = offerings made). Pure.
static func offering_price(n: int, cfg: Dictionary) -> int:
	return roundi(float(cfg.get("embers", 500)) * pow(float(cfg.get("grow", 1.15)), n))

## Bonus to banked embers after `n` offerings, capped. Pure.
static func offering_bonus(n: int, cfg: Dictionary) -> float:
	return minf(float(n) * float(cfg.get("bonus", 0.01)), float(cfg.get("bonus_cap", 0.25)))

## True when `n` offerings already give the full bonus_cap (ТЗ-ED-01: the row
## closes, «Род доволен»; the endless embers sink is RoadPack). Pure.
static func offering_full(n: int, cfg: Dictionary) -> bool:
	return offering_bonus(n + 1, cfg) <= offering_bonus(n, cfg) + 0.000001

## Price of the next offering paid in resource `res` (cfg.alt[res] × grow^n,
## cinder / gold of locations 4-5); 0 when `res` is not accepted. Pure.
static func offering_alt_price(n: int, res: String, cfg: Dictionary) -> int:
	var alt: Dictionary = cfg.get("alt", {})
	if not alt.has(res):
		return 0
	return roundi(float(alt[res]) * pow(float(cfg.get("grow", 1.15)), n))

## Cost of the next offering: in embers, or (`res` != "embers") in cfg.alt[res].
static func offering_cost(meta: MetaState, cfg: Dictionary, res: String = "embers") -> Dictionary:
	var n := int(meta.up.get("offer", 0))
	if res == "embers":
		return { "embers": offering_price(n, cfg) }
	var p := offering_alt_price(n, res, cfg)
	return { "res": { res: p } } if p > 0 else {}

## Makes the next offering, paid in embers or (`res`) in a cfg.alt resource;
## false when short, `res` is not accepted or the bonus is at its cap (offering_full).
static func make_offering(meta: MetaState, cfg: Dictionary, res: String = "embers") -> bool:
	var n := int(meta.up.get("offer", 0))
	if offering_full(n, cfg):
		return false
	var cost := offering_cost(meta, cfg, res)
	if cost.is_empty() or not pay(meta, cost):
		return false
	meta.up["offer"] = n + 1
	return true

# ---------------- weapons (Потап) ----------------

## Price of a weapon row (its `price`: resource ids, optional "embers"). Pure.
static func weapon_price(row: Dictionary) -> Dictionary:
	var p: Dictionary = row.get("price", {})
	var res := {}
	for k: String in p:
		if k != "embers":
			res[k] = int(p[k])
	return { "embers": int(p.get("embers", 0)), "res": res }

## Перековка defaults (late-weapons-prices.md §3.3) when base.json has no `forge`.
const FORGE_DEFAULTS := { "start_q_max": 1, "need_found": 1,
	"req": { "r": {}, "e": { "boss": "gorynych", "n": 1, "name": "Змей Горыныч" },
		"l": { "boss": "koschei", "n": 1, "name": "Кощей Бессмертный" } },
	"sort_w": { "cores": 10, "cinder": 2, "gold": 3 } }

## Forge settings: base.json `forge` over FORGE_DEFAULTS (shallow). Pure.
static func forge_cfg(base: Dictionary) -> Dictionary:
	var out := FORGE_DEFAULTS.duplicate(true)
	var f: Variant = base.get("forge", {})
	if f is Dictionary:
		out.merge((f as Dictionary).duplicate(true), true)
	return out

## Cost of a weapon row's `late_price` in the bank shape {embers, res};
## {} late_price -> {"embers": 0, "res": {}}. Pure.
static func late_price(row: Dictionary) -> Dictionary:
	var p: Dictionary = row.get("late_price", {}) if row.get("late_price") is Dictionary else {}
	var res := {}
	for k: String in p:
		if k != "embers":
			res[k] = int(p[k])
	return { "embers": int(p.get("embers", 0)), "res": res }

## True when the row sits on the Перековка shelf: price empty, late_price
## non-empty, no no_drop (late-weapons-prices.md §3.1). Pure.
static func is_late(row: Dictionary) -> bool:
	if bool(row.get("no_drop", false)) or not (row.get("price", {}) as Dictionary).is_empty():
		return false
	return row.get("late_price") is Dictionary and not (row.late_price as Dictionary).is_empty()

## Why weapon `id` (row) cannot be forged yet: "" = it can be (affordability
## NOT checked here); «Сначала найди в забеге» when story.arms_found[id] <
## need_found; «Сначала одолей: <req.name>» when bosses[req.boss] < req.n.
## Found is checked first. Pure.
static func late_block(meta: MetaState, id: String, row: Dictionary, forge: Dictionary) -> String:
	var found: Dictionary = meta.story.get("arms_found", {}) if meta.story.get("arms_found") is Dictionary else {}
	if int(found.get(id, 0)) < int(forge.get("need_found", 1)):
		return "Сначала найди в забеге"
	var req: Variant = (forge.get("req", {}) as Dictionary).get(String(row.get("rar", "c")), {})
	if req is Dictionary and not (req as Dictionary).is_empty():
		if int(meta.bosses.get(String(req.get("boss", "")), 0)) < int(req.get("n", 1)):
			return "Сначала одолей: " + String(req.get("name", req.get("boss", "")))
	return ""

## Buys weapon `id` (sub = a secondary weapon) and makes it the start weapon;
## an owned one is only taken as the start weapon (a sub taken again is put
## away). Bought kinds also join the drop pool (LootRoller.pool). A Перековка
## row (is_late) is sold for its late_price only with `forge` settings and
## once late_block allows it; it never changes the drop pool. False when
## unaffordable or not for sale.
static func buy_weapon(meta: MetaState, id: String, sub: bool, rows: Dictionary, forge: Dictionary = {}) -> bool:
	var row: Variant = rows.get(id, null)
	if not row is Dictionary:
		return false
	var owned: Dictionary = meta.subs if sub else meta.weapons
	if not bool(owned.get(id, false)):
		var cost := weapon_price(row)
		if not ((cost.res as Dictionary).is_empty() and int(cost.embers) == 0):
			if not pay(meta, cost):
				return false
		elif is_late(row):
			if forge.is_empty() or late_block(meta, id, row, forge) != "":
				return false
			if not pay(meta, late_price(row)):
				return false
		else:
			return false
		owned[id] = true
	if sub:
		meta.sub = "" if meta.sub == id else id
	else:
		meta.weapon = id
	return true

# ---------------- Офеня (barter) ----------------

## Trades `cfg.give` of `from` and `cfg.embers` embers for 1 of `to`; false when
## short or the ids are not traded. `cfg.from` (LD-5 late_trade) limits what
## may be given; without it any of cfg.ids.
static func trade(meta: MetaState, from: String, to: String, cfg: Dictionary) -> bool:
	var ids: Array = cfg.get("ids", [])
	var froms: Array = cfg.get("from", ids)
	if from == to or not from in froms or not to in ids:
		return false
	if not pay(meta, { "embers": int(cfg.get("embers", 60)), "res": { from: int(cfg.get("give", 3)) } }):
		return false
	meta.res[to] = int(meta.res.get(to, 0)) + 1
	return true
