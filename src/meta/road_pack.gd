## «Узелок в дорогу» (ТЗ-ED-01, economy-designer 2026-11-30 r4): the endless
## embers sink after the first win. At the Капище the hero packs one bundle of
## three for the next ordinary run; its price is a share of the embers recent
## runs banked, so it stays worth it at any Пепел and difficulty. The bundle adds
## Legacy effect keys to the run's fx at run start and is spent; a «Нить дня»
## run neither uses nor spends it. Swapping refunds the old bundle in full.
## Save: MetaState.extra.econ = {last_banked: [int, up to window], pack: id,
## paid: embers}. Data: assets/data/base.json road_pack. All functions are
## static and pure over MetaState and the config `cfg` (base.road_pack).
class_name RoadPack
extends RefCounted

## Save key inside MetaState.extra.
const SAVE_KEY: String = "econ"

## The shipped config (base.json road_pack).
static func table() -> Dictionary:
	var r: Variant = Tune.table("base").get("road_pack", {})
	return r if r is Dictionary else {}

## The econ save block, made whole: {last_banked: Array, pack: String, paid: int}.
## An old save without it, or a broken value, gets the defaults.
static func econ(m: MetaState) -> Dictionary:
	var e: Variant = m.extra.get(SAVE_KEY, {})
	var d: Dictionary = e if e is Dictionary else {}
	if not d.get("last_banked") is Array:
		d["last_banked"] = []
	if not d.get("pack") is String:
		d["pack"] = ""
	d["paid"] = int(d.get("paid", 0)) if (d.get("paid") is int or d.get("paid") is float) else 0
	m.extra[SAVE_KEY] = d
	return d

## True after the first win (meta.extra.legacy.clears not empty, the same rule
## as the Родовое древо's needs "win").
static func open(m: MetaState) -> bool:
	var l: Variant = m.extra.get(Legacy.SAVE_KEY, {})
	if not l is Dictionary:
		return false
	var c: Variant = (l as Dictionary).get("clears", {})
	return c is Dictionary and not (c as Dictionary).is_empty()

## Item ids in config order (= submenu order).
static func ids(cfg: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k: String in cfg.get("items", {}):
		out.append(k)
	return out

## The item row of `id`, {} when there is none.
static func item(id: String, cfg: Dictionary) -> Dictionary:
	var it: Variant = (cfg.get("items", {}) as Dictionary).get(id, {})
	return it if it is Dictionary else {}

## Records the embers one ordinary run banked (Game.end_run): keeps the last
## cfg.window values. A «Нить дня» run is not recorded (the caller skips it).
static func note_banked(m: MetaState, embers: int, cfg: Dictionary) -> void:
	var lb: Array = econ(m).last_banked
	lb.append(maxi(0, embers))
	var w := maxi(1, int(cfg.get("window", 5)))
	while lb.size() > w:
		lb.pop_front()

## E5: the mean of the recorded banked embers (0.0 when none).
static func recent(m: MetaState) -> float:
	var lb: Array = econ(m).last_banked
	if lb.is_empty():
		return 0.0
	var s := 0.0
	for v: Variant in lb:
		s += float(v)
	return s / lb.size()

## Price of a bundle now: clamp(round(k × E5), p_min, p_max); p_min with no runs recorded.
static func price_of(e5: float, cfg: Dictionary) -> int:
	return clampi(roundi(float(cfg.get("k", 0.3)) * e5), int(cfg.get("p_min", 150)), int(cfg.get("p_max", 1500)))

## The bundle price for this save.
static func price(m: MetaState, cfg: Dictionary) -> int:
	return price_of(recent(m), cfg)

## The packed bundle id ("" when none).
static func packed(m: MetaState) -> String:
	return String(econ(m).pack)

## What stops packing `id` now: "unknown", "closed" (no win yet), "packed"
## (this one is already packed), "embers" (the bank, plus the refund of a
## packed bundle, is short); "" when it can be packed.
static func block(m: MetaState, id: String, cfg: Dictionary) -> String:
	if item(id, cfg).is_empty():
		return "unknown"
	if not open(m):
		return "closed"
	if packed(m) == id:
		return "packed"
	if m.embers + int(econ(m).paid) < price(m, cfg):
		return "embers"
	return ""

## Packs bundle `id`: a packed other bundle is refunded in full first, then the
## price is paid. False and nothing changed when block() is not "".
static func buy(m: MetaState, id: String, cfg: Dictionary) -> bool:
	if block(m, id, cfg) != "":
		return false
	refund(m)
	var p := price(m, cfg)
	if not ShopRules.pay(m, { "embers": p }):
		return false
	var e := econ(m)
	e.pack = id
	e.paid = p
	return true

## Unpacks the bundle before a run: the paid embers come back in full. Returns
## the embers returned (0 when nothing was packed).
static func refund(m: MetaState) -> int:
	var e := econ(m)
	if String(e.pack) == "":
		return 0
	var back := int(e.paid)
	m.embers += back
	e.pack = ""
	e.paid = 0
	return back

## Run start (§5): adds the packed bundle's fx to `fx` (summed with the tree
## and armor, capped by the item's fx_cap) and spends the bundle. A day's run
## (`daily` true) leaves both untouched. Returns the new fx (a copy).
static func apply(m: MetaState, fx: Dictionary, cfg: Dictionary, daily: bool) -> Dictionary:
	var out := fx.duplicate()
	if daily:
		return out
	var id := packed(m)
	var it := item(id, cfg)
	if it.is_empty():
		return out
	var add: Dictionary = it.get("fx", {})
	var cap: Dictionary = it.get("fx_cap", {})
	for k: String in add:
		var v := float(out.get(k, 0.0)) + float(add[k])
		if cap.has(k):
			v = minf(v, maxf(float(out.get(k, 0.0)), float(cap[k])))
		out[k] = v
	var e := econ(m)
	e.pack = ""
	e.paid = 0
	return out

## The Капище row of the bundle (before the Подношение): {text, sub, enabled, note}.
static func kapishe_row(m: MetaState, cfg: Dictionary) -> Dictionary:
	var p := price(m, cfg)
	var id := packed(m)
	var sub := Loc.f("на один забег · угли %d", [p])
	if id != "":
		sub = Loc.f("в котомке: %s · заменить — угли вернутся", [String(item(id, cfg).get("name", id))])
	return { "text": String(cfg.get("name", "Узелок в дорогу")), "sub": sub, "enabled": true, "note": "" }

## The submenu rows, one per item: {text, sub, enabled, note, taken}.
static func rows(m: MetaState, cfg: Dictionary) -> Array:
	var out: Array = []
	var p := price(m, cfg)
	for id: String in ids(cfg):
		var it := item(id, cfg)
		var b := block(m, id, cfg)
		var text := Loc.f("%s: %s", [String(it.get("name", id)), String(it.get("text", ""))])
		if b == "packed":
			out.append({ "text": text, "sub": Loc.f("в котомке · выбрать — вынуть, угли %d вернутся", [int(econ(m).paid)]), "enabled": true, "note": "", "taken": true })
		else:
			var cost := { "embers": maxi(0, p - int(econ(m).paid)) }
			out.append({ "text": text, "sub": Loc.f("на один забег · угли %d", [p]), "enabled": b == "",
				"note": "" if b == "" else "Не хватает: " + ShopRules.have_need_text(m, cost, ShopRules.missing(m, cost)), "taken": false })
	return out
