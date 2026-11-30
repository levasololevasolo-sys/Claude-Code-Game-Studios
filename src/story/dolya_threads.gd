## Paid threads of the Пряха for the late resources (design/gdd/dolya-late-threads.md):
## six short scenes, three of Калинов мост and three of Кощеево царство, each opened
## by k wins over the place's boss and spun for embers plus cinder or gold.
## Separate from the death threads (dialogue.json thread_lines, story.threads):
## nothing here reads or writes those. Bought ids live in
## meta.story.paid_threads {id: meta.runs at purchase}. All functions are static
## and pure over MetaState and the table `t` (assets/data/dolya_threads.json).
class_name DolyaThreads
extends RefCounted

## The data table (Tune.table("dolya_threads")).
static func table() -> Dictionary:
	return Tune.table("dolya_threads")

## Every thread row of `t`, in table order.
static func threads(t: Dictionary) -> Array:
	var out: Array = []
	for th: Variant in t.get("threads", []):
		if th is Dictionary:
			out.append(th)
	return out

## The thread row with id `id`, {} when there is none.
static func find(id: String, t: Dictionary) -> Dictionary:
	for th: Dictionary in threads(t):
		if String(th.get("id", "")) == id:
			return th
	return {}

## The place row of thread `th` ({} for an unknown place).
static func place(th: Dictionary, t: Dictionary) -> Dictionary:
	var p: Variant = (t.get("places", {}) as Dictionary).get(String(th.get("place", "")), {})
	return p if p is Dictionary else {}

## Price of `th` in the ShopRules shape {embers, res}, scaled by cost_scale (roundi).
static func price(th: Dictionary, t: Dictionary) -> Dictionary:
	var sc := float(t.get("cost_scale", 1.0))
	var p: Dictionary = th.get("price", {})
	var res := {}
	var pr: Dictionary = p.get("res", {})
	for k: String in pr:
		res[k] = roundi(float(pr[k]) * sc)
	return { "embers": roundi(float(p.get("embers", 0)) * sc), "res": res }

## Wins over the boss of the thread's place (0 for an unknown place or boss).
static func kills(m: MetaState, th: Dictionary, t: Dictionary) -> int:
	var boss := String(place(th, t).get("boss", ""))
	return int(m.bosses.get(boss, 0)) if boss != "" else 0

## True when the thread's place boss is beaten at least th.kills times.
static func is_open(m: MetaState, th: Dictionary, t: Dictionary) -> bool:
	return not place(th, t).is_empty() and kills(m, th, t) >= int(th.get("kills", 1))

## True when thread `id` is bought.
static func bought(m: MetaState, id: String) -> bool:
	var pt: Variant = m.story.get("paid_threads", {})
	return pt is Dictionary and (pt as Dictionary).has(id)

## True when the thread's row shows: its place has no show_after_place, or the
## hero has entered that place (story.places). An unknown place never shows.
static func visible(m: MetaState, th: Dictionary, t: Dictionary) -> bool:
	var p := place(th, t)
	if p.is_empty():
		return false
	var after := String(p.get("show_after_place", ""))
	return after == "" or (m.story.get("places", {}) as Dictionary).has(after)

## True when the Пряха has the «Нити» menu: the table has threads and
## bosses[menu_needs.boss] >= menu_needs.kills (default gorynych, 1).
static func menu_open(m: MetaState, t: Dictionary) -> bool:
	if threads(t).is_empty():
		return false
	var mn: Dictionary = t.get("menu_needs", {})
	return int(m.bosses.get(String(mn.get("boss", "gorynych")), 0)) >= int(mn.get("kills", 1))

## "bought", "open" or "locked".
static func state(m: MetaState, th: Dictionary, t: Dictionary) -> String:
	if bought(m, String(th.get("id", ""))):
		return "bought"
	return "open" if is_open(m, th, t) else "locked"

## The scene lines: the first variant whose flags_all are all set in story.flags, else lines.
static func lines_of(m: MetaState, th: Dictionary) -> Array:
	var flags: Dictionary = m.story.get("flags", {})
	for v: Variant in th.get("variants", []):
		if not v is Dictionary:
			continue
		var ok := true
		for f: Variant in (v as Dictionary).get("flags_all", []):
			if not bool(flags.get(String(f), false)):
				ok = false
				break
		if ok:
			return (v as Dictionary).get("lines", [])
	return th.get("lines", [])

## Buys thread `id`: false when it does not exist, is not open, is bought or the
## bank is short (nothing is taken then); else pays, writes
## paid_threads[id] = m.runs and story.flags[id] = true and returns true.
## Never touches story.threads / threads_k / said / fresh / pending.
static func buy(m: MetaState, id: String, t: Dictionary) -> bool:
	var th := find(id, t)
	if th.is_empty() or bought(m, id) or not is_open(m, th, t):
		return false
	if not ShopRules.pay(m, price(th, t)):
		return false
	var pt: Variant = m.story.get("paid_threads", {})
	var d: Dictionary = pt if pt is Dictionary else {}
	d[id] = m.runs
	m.story["paid_threads"] = d
	var flags: Dictionary = m.story.get("flags", {})
	flags[id] = true
	m.story["flags"] = flags
	return true

## True when a visible, open, unbought thread is affordable now («⟡» over the Пряха).
static func any_affordable(m: MetaState, t: Dictionary) -> bool:
	if not menu_open(m, t):
		return false
	for th: Dictionary in threads(t):
		if visible(m, th, t) and state(m, th, t) == "open" and ShopRules.can_pay(m, price(th, t)):
			return true
	return false

## The visible threads, in table order (the menu rows and codex entries follow it).
static func shown(m: MetaState, t: Dictionary) -> Array:
	return threads(t).filter(func(th: Dictionary) -> bool: return visible(m, th, t))

## The «Нити» menu rows (§3.7): {text, sub, enabled, price, note}, one per visible thread.
static func rows(m: MetaState, t: Dictionary) -> Array:
	var out: Array = []
	for th: Dictionary in shown(m, t):
		var p := place(th, t)
		var pname := String(p.get("name", ""))
		var title := String(th.get("title", ""))
		match state(m, th, t):
			"bought":
				out.append({ "text": "Нить «%s»" % title, "sub": "%s · спрядена · выбрать — послушать снова" % pname,
					"enabled": true, "price": [], "note": "" })
			"open":
				var pr := price(th, t)
				var ok := ShopRules.can_pay(m, pr)
				out.append({ "text": "Нить «%s»" % title, "sub": "%s · Пряха спрядёт за дар" % pname, "enabled": ok,
					"price": ShopRules.price_parts(m, pr),
					"note": "" if ok else "Не хватает: " + ShopRules.have_need_text(m, pr, ShopRules.missing(m, pr)) })
			_:
				out.append({ "text": "???", "sub": "%s · %s" % [pname, String(p.get("lock", "%d / %d")) % [kills(m, th, t), int(th.get("kills", 1))]],
					"enabled": false, "price": [], "note": "Нить ещё не пришла" })
	return out

## Codex entries (§3.9) for the end of the «Нити» tab: one per visible thread,
## {title "Пряжа: <title>", known = bought, text = the scene lines}.
static func codex_entries(m: MetaState, t: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for th: Dictionary in shown(m, t):
		var parts: PackedStringArray = []
		for l: Dictionary in lines_of(m, th):
			var ru := String(l.get("ru", ""))
			parts.append(("— " + ru) if String(l.get("who", "")) == "hero" else ru)
		var text := "\n\n".join(parts) + "\n\n%s · за дар Пряхе" % String(place(th, t).get("name", ""))
		out.append({ "title": "Пряжа: %s" % String(th.get("title", "")), "known": bought(m, String(th.get("id", ""))), "text": text })
	return out
