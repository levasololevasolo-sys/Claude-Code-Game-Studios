## «Кудель Пряхи» (ТЗ-LO-01, live-ops-designer 2026-11-30 r4; data and notes:
## assets/data/kudel.json, design/gdd/kudel.md): a list of tasks with rewards,
## kept at the Пряха. Every task is counted from counters the save already
## keeps (bosses, hosts, витки won, lore, duos, armor, days) plus one new one:
## the best Пепел won with each weapon body. Tasks done are marked by
## evaluate() after every run; the reward waits until the hero takes it at the
## Пряха (claim). Save: MetaState.extra.kudel = {done: {id: true}, claimed:
## {id: true}, ash_body: {body: int}, rushnik: [ids]}. All functions are static
## and pure over MetaState and the table `t`, except that fern rewards consult
## Legacy (tree full -> embers).
class_name KudelRules
extends RefCounted

## Save key inside MetaState.extra.
const SAVE_KEY: String = "kudel"

## The kinds evaluate() understands; a task of another kind is never done.
const KINDS: Array[String] = ["boss_beaten", "host_beaten", "navi_win", "ash_win_body",
	"lore_full", "duo_seen", "armor_tier", "daily_days"]

## The shipped table (assets/data/kudel.json).
static func table() -> Dictionary:
	return Tune.table("kudel")

## The kudel save block made whole (an old save or a broken value gets defaults).
static func state(m: MetaState) -> Dictionary:
	var v: Variant = m.extra.get(SAVE_KEY, {})
	var d: Dictionary = v if v is Dictionary else {}
	for k: String in ["done", "claimed", "ash_body"]:
		if not d.get(k) is Dictionary:
			d[k] = {}
	if not d.get("rushnik") is Array:
		d["rushnik"] = []
	m.extra[SAVE_KEY] = d
	return d

## Every task row, in table order.
static func tasks(t: Dictionary) -> Array:
	return (t.get("list", []) as Array).filter(func(x: Variant) -> bool: return x is Dictionary)

## The task row of `id`, {} when there is none.
static func task(id: String, t: Dictionary) -> Dictionary:
	for x: Dictionary in tasks(t):
		if String(x.get("id", "")) == id:
			return x
	return {}

## True when group `g` is open: from_runs <= runs, plus open.wins <= wins and,
## with open.ash_cap, a Пепел cap above 0.
static func group_open(m: MetaState, g: String, t: Dictionary) -> bool:
	var row: Variant = (t.get("groups", {}) as Dictionary).get(g, {})
	if not row is Dictionary:
		return false
	var gr: Dictionary = row
	if m.runs < int(gr.get("from_runs", 0)):
		return false
	var op: Dictionary = gr.get("open", {})
	if m.wins < int(op.get("wins", 0)):
		return false
	if bool(op.get("ash_cap", false)) and Ash.cap(m.wins, Tune.table("ash"), m.bosses_beaten()) <= 0:
		return false
	return true

## Wins on any виток >= n (story.navi_wins keys).
static func navi_wins_from(m: MetaState, n: int) -> int:
	var w: Variant = m.story.get("navi_wins", {})
	var s := 0
	if w is Dictionary:
		for k: Variant in w:
			if int(String(k)) >= n:
				s += int((w as Dictionary)[k])
	return s

## Progress of task `x`: [have, need] (have is capped at need).
static func progress(m: MetaState, x: Dictionary) -> Array[int]:
	var a: Dictionary = x.get("args", {})
	var have := 0
	var need := 1
	match String(x.get("kind", "")):
		"boss_beaten":
			need = int(a.get("n", 1))
			have = int(m.bosses.get(String(a.get("boss", "")), 0))
		"host_beaten":
			have = 1 if String(a.get("host", "")) in m.hosts else 0
		"navi_win":
			have = 1 if navi_wins_from(m, int(a.get("n", 1))) > 0 else 0
		"ash_win_body":
			need = int(a.get("ash", 1))
			have = int((state(m).ash_body as Dictionary).get(String(a.get("body", "")), 0))
		"lore_full":
			need = int(a.get("n", 1))
			for k: Variant in m.lore_level:
				if int(m.lore_level[k]) >= 3:
					have += 1
		"duo_seen":
			need = int(a.get("n", 1))
			var ds: Variant = m.story.get("duos_seen", {})
			have = (ds as Dictionary).size() if ds is Dictionary else 0
		"armor_tier":
			need = int(a.get("tier", 1))
			have = need
			for slot: Variant in m.armor:
				have = mini(have, int(m.armor[slot]))
		"daily_days":
			need = int(a.get("n", 1))
			var dd: Variant = m.extra.get(DailyRules.EXTRA_KEY, {})
			have = (dd as Dictionary).size() if dd is Dictionary else ((dd as Array).size() if dd is Array else 0)
		_:
			need = 1
			have = 0
	return [mini(have, need), need]

## True when task `x` is met now.
static func met(m: MetaState, x: Dictionary) -> bool:
	var p := progress(m, x)
	return String(x.get("kind", "")) in KINDS and p[0] >= p[1]

## Marks newly met tasks of open groups as done (after every run, on entering the base). A
## «Нить дня» run (`daily`) counts only daily_days (rule 9). Returns the ids
## newly done, in table order. Tasks are never taken back.
static func evaluate(m: MetaState, t: Dictionary, daily: bool = false) -> Array[String]:
	var s := state(m)
	var out: Array[String] = []
	for x: Dictionary in tasks(t):
		var id := String(x.get("id", ""))
		if id == "" or (s.done as Dictionary).has(id):
			continue
		if daily and String(x.get("kind", "")) != "daily_days":
			continue
		# A closed group's task waits: it is counted when the group opens
		# (so «!» never points at a reward the list does not show).
		if not group_open(m, String(x.get("group", "")), t):
			continue
		if met(m, x):
			s.done[id] = true
			out.append(id)
	return out

## A win with Пепел `ash` and main weapon body `body`: ash_body[body] keeps
## the best (Пепел 0 or an unknown body changes nothing).
static func note_win(m: MetaState, body: String, ash: int) -> void:
	if body == "" or ash <= 0:
		return
	var ab: Dictionary = state(m).ash_body
	ab[body] = maxi(int(ab.get(body, 0)), ash)

## The body of weapon `id` (weapons.json body; "" when unknown).
static func body_of(id: String) -> String:
	var row: Variant = Tune.table("weapons").get(id, {})
	return String((row as Dictionary).get("body", "")) if row is Dictionary else ""

## True when task `id` is done and its reward not yet taken.
static func claimable(m: MetaState, id: String) -> bool:
	var s := state(m)
	return (s.done as Dictionary).has(id) and not (s.claimed as Dictionary).has(id)

## How many rewards wait at the Пряха («!» over her).
static func pending(m: MetaState, t: Dictionary) -> int:
	var n := 0
	for x: Dictionary in tasks(t):
		if claimable(m, String(x.get("id", ""))):
			n += 1
	return n

## The rows shown now, in order: per open group (table order of groups), the
## done-and-unclaimed tasks, then up to visible_ahead undone ones (the Пепел
## group puts `body_first`'s steps first). Claimed tasks are not listed.
static func shown(m: MetaState, t: Dictionary, body_first: String = "") -> Array:
	var out: Array = []
	var s := state(m)
	var ahead := int(t.get("visible_ahead", 3))
	for g: String in (t.get("groups", {}) as Dictionary):
		if not group_open(m, g, t):
			continue
		var undone: Array = []
		for x: Dictionary in tasks(t):
			if String(x.get("group", "")) != g:
				continue
			var id := String(x.get("id", ""))
			if (s.claimed as Dictionary).has(id):
				continue
			if (s.done as Dictionary).has(id):
				out.append(x)
			else:
				undone.append(x)
		if body_first != "":
			var mine := undone.filter(func(x: Dictionary) -> bool: return String((x.get("args", {}) as Dictionary).get("body", "")) == body_first)
			var rest := undone.filter(func(x: Dictionary) -> bool: return not mine.has(x))
			undone = mine + rest
		out.append_array(undone.slice(0, ahead))
	return out

## Takes the reward of task `id` (rule 4): claimed is written first, then the
## currency. Returns what was given {type, n, id, text} ({} when nothing is
## claimable). A fern reward with the tree full is paid as overflow embers.
static func claim(m: MetaState, id: String, t: Dictionary) -> Dictionary:
	if not claimable(m, id):
		return {}
	var x := task(id, t)
	var s := state(m)
	s.claimed[id] = true
	var r: Dictionary = (x.get("reward", {}) as Dictionary).duplicate()
	var n := int(r.get("n", 0))
	match String(r.get("type", "")):
		"embers":
			m.embers += n
		"fern":
			var lt := Legacy.table()
			if Legacy.full(m, lt):
				var e := n * int((lt.get("embers", {}) as Dictionary).get("overflow_embers", 0))
				m.embers += e
				r = { "type": "embers", "n": e, "from": "fern" }
			else:
				var ls := Legacy.state(m, lt)
				ls["fern"] = int(ls.get("fern", 0)) + n
		"res":
			var k := String(r.get("id", ""))
			m.res[k] = int(m.res.get(k, 0)) + n
		"rushnik":
			var rid := String(r.get("id", ""))
			if not (s.rushnik as Array).has(rid):
				(s.rushnik as Array).append(rid)
		"line":
			r["text"] = String(((t.get("lines", {}) as Dictionary).get(String(r.get("id", "")), {}) as Dictionary).get("ru", ""))
	return r

## Text of a reward for a row: «угли 80», «Жар-цвет 2», «калёный камень 30»,
## «узор рушника: Ягина изба», «слово Пряхи».
static func reward_text(r: Dictionary, t: Dictionary) -> String:
	var n := int(r.get("n", 0))
	match String(r.get("type", "")):
		"embers":
			return Loc.f("угли %d", [n])
		"fern":
			return Loc.f("Жар-цвет %d", [n])
		"res":
			return Loc.f("%s %d", [RunDirector.res_name(String(r.get("id", ""))), n])
		"rushnik":
			return Loc.f("узор рушника: %s", [String(rushnik_row(String(r.get("id", "")), t).get("name", ""))])
		"line":
			return "слово Пряхи"
	return ""

## The rushnik pattern row of `id`, {} when there is none.
static func rushnik_row(id: String, t: Dictionary) -> Dictionary:
	for p: Variant in t.get("rushnik", []):
		if p is Dictionary and String((p as Dictionary).get("id", "")) == id:
			return p
	return {}

## The colours of pattern `id` (its `colors`: the ground, then the motif
## colours). [] for an unknown pattern.
static func rushnik_colors(id: String, t: Dictionary) -> Array[Color]:
	var out: Array[Color] = []
	for c: Variant in rushnik_row(id, t).get("colors", []):
		out.append(Color(String(c)))
	return out

## The pattern the run towel wears: the last one taken ("" when none).
static func towel_pattern(m: MetaState) -> String:
	var r: Array = state(m).rushnik
	return String(r.back()) if not r.is_empty() else ""

## The undone shown task closest to done (largest have / need, at least one
## step made, ties by table order); {} when none.
static func nearest(m: MetaState, t: Dictionary, body_first: String = "") -> Dictionary:
	var best: Dictionary = {}
	var bf := 0.0
	for x: Dictionary in shown(m, t, body_first):
		if (state(m).done as Dictionary).has(String(x.get("id", ""))):
			continue
		var p := progress(m, x)
		var f := float(p[0]) / maxf(1.0, float(p[1]))
		if f > bf:
			bf = f
			best = x
	return best

## The run summary line: «Кудель: <name> — have / need» ("" when none).
static func summary_line(m: MetaState, t: Dictionary, body_first: String = "") -> String:
	var x := nearest(m, t, body_first)
	if x.is_empty():
		return ""
	var p := progress(m, x)
	return Loc.f("Кудель: %s — %d / %d", [String(x.get("name", "")), p[0], p[1]])

## The «Кудель» menu rows: {text, sub, enabled, note, taken}, one per shown task.
static func rows(m: MetaState, t: Dictionary, body_first: String = "") -> Array:
	var out: Array = []
	var groups: Dictionary = t.get("groups", {})
	for x: Dictionary in shown(m, t, body_first):
		var id := String(x.get("id", ""))
		var g := String(((groups.get(String(x.get("group", "")), {})) as Dictionary).get("name", ""))
		var p := progress(m, x)
		var rw := reward_text(x.get("reward", {}), t)
		if claimable(m, id):
			out.append({ "text": Loc.f("%s — Забрать", [String(x.get("name", id))]), "sub": Loc.f("%s · %s · награда: %s", [g, String(x.get("desc", "")), rw]),
				"enabled": true, "note": "", "taken": true })
		else:
			out.append({ "text": Loc.f("%s   %d / %d", [String(x.get("name", id)), p[0], p[1]]), "sub": Loc.f("%s · %s · награда: %s", [g, String(x.get("desc", "")), rw]),
				"enabled": false, "note": "", "taken": false })
	return out

## Log line on entering the base: «kudel visible=… done=… claimed=…».
static func log_line(m: MetaState, t: Dictionary) -> String:
	var s := state(m)
	return "kudel visible=%d done=%d claimed=%d" % [shown(m, t).size(), (s.done as Dictionary).size(), (s.claimed as Dictionary).size()]
