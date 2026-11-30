## Marks over the base stations (redesign-plan И-8, UX-8): «!» when the NPC has
## a new line, «⟡» when the station sells something the hero can afford now
## (an armor tier, an amulet not yet owned, a Капище level, a paid Пряха thread). Pure on MetaState
## and the data tables, so the base just asks and the Station draws.
class_name StationMarks
extends RefCounted

## True when station `kind` has something affordable now. `base` = base.json,
## `armor_cfg` = armor.json. Talk, trade, prophet and the gate never do.
static func affordable(kind: String, meta: MetaState, base: Dictionary, armor_cfg: Dictionary) -> bool:
	if meta == null:
		return false
	match kind:
		"armor":
			for slot: String in (armor_cfg.get("slots", {}) as Dictionary):
				if ShopRules.armor_block(meta, slot, armor_cfg) == "":
					return true
		"amulet":
			for id: String in (base.get("amulets", {}) as Dictionary):
				if not meta.lanterns.has(id) and ShopRules.can_pay(meta, ShopRules.amulet_price(id, base)):
					return true
		"kapishe":
			for id: String in (base.get("kapishe", {}) as Dictionary):
				if id.begins_with("_") or not (base.kapishe[id] is Dictionary) or not (base.kapishe[id] as Dictionary).has("prices"):
					continue
				var p := ShopRules.up_price(meta, id, base)
				if p >= 0 and meta.embers >= p:
					return true
		"threads", "dolya":  # paid Нити Доли (dolya-late-threads.md §3.6); «dolya» = Кудель + Нити
			return DolyaThreads.any_affordable(meta, DolyaThreads.table())
	return false

## The marks to draw, in order: "news" («!») then "afford" («⟡»). Pure.
static func marks(news: bool, afford: bool) -> Array[String]:
	var out: Array[String] = []
	if news:
		out.append("news")
	if afford:
		out.append("afford")
	return out
