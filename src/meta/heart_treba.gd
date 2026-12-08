## «Сердечная треба» (ТЗ-ED-03, economy-designer 2026-11-30 r4): the endless
## hearts (cores) sink after the first win. At the Капище the hero lights up to
## max_lit trebas for the next ordinary run; each is one tree rank's worth of
## Legacy fx for that run. The step price grows with every treba already lit
## (b + s × m), so 1/2/3/4 lit cost 1/3/6/10 hearts; putting one out refunds the
## last step. Applied at run start after the Узелок, then spent; a «Нить дня»
## run neither uses nor spends them. Save: MetaState.extra.econ.treba =
## {lit: [ids in lighting order], paid: hearts}. Data: base.json treba. All
## functions are static and pure over MetaState and `cfg` (base.treba).
class_name HeartTreba
extends RefCounted

## The shipped config (base.json treba).
static func table() -> Dictionary:
	var r: Variant = Tune.table("base").get("treba", {})
	return r if r is Dictionary else {}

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

## The resource the trebas are paid in (cfg.res, default cores).
static func res(cfg: Dictionary) -> String:
	return String(cfg.get("res", "cores"))

## The treba save block made whole (§5): {lit: Array[String] without repeats,
## paid: int >= 0}. An old save, or a broken value, gets the defaults; ids not
## in `cfg` are dropped when `cfg` is given.
static func state(m: MetaState, cfg: Dictionary = {}) -> Dictionary:
	var e := RoadPack.econ(m)
	var t: Variant = e.get("treba", {})
	var d: Dictionary = t if t is Dictionary else {}
	var lit: Array = []
	if d.get("lit") is Array:
		var known := cfg.get("items", {}) as Dictionary
		for v: Variant in d.lit:
			var id := String(v) if v is String else ""
			if id != "" and not lit.has(id) and (known.is_empty() or known.has(id)):
				lit.append(id)
	d["lit"] = lit
	var p: Variant = d.get("paid", 0)
	d["paid"] = maxi(0, int(p)) if (p is int or p is float) else 0
	e["treba"] = d
	return d

## After the first win (the Узелок's gate).
static func open(m: MetaState) -> bool:
	return RoadPack.open(m)

## Price of the next treba when `lit_n` are lit: b + s × lit_n; -1 at max_lit.
static func step_price(lit_n: int, cfg: Dictionary) -> int:
	if lit_n >= int(cfg.get("max_lit", 4)):
		return -1
	return int(cfg.get("b", 1)) + int(cfg.get("s", 1)) * lit_n

## Hearts paid for `lit_n` trebas: lit_n × b + s × lit_n × (lit_n − 1) / 2.
static func total_price(lit_n: int, cfg: Dictionary) -> int:
	return lit_n * int(cfg.get("b", 1)) + int(cfg.get("s", 1)) * lit_n * (lit_n - 1) / 2

## What stops lighting `id`: "unknown", "closed" (no win yet), "lit" (already
## lit), "max" (max_lit reached), "cores" (the bank is short); "" when it can be lit.
static func block(m: MetaState, id: String, cfg: Dictionary) -> String:
	if item(id, cfg).is_empty():
		return "unknown"
	if not open(m):
		return "closed"
	var lit: Array = state(m, cfg).lit
	if lit.has(id):
		return "lit"
	var p := step_price(lit.size(), cfg)
	if p < 0:
		return "max"
	if int(m.res.get(res(cfg), 0)) < p:
		return "cores"
	return ""

## Lights treba `id`: pays the step price, adds it to lit. False and nothing
## changed when block() is not "".
static func light(m: MetaState, id: String, cfg: Dictionary) -> bool:
	if block(m, id, cfg) != "":
		return false
	var s := state(m, cfg)
	var p := step_price((s.lit as Array).size(), cfg)
	if not ShopRules.pay(m, { "res": { res(cfg): p } }):
		return false
	(s.lit as Array).append(id)
	s.paid = int(s.paid) + p
	return true

## Puts treba `id` out before the run: refunds min(paid, step of the last lit)
## (all of paid when it was the only one) to the bank. Returns the hearts back
## (0 when `id` was not lit).
static func unlight(m: MetaState, id: String, cfg: Dictionary) -> int:
	var s := state(m, cfg)
	var lit: Array = s.lit
	if not lit.has(id):
		return 0
	var back := int(s.paid) if lit.size() <= 1 else mini(int(s.paid), maxi(0, step_price(lit.size() - 1, cfg)))
	lit.erase(id)
	s.paid = int(s.paid) - back
	var k := res(cfg)
	m.res[k] = int(m.res.get(k, 0)) + back
	return back

## Run start (§2.1 rule 6): adds the fx of every lit treba to `fx` and spends
## them. A day's run (`daily`) or a save before the first win leaves both
## untouched. Returns the new fx (a copy).
static func apply(m: MetaState, fx: Dictionary, cfg: Dictionary, daily: bool) -> Dictionary:
	var out := fx.duplicate()
	if daily or not open(m):
		return out
	var s := state(m, cfg)
	for id: Variant in s.lit:
		var add: Dictionary = item(String(id), cfg).get("fx", {})
		for k: String in add:
			out[k] = float(out.get(k, 0.0)) + float(add[k])
	s.lit = []
	s.paid = 0
	return out

## Names of the lit trebas, in lighting order.
static func lit_names(m: MetaState, cfg: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: Variant in state(m, cfg).lit:
		out.append(String(item(String(id), cfg).get("name", id)))
	return out

## The Капище row (§7): {text, sub, enabled, note}.
static func kapishe_row(m: MetaState, cfg: Dictionary) -> Dictionary:
	var n := (state(m, cfg).lit as Array).size()
	var mx := int(cfg.get("max_lit", 4))
	var sub := ""
	var note := ""
	if n >= mx:
		sub = "горят все · выбрать — погасить, сердца вернутся"
	elif n > 0:
		sub = Loc.f("горит %d из %d · следующая — сердца %d", [n, mx, step_price(n, cfg)])
	else:
		sub = Loc.f("на один забег · первая — сердца %d", [step_price(0, cfg)])
		var cost := { "res": { res(cfg): step_price(0, cfg) } }
		if not ShopRules.can_pay(m, cost):
			note = "Не хватает: " + ShopRules.have_need_text(m, cost, ShopRules.missing(m, cost))
	return { "text": String(cfg.get("name", "Сердечная треба")), "sub": sub + (("   — " + note) if note != "" else ""), "enabled": true, "note": "" }

## The submenu rows, one per item: {text, sub, enabled, note, taken}.
static func rows(m: MetaState, cfg: Dictionary) -> Array:
	var out: Array = []
	var s := state(m, cfg)
	var n := (s.lit as Array).size()
	for id: String in ids(cfg):
		var it := item(id, cfg)
		var text := Loc.f("%s: %s", [String(it.get("name", id)), String(it.get("text", ""))])
		var b := block(m, id, cfg)
		match b:
			"lit":
				var back := int(s.paid) if n <= 1 else mini(int(s.paid), step_price(n - 1, cfg))
				out.append({ "text": text, "sub": Loc.f("горит · выбрать — погасить, сердца %d вернутся", [back]), "enabled": true, "note": "", "taken": true })
			"max":
				out.append({ "text": text, "sub": "на один забег", "enabled": false, "note": "больше треб на забег нельзя", "taken": false })
			_:
				var p := step_price(n, cfg)
				var cost := { "res": { res(cfg): p } }
				var sub := Loc.f("на один забег · сердца %d", [p])
				if (it.get("fx", {}) as Dictionary).has("haven_heal") and cold_haven(m):
					sub += " (при обете «Холодный привал» — без толку)"
				out.append({ "text": text, "sub": sub, "enabled": b == "",
					"note": "" if b == "" else "Не хватает: " + ShopRules.have_need_text(m, cost, ShopRules.missing(m, cost)), "taken": false })
	return out

## True when a picked Пепел vow zeroes the привал heal (ash.json vow with
## effects.haven_heal <= -1, «Холодный привал»): «Тёплое сердце» does nothing then.
static func cold_haven(m: MetaState) -> bool:
	var v: Variant = m.story.get("vows", {})
	if not v is Dictionary:
		return false
	var rows: Dictionary = Tune.table("ash").get("vows", {})
	for id: String in (v as Dictionary):
		if int((v as Dictionary)[id]) <= 0 or not rows.get(id) is Dictionary:
			continue
		if float(((rows[id] as Dictionary).get("effects", {}) as Dictionary).get("haven_heal", 0.0)) <= -1.0:
			return true
	return false
