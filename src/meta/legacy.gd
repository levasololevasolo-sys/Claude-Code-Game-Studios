## Родовое древо (design/gdd/navi-legacy.md): the hero's long meta-progression
## that outpaces the витки of Навь. Nodes are bought with embers and the new
## currency Жар-цвет (fern), each rank opens at a виток reached (Navi.reached).
## The ONE place that turns the tree into numbers: every caller reads its effect
## through add(key) / mult(key) / max_hp() / hurt_mult() / boss_k(), never the
## save. `fx` (effect key -> summed value) is set by the Game autoload from the
## run snapshot (RunState.legacy, taken at run start like armor) or, between
## runs, from the save. An empty tree is identity: fx == {} and every helper
## returns 0, 1.0 or the plain tuning value.
## Save: MetaState.extra["legacy"] = {fern, ranks {id: rank}, off {id: true},
## clears {"N": true}, heir [rune ids]} (kept by MetaState as an unknown field,
## so meta_state.gd itself does not change). Data: assets/data/navi_legacy.json.
class_name Legacy
extends RefCounted

## Save key of the tree inside MetaState.extra.
const SAVE_KEY: String = "legacy"

## Effects in force: effect key -> summed value (Game sets it; tests set it).
static var fx: Dictionary = {}

## The tree table (assets/data/navi_legacy.json).
static func table() -> Dictionary:
	return Tune.table("navi_legacy")

# ---------------- read points (one per effect) ----------------

## Summed value of effect `key` in force (0 when no node gives it).
static func add(key: String) -> float:
	return float(fx.get(key, 0.0))

## 1 + add(key): the multiplier of a "+share" effect.
static func mult(key: String) -> float:
	return 1.0 + add(key)

## True when a switch effect (start_god, start_quality, heirloom) is on.
static func on(key: String) -> bool:
	return add(key) > 0.0

## Highest weapon quality (★★★, Заветное; weapons-and-loot 4.3).
const Q_MAX: int = 3

## Quality of the bought weapon a run starts with: ★ + start_quality, summed over
## «Добрая заготовка» and «Заветный клинок», never above ★★★.
static func start_q() -> int:
	return clampi(1 + roundi(add("start_quality")), 1, Q_MAX)

## The hero's maximum health: tuning player_hp + hero_hp («Сок корня»).
static func max_hp() -> float:
	return Tune.f("player_hp") + add("hero_hp")

## Hero hp after a heal of `pct` x max hp (a berry bush, a curio): the level's
## and the tree's heal factors apply (Difficulty.heal), the result never passes
## max_hp() and never lowers `hp` (balance pass 3: both props used to clamp at
## the bare player_hp, so a hero over 100 hp lost health on touch).
static func heal_pct(hp: float, pct: float) -> float:
	return maxf(hp, minf(max_hp(), hp + Difficulty.heal(max_hp() * pct)))

## Factor on damage taken by the hero: 1 − hero_dr («Дубовая кора»), never below 0.
static func hurt_mult() -> float:
	return maxf(0.0, 1.0 - add("hero_dr"))

## Factor on hero damage against a target: 1 + boss_dmg on a хозяин («На хозяина»).
static func boss_k(is_boss: bool) -> float:
	return mult("boss_dmg") if is_boss else 1.0

## Factor on a main-weapon strike: (1 + hero_dmg) × finisher × boss («Рука рода»,
## «Третий удар», «На хозяина»). Pure over fx.
static func strike_k(finisher: bool, is_boss: bool) -> float:
	return mult("hero_dmg") * (mult("finisher_dmg") if finisher else 1.0) * boss_k(is_boss)

## Charge the amulet holds on entering a location: +flare_charge_start, never
## past `ready` (100) by this bonus; an overcharge already held stays. Pure.
static func location_charge(charge: float, ready: float) -> float:
	var a := add("flare_charge_start")
	if a <= 0.0:
		return charge
	return maxf(charge, minf(charge + a, ready))

## Revive tokens of a run, in the order they are spent (navi-legacy §5 edge 5):
## Капище «Крепкая нить» (`second` tokens, its hp share + revive_hp), then the
## tree's «Вторая нить» (`legacy_n`, revive_hp_frac), then Нить Мокоши (`diff_n`,
## difficulty revive_hp_frac). Each entry {src, frac}. Pure.
static func revive_plan(second: int, second_frac: float, legacy_n: int, legacy_frac: float,
		diff_n: int, diff_frac: float) -> Array:
	var out: Array = []
	for i in maxi(0, second):
		out.append({ "src": "second", "frac": second_frac })
	for i in maxi(0, legacy_n):
		out.append({ "src": "legacy", "frac": legacy_frac })
	for i in maxi(0, diff_n):
		out.append({ "src": "mokosh", "frac": diff_frac })
	return out

# ---------------- save ----------------

## The saved tree of `meta` (created on first use). An old save that already
## won and has no tree gets the first-win gift (navi-legacy §5 edge 2).
static func state(meta: MetaState, t: Dictionary = {}) -> Dictionary:
	var s: Variant = meta.extra.get(SAVE_KEY)
	if not (s is Dictionary):
		var tt := t if not t.is_empty() else table()
		var gift := 0
		var clears := {}
		if meta.wins > 0:
			var e: Dictionary = tt.get("earn", {})
			gift = int(e.get("first_win_gift", 0)) + int((e.get("win", {}) as Dictionary).get("base", 0))
			clears["0"] = true
		s = { "fern": gift, "ranks": {}, "off": {}, "clears": clears, "heir": [] }
		meta.extra[SAVE_KEY] = s
	var d: Dictionary = s
	for k: String in ["ranks", "off", "clears"]:
		if not (d.get(k) is Dictionary):
			d[k] = {}
	if not (d.get("heir") is Array):
		d["heir"] = []
	d["fern"] = maxi(0, int(d.get("fern", 0)))
	return d

## Жар-цвет in the bank of `meta`.
static func fern(meta: MetaState) -> int:
	return int(state(meta).fern)

## Bought rank of node `id` (0 = none).
static func rank(meta: MetaState, id: String) -> int:
	return int((state(meta).ranks as Dictionary).get(id, 0))

## True when node `id` is switched off (it does not act in the next new run).
static func is_off(meta: MetaState, id: String) -> bool:
	return bool((state(meta).off as Dictionary).get(id, false))

# ---------------- nodes ----------------

## Node rows in table order.
static func nodes(t: Dictionary) -> Array:
	return t.get("nodes", [])

## Row of node `id` ({} when unknown).
static func node(id: String, t: Dictionary) -> Dictionary:
	for n: Variant in nodes(t):
		if n is Dictionary and String((n as Dictionary).get("id", "")) == id:
			return n
	return {}

## Nodes of branch `branch`, in table order.
static func branch_nodes(branch: String, t: Dictionary) -> Array:
	return nodes(t).filter(func(n: Variant) -> bool: return n is Dictionary and String((n as Dictionary).get("branch", "")) == branch)

## Highest rank of node row `n`.
static func max_rank(n: Dictionary) -> int:
	return int(n.get("max_rank", (n.get("rank_from", [1]) as Array).size()))

## Виток that opens rank `r` (1-based) of node row `n`.
static func rank_level(n: Dictionary, r: int) -> int:
	var rf: Array = n.get("rank_from", [n.get("from_level", 1)])
	return int(rf[clampi(r - 1, 0, rf.size() - 1)])

## Price {embers, fern} of rank `r` (1-based) of node row `n`, × cost_scale, rounded. Pure.
static func cost(n: Dictionary, r: int, t: Dictionary) -> Dictionary:
	var c: Dictionary = n.get("cost", {})
	var sc := float(t.get("cost_scale", 1.0))
	var e: Array = c.get("embers", [])
	var f: Array = c.get("fern", [])
	var i := r - 1
	return { "embers": roundi(float(e[i]) * sc) if i >= 0 and i < e.size() else 0,
		"fern": roundi(float(f[i]) * sc) if i >= 0 and i < f.size() else 0 }

## Why the next rank of `id` cannot be bought now: "" (it can), "unknown",
## "max", "locked" (its виток is not reached), "excl" (its `excl` node is
## bought: «Вторая нить» or «Память рода», balance pass 4), "fern", "embers".
## Pure over meta.
static func block(meta: MetaState, id: String, t: Dictionary) -> String:
	var n := node(id, t)
	if n.is_empty():
		return "unknown"
	var r := rank(meta, id)
	if r >= max_rank(n):
		return "max"
	if Navi.reached(meta) < rank_level(n, r + 1):
		return "locked"
	if String(n.get("excl", "")) != "" and rank(meta, String(n.excl)) > 0:
		return "excl"
	var c := cost(n, r + 1, t)
	if fern(meta) < int(c.fern):
		return "fern"
	if meta.embers < int(c.embers):
		return "embers"
	return ""

## Buys the next rank of `id` when block() is "": pays embers and fern. True on success.
static func buy(meta: MetaState, id: String, t: Dictionary) -> bool:
	if block(meta, id, t) != "":
		return false
	var s := state(meta, t)
	var r := rank(meta, id)
	var c := cost(node(id, t), r + 1, t)
	meta.embers -= int(c.embers)
	s["fern"] = int(s.fern) - int(c.fern)
	(s.ranks as Dictionary)[id] = r + 1
	return true

## Switches node `id` off or back on (free). Returns true when it is now on.
## A node without a bought rank cannot be switched.
static func toggle(meta: MetaState, id: String) -> bool:
	if rank(meta, id) <= 0:
		return false
	var off: Dictionary = state(meta).off
	if bool(off.get(id, false)):
		off.erase(id)
		return true
	off[id] = true
	return false

## True when every node of the table is at its highest rank.
static func full(meta: MetaState, t: Dictionary) -> bool:
	for n: Variant in nodes(t):
		if n is Dictionary and rank(meta, String((n as Dictionary).id)) < max_rank(n):
			return false
	return not nodes(t).is_empty()

## Effect sums of `meta`'s bought, switched-on nodes: key -> value × rank. Pure.
## `armor_t` (assets/data/armor.json) adds the bought armor's numbers on top
## (armor_effects); {} reads the shipped table, {"slots": {}} leaves armor out.
static func effects(meta: MetaState, t: Dictionary, armor_t: Dictionary = {}) -> Dictionary:
	var out: Dictionary = armor_effects(meta.armor, meta.armor_pick, armor_t if not armor_t.is_empty() else Tune.table("armor"))
	var s: Variant = meta.extra.get(SAVE_KEY)
	if not (s is Dictionary):
		return out
	var ranks: Dictionary = (s as Dictionary).get("ranks", {})
	var off: Dictionary = (s as Dictionary).get("off", {})
	for n: Variant in nodes(t):
		if not (n is Dictionary):
			continue
		var id := String((n as Dictionary).get("id", ""))
		var r := mini(int(ranks.get(id, 0)), max_rank(n))
		if r <= 0 or bool(off.get(id, false)):
			continue
		var e: Dictionary = (n as Dictionary).get("effects", {})
		for k: String in e:
			out[k] = float(out.get(k, 0.0)) + float(e[k]) * r
	return out

## Power of the bought armor (GDD armor-and-hero-progression 4.2-4.3, balance
## pass 3): each slot adds step x n(T) to its effect key `fx` (n = 0 at tier 0,
## 1 at tiers 1-2, 2 at tiers 3-4), plus the numeric tier-2 choice A (`t2a`)
## when that choice is picked. Keys are the tree's own (hero_hp, hero_dr,
## hero_dmg) plus dash_cd and embers_drop, so every read point already sums
## armor and tree. Pure. E.g. torso 4 with «Стёганка» -> {"hero_hp": 60}.
static func armor_effects(armor: Dictionary, picks: Dictionary, cfg: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var slots: Dictionary = cfg.get("slots", {})
	for slot: String in slots:
		var row: Dictionary = slots[slot]
		var tier := clampi(int(armor.get(slot, 0)), 0, int(cfg.get("max_tier", 4)))
		var key := String(row.get("fx", ""))
		if tier <= 0 or key == "":
			continue
		var n := 1 if tier <= 2 else 2
		out[key] = float(out.get(key, 0.0)) + float(row.get("step", 0.0)) * n
		var pick: Dictionary = picks.get(slot, {}) if picks.get(slot) is Dictionary else {}
		if tier >= 2 and String(pick.get("t2", "a")) == "a":
			var t2: Dictionary = row.get("t2a", {})
			for k: String in t2:
				out[k] = float(out.get(k, 0.0)) + float(t2[k])
	return out

# ---------------- earning ----------------

## Жар-цвет and embers of one finished run (navi-legacy §3.3-3.4). `n` = виток
## of the run, `bosses` = хозяева killed, `won` = full win, `ash` = Пепел points,
## `first` = the first win on виток n. Returns {boss, win, first, fern, embers}.
## Difficulty level does not change it. Pure.
static func earn(n: int, bosses: int, won: bool, ash: int, first: bool, t: Dictionary) -> Dictionary:
	var e: Dictionary = t.get("earn", {})
	var b: Dictionary = e.get("boss", {})
	var w: Dictionary = e.get("win", {})
	var out := { "boss": 0, "win": 0, "first": 0, "fern": 0, "embers": 0 }
	if n >= int(e.get("min_level", 1)):
		out.boss = maxi(0, bosses) * (int(b.get("base", 1)) + floori(float(n) / maxf(1.0, float(b.get("per_levels", 5)))))
	if won:
		out.win = int(w.get("base", 2)) + floori(float(n) / maxf(1.0, float(w.get("per_levels", 2)))) \
			+ floori(float(maxi(0, ash)) / maxf(1.0, float(e.get("ash_div", 3))))
		if first:
			if n <= 0:
				out.first = int(e.get("first_win_gift", 0))
			else:
				out.first = int(e.get("first_clear", 0))
				out.embers = roundi(float((t.get("embers", {}) as Dictionary).get("first_clear_per_level", 0)) * n)
	out.fern = int(out.boss) + int(out.win) + int(out.first)
	return out

## Banks one run's earnings into `meta` (Game.end_run). `n` = виток of the run,
## `passives` = the run's Свойство rune ids (kept for «Память рода» on a win).
## Marks the first win on n. Once the tree is full every fern, and the fern
## left in the bank, is banked as overflow_embers embers. Returns the earn() dictionary plus "overflow" (embers).
static func bank_run(meta: MetaState, n: int, bosses: int, won: bool, ash: int, passives: Array, t: Dictionary) -> Dictionary:
	var s := state(meta, t)
	var clears: Dictionary = s.clears
	var first := won and not bool(clears.get(str(n), false))
	var g := earn(n, bosses, won, ash, first, t)
	g["overflow"] = 0
	if won:
		clears[str(n)] = true
		s["heir"] = passives.duplicate()
	meta.embers += int(g.embers)
	if full(meta, t):
		# Balance pass 3: the fern still in the bank when the tree filled is
		# banked too (it was stranded), once, at the same rate.
		var rate := int((t.get("embers", {}) as Dictionary).get("overflow_embers", 0))
		g.overflow = (int(g.fern) + int(s.fern)) * rate
		s["fern"] = 0
		meta.embers += int(g.overflow)
	else:
		s["fern"] = int(s.fern) + int(g.fern)
	return g
