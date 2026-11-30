## Monte Carlo balance runner (balance pass 2026-11-29). Prints the tables of
## design/balance/balance-pass-2026-11-29.md from the shipped data:
## godot --headless --path . res://tools/balance/run_sim.tscn [-- --json=<path>]
## (a scene, not -s: LevelGen needs the Tune autoload)
## Builds are sampled per location (tools/balance/model_cfg.json), levels are
## the real LevelGen output (kills and chests per location), every number goes
## through BalanceModel (tools/balance/balance_model.gd).
## `-- --route=1,3,2,4,5` adds one route order to the ROUTE table (TZ GD-01 /
## LD-4; repeatable); without it the table runs both orders of the route_swap
## slots, linear first. `--route-only` prints only the levels and that table.
extends Node

const FILES := ["navi", "navi_legacy", "tuning", "runes", "rune_rarity", "weapons", "enemies", "bosses", "mini_bosses", "ash",
	"fates", "crossroads", "gifts", "peddler", "armor", "difficulty", "locations", "base", "mutators", "encounters", "artifacts"]
const SLOTS := ["strike", "dash", "flare", "passive"]

var T := {}
var rng := RandomNumberGenerator.new()
var out := {}

func _ready() -> void:
	for f: String in FILES:
		T[f] = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % f))
	T["model"] = JSON.parse_string(FileAccess.get_file_as_string("res://tools/balance/model_cfg.json"))
	rng.seed = int(T.model.seed)
	var lv := _levels()
	out["levels"] = lv
	var builds := {}
	for t in range(1, 6):
		var arr: Array = []
		for i in int(T.model.samples):
			arr.append(_build(t))
		builds[t] = arr
	_route_table(builds, _routes_arg())
	if OS.get_cmdline_user_args().has("--route-only"):
		_write_json()
		get_tree().quit()
		return
	_dps_table(builds)
	_boss_table(builds)
	_mini_table(builds)
	_uplift(builds[3], 3)
	_damage_table(builds, lv)
	_embers_table()
	_career(lv)
	_peddler(lv)
	_navi_table()
	_write_json()
	get_tree().quit()

## Writes `out` to the --json=<path> file, when one is given.
func _write_json() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--json="):
			var fa := FileAccess.open(a.get_slice("=", 1), FileAccess.WRITE)
			fa.store_string(JSON.stringify(out, "  "))

# ---------------- levels ----------------

func _levels() -> Dictionary:
	var tune: Dictionary = T.tuning
	var res := {}
	for tier in range(1, 6):
		var lib := LevelGen.library(String((T.locations[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(tune), T.artifacts, tier), T.encounters)
		var kills := 0.0
		var chests := 0.0
		var fights := 0.0
		var n := 8
		for s in n:
			var lvd := LevelGen.build(LevelGen.level_seed(9100 + s, tier), tier, lib, t, { "elites_ok": true })
			var rooms := {}
			for p: Dictionary in lvd.packs:
				kills += float(p.size)
				rooms[int(p.room)] = true
			fights += rooms.size()
			chests += (lvd.chests as Array).size()
		res[tier] = { "kills": kills / n, "chests": chests / n, "fights": fights / n }
		print("LEVEL tier %d kills %.1f chests %.1f fight rooms %.1f" % [tier, kills / n, chests / n, fights / n])
	return res

# ---------------- builds ----------------

func _pool(slot: String, gods: Array) -> Array:
	var ids: Array = []
	for id: String in T.runes:
		var r: Variant = T.runes[id]
		if not r is Dictionary or String((r as Dictionary).get("slot", "")) != slot:
			continue
		if not bool((r as Dictionary).get("implemented", true)) or not bool((r as Dictionary).get("offer", true)):
			continue
		var g := String((r as Dictionary).get("god", ""))
		if g == "" and slot != "passive":
			continue
		if g != "" and not g in gods:
			continue
		ids.append(id)
	return ids

func _rarity(t: int) -> String:
	var rr: Dictionary = T.rune_rarity
	var w: Array = (rr.rarity_w as Dictionary).get(str(t), rr.rarity_w["5"])
	var tot := 0.0
	for x: Variant in w:
		tot += float(x)
	var roll := rng.randf() * tot
	for i in w.size():
		roll -= float(w[i])
		if roll <= 0.0:
			return String(rr.order[i])
	return "simple"

func _gods() -> Array:
	var all: Array = []
	for id: String in T.runes:
		var r: Variant = T.runes[id]
		if r is Dictionary and (r as Dictionary).has("god") and String(r.slot) == "strike" and not String(r.god) in all:
			all.append(String(r.god))
	# seeded Fisher-Yates (Array.shuffle uses the global RNG: runs would differ)
	for i in range(all.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = all[i]
		all[i] = all[j]
		all[j] = tmp
	return all.slice(0, int(T.tuning.patrons_n))

func _build(t: int) -> Dictionary:
	var mc: Dictionary = T.model
	var gods := _gods()
	var n := int((mc.runes_at_tier as Array)[t - 1])
	var runes := {}
	var order: Array = ["strike", "dash", "flare"]
	for i in maxi(0, n - 3):
		order.append("passive")
	for i in mini(n, order.size()):
		var pool := _pool(String(order[i]), gods)
		pool = pool.filter(func(x: String) -> bool: return not runes.has(x))
		if pool.is_empty():
			continue
		var id := String(pool[rng.randi_range(0, pool.size() - 1)])
		runes[id] = { "lv": 1, "rarity": _rarity(t) }
	# Balance pass 4: rune raises counted from the rules, not a share. One
	# guaranteed Сурица a location from tuning surica_due_from (its first fork),
	# plus a roll per location for an extra one (model surica_extra_p), each
	# raise on a random held rune below level 3 (levels carry over swaps).
	var raises := _raises(t)
	for i in raises:
		var low: Array = runes.keys().filter(func(x: String) -> bool: return int(runes[x].lv) < 3)
		if low.is_empty():
			break
		var pick := String(low[rng.randi_range(0, low.size() - 1)])
		# The Сурица card shows surica_count runes; a player mostly lifts the Удар rune.
		var strike: Array = low.filter(func(x: String) -> bool: return String((T.runes[x] as Dictionary).get("slot", "")) == "strike")
		if not strike.is_empty() and rng.randf() < float(T.model.get("raise_strike_p", 0.0)):
			pick = String(strike[0])
		else:
			# path to 9 G.5: the bot lifts its Вспышка / Рывок runes, not the passives
			var combat: Array = low.filter(func(x: String) -> bool: return String((T.runes[x] as Dictionary).get("slot", "")) in ["flare", "dash"])
			if not combat.is_empty() and rng.randf() < float(T.model.get("raise_combat_p", 0.0)):
				pick = String(combat[rng.randi_range(0, combat.size() - 1)])
		runes[pick].lv = int(runes[pick].lv) + 1
	var mains: Array = []
	for id: String in T.weapons:
		if T.weapons[id] is Dictionary and (T.weapons[id] as Dictionary).has("dmg"):
			mains.append(id)
	var qs: Array = (mc.q_share as Array)[t - 1]
	var roll := rng.randf()
	var q := 1.0
	if roll < float(qs[1]):
		q = float(T.tuning.q_mult3)
	elif roll < float(qs[0]) + float(qs[1]):
		q = float(T.tuning.q_mult2)
	var legend := ""
	if rng.randf() < float((mc.legend_p as Array)[t - 1]):
		var opts: Array = []
		for g: String in gods:
			if T.runes.has(g + "_leg"):
				opts.append(g + "_leg")
		if not opts.is_empty():
			legend = String(opts[rng.randi_range(0, opts.size() - 1)])
	var wpn := String(mains[rng.randi_range(0, mains.size() - 1)])
	# path to 9 G.1: a run starts with the Дрын (MetaState.weapon) and the bot still
	# holds it at the first lair on every seed, so location 1 is modelled with it
	if t <= int(mc.get("start_weapon_tiers", 0)):
		wpn = String(mc.get("start_weapon", wpn))
	return { "weapon": wpn, "q": q, "runes": runes, "legend": legend, "gods": gods, "mods": {} }

## Rune raises a build has when it fights location `t`'s boss (balance pass 4).
func _raises(t: int) -> int:
	var from := int(T.tuning.get("surica_due_from", 0))
	var n := maxi(0, t - from + 1) if from > 0 else 0
	for k in t:
		if rng.randf() < float(T.model.get("surica_extra_p", 0.0)):
			n += 1
	return n

func _held_gods(b: Dictionary) -> Array:
	var g: Array = []
	for id: String in b.runes:
		g.append(String((T.runes[id] as Dictionary).get("god", "")))
	return g

static func _median(a: Array) -> float:
	var s := a.duplicate()
	s.sort()
	return float(s[s.size() / 2]) if not s.is_empty() else 0.0

static func _pct(a: Array, p: float) -> float:
	var s := a.duplicate()
	s.sort()
	return float(s[clampi(int(p * s.size()), 0, s.size() - 1)]) if not s.is_empty() else 0.0

# ---------------- tables ----------------

func _dps_table(builds: Dictionary) -> void:
	var rows := {}
	for t in range(1, 6):
		var bd: Array = []
		var rd: Array = []
		for b: Dictionary in builds[t]:
			bd.append(BalanceModel.dps(T, b, "boss").dps)
			rd.append(BalanceModel.dps(T, b, "room").dps)
		rows[t] = { "boss_p10": _pct(bd, 0.1), "boss_med": _median(bd), "boss_p90": _pct(bd, 0.9), "room_med": _median(rd) }
		print("DPS tier %d boss p10 %.1f med %.1f p90 %.1f | room med %.1f" % [t, _pct(bd, 0.1), _median(bd), _pct(bd, 0.9), _median(rd)])
	out["dps"] = rows

func _ash_profiles() -> Dictionary:
	return { "0": {}, "6": { "hp": 2, "dmg": 2, "swift": 2 }, "12": { "hp": 3, "dmg": 3, "boss_rage": 1, "elite": 2, "swift": 2 },
		"24": { "hp": 3, "dmg": 3, "swift": 2, "elite": 2, "heal": 2, "boss_rage": 1, "thief": 1, "needle": 1, "squeezed": 1, "stingy": 1, "haven": 1 } }

func _boss_table(builds: Dictionary) -> void:
	var rows := {}
	var up := float((T.model.uptime as Dictionary).boss)
	for lv: String in ["skazka", "bylina", "nav"]:
		for ap: String in _ash_profiles():
			if lv != "bylina" and ap != "0":
				continue
			for t in range(1, 6):
				var boss := String((T.locations[str(t)] as Dictionary).boss)
				var hp := BalanceModel.boss_hp(T, boss, t, lv, _ash_profiles()[ap])
				# Balance pass 4: a boss's own share of the fight spent hitting it.
				var brow: Dictionary = (T.bosses as Dictionary).get(boss, {})
				# balance pass 7: live_k = the bot's damage a fight-second over the model's, per boss
				up = float(brow.get("uptime", (T.model.uptime as Dictionary).boss)) * float(brow.get("live_k", 1.0))
				var a: Array = []
				var at: Array = []
				for b: Dictionary in builds[t]:
					var d: float = BalanceModel.dps(T, b, "boss").dps
					a.append(BalanceModel.ttk(hp, d, up, BalanceModel.weak_mult(T, boss, _held_gods(b), false)))
					at.append(BalanceModel.ttk(hp, d, up, BalanceModel.weak_mult(T, boss, _held_gods(b), true)))
				# Balance pass 6: the share of a fight that does not shrink with damage
				# (a boss's own timed attacks, immune quest stages), measured by
				# uptime_probe_driver.gd --probe-dps-mult: a build x d slower takes
				# phi + (1 - phi) / d as long. Applied around the median, which stays.
				var phi := float(((T.bosses as Dictionary).get(boss, {}) as Dictionary).get("ttk_fixed", 0.0))
				if phi != 0.0:
					var ma := _median(a)
					var mt := _median(at)
					a = a.map(func(x: float) -> float: return phi * ma + (1.0 - phi) * x)
					at = at.map(func(x: float) -> float: return phi * mt + (1.0 - phi) * x)
				var key := "%s/ash%s/%d" % [lv, ap, t]
				rows[key] = { "boss": boss, "hp": hp, "p10": _pct(a, 0.1), "med": _median(a), "p90": _pct(a, 0.9), "med_trophy": _median(at) }
				print("BOSS %s %s hp %.0f TTK p10 %.0f med %.0f p90 %.0f (trophy med %.0f)" % [key, boss, hp, _pct(a, 0.1), _median(a), _pct(a, 0.9), _median(at)])
	out["boss"] = rows

func _mini_table(builds: Dictionary) -> void:
	var rows := {}
	var up := float((T.model.uptime as Dictionary).boss)
	for id: String in T.mini_bosses:
		var r: Variant = T.mini_bosses[id]
		if not r is Dictionary or not (r as Dictionary).has("tier") or not (r as Dictionary).has("hp"):
			continue
		var t := int(r.tier)
		for lv: String in ["skazka", "bylina", "nav"]:
			var hp := BalanceModel.mini_hp(T, id, lv, {})
			var a: Array = []
			for b: Dictionary in builds[t]:
				a.append(BalanceModel.ttk(hp, BalanceModel.dps(T, b, "boss").dps, up))
			rows["%s/%s" % [id, lv]] = { "tier": t, "hp": hp, "p10": _pct(a, 0.1), "med": _median(a), "p90": _pct(a, 0.9) }
			print("MINI %s %s tier %d hp %.0f TTK p10 %.0f med %.0f p90 %.0f" % [id, lv, t, hp, _pct(a, 0.1), _median(a), _pct(a, 0.9)])
	out["mini"] = rows

## Median dps ratio of each item added to (or swapped into) the sampled builds.
func _uplift(bs: Array, t: int) -> void:
	var rows := {}
	var cands: Array = []
	for id: String in T.runes:
		var r: Variant = T.runes[id]
		if r is Dictionary and String((r as Dictionary).get("slot", "")) in SLOTS and bool((r as Dictionary).get("implemented", true)):
			cands.append(id)
	for id: String in cands:
		for rar: String in ["simple", "epic"]:
			var ratios: Array = []
			var row: Dictionary = T.runes[id]
			for b: Dictionary in bs:
				var nb := b.duplicate(true)
				var slot := String(row.slot)
				if slot != "passive":
					for k: String in (nb.runes as Dictionary).keys():
						if String((T.runes[k] as Dictionary).slot) == slot:
							(nb.runes as Dictionary).erase(k)
				nb.runes[id] = { "lv": 1, "rarity": rar }
				ratios.append(BalanceModel.dps(T, nb, "boss").dps / maxf(BalanceModel.dps(T, b, "boss").dps, 0.001))
			rows["%s/%s" % [id, rar]] = _median(ratios)
	# a legend shows only to a build holding `needs` runes of its god: the base
	# build gets that god's Удар and Рывок runes first, then the legend on top
	for id: String in T.runes:
		if id.ends_with("_leg"):
			var god := String((T.runes[id] as Dictionary).god)
			var ratios: Array = []
			for b: Dictionary in bs:
				var base := b.duplicate(true)
				for slot: String in ["strike", "dash"]:
					var rid := god + ("_s" if slot == "strike" else "_d")
					for k: String in (base.runes as Dictionary).keys():
						if String((T.runes[k] as Dictionary).slot) == slot:
							(base.runes as Dictionary).erase(k)
					base.runes[rid] = { "lv": 1, "rarity": "simple" }
				base.legend = ""
				var nb := base.duplicate(true)
				nb.legend = id
				ratios.append(BalanceModel.dps(T, nb, "boss").dps / maxf(BalanceModel.dps(T, base, "boss").dps, 0.001))
			rows["legend/" + id] = _median(ratios)
	# gifts: charge_mult and dash_cd_mult reach dps (Flare, dash hits)
	for src: String in ["gifts", "crossroads", "fates"]:
		for gid: String in _gift_mods(src):
			var m: Dictionary = _gift_mods(src)[gid]
			var ratios: Array = []
			for b: Dictionary in bs:
				var nb := b.duplicate(true)
				nb.mods = m
				ratios.append(BalanceModel.dps(T, nb, "boss").dps / maxf(BalanceModel.dps(T, b, "boss").dps, 0.001))
			rows["%s/%s" % [src, gid]] = _median(ratios)
	# trophy: weakness bonus on the matching boss (boss damage factor)
	for id: String in T.mini_bosses:
		var r: Variant = T.mini_bosses[id]
		if r is Dictionary and (r as Dictionary).has("trophy"):
			var boss := String(((r as Dictionary).trophy as Dictionary).get("target", ""))
			var ratios: Array = []
			for b: Dictionary in bs:
				ratios.append(BalanceModel.weak_mult(T, boss, _held_gods(b), true) / BalanceModel.weak_mult(T, boss, _held_gods(b), false))
			rows["trophy/" + id] = _median(ratios)
	var top: Array = rows.keys()
	top.sort_custom(func(a: String, b: String) -> bool: return float(rows[a]) > float(rows[b]))
	for k: String in top.slice(0, 30):
		print("UPLIFT %s x%.2f" % [k, float(rows[k])])
	out["uplift"] = rows

## Mods of each gift source at its strongest level: {id: mods}.
func _gift_mods(src: String) -> Dictionary:
	var res := {}
	match src:
		"gifts":
			for id: String in T.gifts:
				if id.begins_with("_"):
					continue
				var m := {}
				for k: String in (T.gifts[id] as Dictionary).get("mods", {}):
					m[k] = BalanceModel.at_level(T.gifts[id].mods[k], 3)
				res[id] = m
		"crossroads":
			for id: String in T.crossroads.curses:
				res[id] = ((T.crossroads.curses[id] as Dictionary).gift as Dictionary).mods
		"fates":
			for id: String in T.fates.cards:
				res[id] = BalanceModel.combine([T.fates.cards[id].gift.mods, T.fates.cards[id].flaw.mods])
	return res

func _damage_table(builds: Dictionary, lv: Dictionary) -> void:
	var rows := {}
	var tu: Dictionary = T.tuning
	var mc: Dictionary = T.model
	for dl: String in ["skazka", "bylina", "nav"]:
		for t in range(1, 6):
			var rm := BalanceModel.roster_mean(T, t)
			var hp := float(rm.hp) * BalanceModel.tier_mult(t, float(tu.tier_hp)) * BalanceModel.diff(T, dl, "enemy_hp")
			var hit := float(rm.hit) * BalanceModel.tier_mult(t, float(tu.tier_dmg)) * BalanceModel.diff(T, dl, "enemy_dmg")
			var a: Array = []
			var kills := float((lv[t] as Dictionary).kills)
			var fights := maxf(1.0, float((lv[t] as Dictionary).fights))
			var pack := kills / fights
			for b: Dictionary in builds[t]:
				var d: float = BalanceModel.dps(T, b, "room").dps * float((mc.uptime as Dictionary).room)
				var fight_t := pack * hp / maxf(d, 0.001)
				# enemies alive fall linearly: mean pack/2 alive over the fight
				a.append(fights * fight_t * pack * 0.5 * float(mc.hit_rate) * hit)
			rows["%s/%d" % [dl, t]] = { "pack": pack, "enemy_hp": hp, "fight_s": pack * hp / maxf(_median(builds[t].map(func(b: Dictionary) -> float: return BalanceModel.dps(T, b, "room").dps)) * float((mc.uptime as Dictionary).room), 0.001), "hp_lost": _median(a) }
			print("DAMAGE %s tier %d pack %.1f fight %.1f s hp lost a location %.0f (hero %d)" % [dl, t, pack, float(rows["%s/%d" % [dl, t]].fight_s), _median(a), int(tu.player_hp)])
	out["damage"] = rows

func _embers_table() -> void:
	var rows := {}
	var combos := [
		["bylina plain", "bylina", {}, "", [], []],
		["nav plain", "nav", {}, "", [], []],
		["bylina sirota", "bylina", {}, "sirota", [], []],
		["bylina durak", "bylina", {}, "durak", [], []],
		["bylina gifts", "bylina", {}, "", ["hungry_share"], ["ofenya_purse", 3]],
		["bylina all", "bylina", {}, "sirota", ["hungry_share"], ["ofenya_purse", 3]],
		["nav all", "nav", {}, "sirota", ["hungry_share"], ["ofenya_purse", 3]],
		["nav ash12 all", "nav", _ash_profiles()["12"], "sirota", ["hungry_share"], ["ofenya_purse", 3]],
		["nav ash24 all", "nav", _ash_profiles()["24"], "sirota", ["hungry_share"], ["ofenya_purse", 3]],
		["bylina ash24", "bylina", _ash_profiles()["24"], "", [], []],
	]
	for c: Array in combos:
		var s := BalanceModel.embers_stack(T, String(c[1]), c[2], String(c[3]), c[4], c[5])
		rows[String(c[0])] = s
		print("EMBERS %s diff %.2f ash %.2f mods %.2f (raw %.2f) uncapped x%.2f total x%.2f" % [c[0], s.diff, s.ash, s.mods, s.mods_raw, s.raw, s.total])
	out["embers"] = rows

func _career(lv: Dictionary) -> void:
	var rows := {}
	var mc: Dictionary = T.model
	var armor := BalanceModel.armor_total(T)
	print("ARMOR full set %s" % str(armor))
	out["armor_total"] = armor
	for dl: String in ["skazka", "bylina", "nav"]:
		var bank := 0.0
		var res := {}
		var runs_to := -1
		var runs_to_all := -1
		var em_at := -1
		var res_at := -1
		var sinks := _other_sinks()
		var per_run: Array = []
		for run in range(1, 121):
			var st: Dictionary = {}
			for c: Dictionary in mc.career:
				if run >= int(c.from):
					st = c
			var depth := int(st.depth)
			var won := depth == 5 and fmod(run * 0.618, 1.0) < float(st.win)
			var f_mult := float(T.tuning.embers_mult) * BalanceModel.diff(T, dl, "embers")
			var run_em := 0.0
			for t in range(1, depth + 1):
				var full := t < depth or won
				var share := 1.0 if full else 0.6
				var L: Dictionary = lv[t]
				var inc := BalanceModel.location_income(T, t, float(L.kills) * share, float(L.chests) * share, f_mult, f_mult, full)
				run_em += float(inc.embers) * (1.0 - float(mc.peddler_spend))
				var rid := String((T.locations[str(t)] as Dictionary).res)
				res[rid] = float(res.get(rid, 0.0)) + float(inc.res)
				res["cores"] = float(res.get("cores", 0.0)) + float(inc.cores)
			var keep := float(T.tuning.death_keep)
			bank += BalanceModel.banked(run_em, won, keep)
			per_run.append(BalanceModel.banked(run_em, won, keep))
			if em_at < 0 and bank >= float(armor.embers):
				em_at = run
			if res_at < 0 and _res_ok(res, armor.res):
				res_at = run
			if runs_to < 0 and bank >= float(armor.embers) and _res_ok(res, armor.res):
				runs_to = run
			if runs_to_all < 0 and bank >= float(armor.embers) + sinks and _res_ok(res, armor.res):
				runs_to_all = run
		rows[dl] = { "runs_to_full_armor": runs_to, "embers_at": em_at, "res_at": res_at, "with_kapishe": runs_to_all, "banked_run10": per_run[9], "banked_run20": per_run[19], "banked_run30": per_run[29] }
		print("CAREER %s full armor at run %d (embers at %d, res at %d; with the Капище sinks %d); banked run10 %.0f run20 %.0f run30 %.0f" % [dl, runs_to, em_at, res_at, runs_to_all, per_run[9], per_run[19], per_run[29]])
	out["career"] = rows

## Embers of the other one-time base sinks (every Капище price).
func _other_sinks() -> float:
	var n := 0.0
	for id: String in (T.base.kapishe as Dictionary):
		for pr: Variant in (T.base.kapishe[id] as Dictionary).get("prices", []):
			n += float(pr)
	return n * float(T.base.get("up_cost_scale", 1.0))

func _res_ok(have: Dictionary, need: Dictionary) -> bool:
	for k: String in need:
		if float(have.get(k, 0.0)) < float(need[k]):
			return false
	return true

func _peddler(lv: Dictionary) -> void:
	var rows := {}
	var p: Dictionary = T.peddler
	for t in range(1, 6):
		var L: Dictionary = lv[t]
		var inc := BalanceModel.location_income(T, t, float(L.kills), float(L.chests), 1.0, 1.0, false)
		var cum := 0.0
		for tt in range(1, t + 1):
			var Lt: Dictionary = lv[tt]
			cum += float(BalanceModel.location_income(T, tt, float(Lt.kills), float(Lt.chests), 1.0, 1.0, tt < t).embers)
		var prices := {}
		for g: String in p.goods:
			prices[g] = BalanceModel.peddler_price(p, g, t)
		rows[t] = { "loc_embers": inc.embers, "carried": cum, "prices": prices }
		print("PEDDLER tier %d location embers %.0f carried at the Привал %.0f prices %s" % [t, float(inc.embers), cum, str(prices)])
	out["peddler"] = rows

# ---------------- Витки Нави (balance pass 4) ----------------

## r(N) = P/D on витки 0..max: threat parts, hero power parts and the ratio.
func _navi_table() -> void:
	var rows: Array = []
	for n in range(0, int(T.navi.max) + 1):
		var p := BalanceModel.tree_power(T, n)
		var d := BalanceModel.navi_threat(T, n, float((p.fx as Dictionary).get("rise_hp_cut", 0.0)))
		var r := float(p.p) / float(d.d)
		rows.append({ "n": n, "d": d.d, "p": p.p, "r": r })
		print("NAVI %2d D %.3f (hp %.2f dmg %.2f elite %.3f reinf %.3f rise %.3f) P %.3f (dmg %.3f life %.3f choice %.3f a4 %.2f) r %.3f" % [
			n, d.d, d.hp, d.dmg, d.elite, d.reinforce, d.rise, p.p, p.dmg, p.life, p.choice, p.armor4, r])
	out["navi"] = rows


# ---------------- Маршрут (TZ GD-01 / LD-4) ----------------

## Route orders asked on the command line (--route=1,3,2,4,5), else the linear
## order and the swapped order of the tuning route_swap slots.
func _routes_arg() -> Array:
	var res: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--route="):
			res.append(Array(a.get_slice("=", 1).split(",")))
	if res.is_empty():
		var lin := RunRoute.linear(5)
		var sw := lin.duplicate()
		var slots := RunRoute.swap_slots(T.tuning)
		if slots.size() >= 2:
			sw[int(slots[0]) - 1] = lin[int(slots[1]) - 1]
			sw[int(slots[1]) - 1] = lin[int(slots[0]) - 1]
		res = [lin, sw]
	return res

## Kills / fight rooms of location `key`'s library played at `tier` (8 seeds,
## the seeds of _levels): the route moves a library to another tier.
func _level_at(key: String, tier: int) -> Dictionary:
	var lib := LevelGen.library(String((T.locations[key] as Dictionary).get("lib", "swamp")))
	var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(T.tuning), T.artifacts, tier), T.encounters)
	var kills := 0.0
	var fights := 0.0
	var n := 8
	for s in n:
		var lvd := LevelGen.build(LevelGen.level_seed(9100 + s, tier), tier, lib, t, { "elites_ok": true })
		var rooms := {}
		for p: Dictionary in lvd.packs:
			kills += float(p.size)
			rooms[int(p.room)] = true
		fights += rooms.size()
	return { "kills": kills / n, "fights": fights / n }

## Lair boss of location `key` fought at `tier` on Былина: {boss, hp, ttk and
## p90 over builds[tier], dmg}, with the game's route scaling (LairBoss: hp x
## RunRoute.boss_k(home_tier, tier, boss_route_k), dmg x the same with
## boss_route_k_dmg) on top of tier_hp / tier_dmg.
func _route_boss(key: String, tier: int, builds: Dictionary, alt: bool = false) -> Dictionary:
	var lrow: Dictionary = T.locations[key]
	var boss := String(((lrow.get("alt_boss", {}) as Dictionary) if alt else lrow).get("boss", ""))
	var row: Dictionary = (T.bosses as Dictionary).get(boss, {})
	var home := int(row.get("home_tier", 0))
	var hp := BalanceModel.boss_hp(T, boss, tier, "bylina", {}) * RunRoute.boss_k(home, tier, float(T.tuning.boss_route_k))
	var up := float(row.get("uptime", (T.model.uptime as Dictionary).boss)) * float(row.get("live_k", 1.0))
	var a: Array = []
	for b: Dictionary in builds[tier]:
		a.append(BalanceModel.ttk(hp, BalanceModel.dps(T, b, "boss").dps, up, BalanceModel.weak_mult(T, boss, _held_gods(b), false)))
	var dmg := float(row.get("dmg", 0)) * BalanceModel.tier_mult(tier, float(T.tuning.tier_dmg)) * BalanceModel.diff(T, "bylina", "enemy_dmg") \
		* RunRoute.boss_k(home, tier, float(T.tuning.boss_route_k_dmg))
	return { "boss": boss, "hp": hp, "ttk": _median(a), "p90": _pct(a, 0.9), "dmg": dmg }

## Median hp the rooms of location `key` cost at `tier` on Былина (the
## formula of _damage_table, with that location's roster and library).
func _route_rooms_lost(key: String, tier: int, builds: Dictionary) -> float:
	var tu: Dictionary = T.tuning
	var mc: Dictionary = T.model
	var rm := BalanceModel.roster_mean(T, int(key))
	var hp := float(rm.hp) * BalanceModel.tier_mult(tier, float(tu.tier_hp))
	var hit := float(rm.hit) * BalanceModel.tier_mult(tier, float(tu.tier_dmg))
	var L := _level_at(key, tier)
	var fights := maxf(1.0, float(L.fights))
	var pack := float(L.kills) / fights
	var a: Array = []
	for b: Dictionary in builds[tier]:
		var d: float = BalanceModel.dps(T, b, "room").dps * float((mc.uptime as Dictionary).room)
		a.append(fights * (pack * hp / maxf(d, 0.001)) * pack * 0.5 * float(mc.hit_rate) * hit)
	return _median(a)

## ROUTE table: for each route order, the lair boss TTK of tiers 1-3 and the
## hero hp at each lair entrance. The hero starts at player_hp, loses the
## rooms, gets the spring before the lair (level.spring_heal), loses
## ttk x model boss_hit_rate x boss dmg in the fight and gets haven_heal at the
## haven. `lost_to_lair` = every hp lost from the start to that lair's
## entrance, no clamp and no heal (heals are equal in both orders). Observations only: the bands are judged in the route-ttk doc.
func _route_table(builds: Dictionary, routes: Array) -> void:
	var rows := {}
	var mx := float(T.tuning.player_hp)
	var spring := float((T.tuning.level as Dictionary).get("spring_heal", 0.0))
	var haven := float(T.tuning.haven_heal)
	var bhr := float(T.model.get("boss_hit_rate", 0.0))
	for r: Array in routes:
		var name := ",".join(PackedStringArray(r.map(func(x: Variant) -> String: return str(x))))
		var hp := mx
		var cum := 0.0
		var tiers := {}
		for t in range(1, 4):
			var key := RunRoute.key_in(r, t)
			var lost := _route_rooms_lost(key, t, builds)
			cum += lost
			hp = maxf(0.0, hp - lost)
			hp = minf(mx, hp + spring * mx)
			var bo := _route_boss(key, t, builds)
			var entry := hp
			var cum_entry := cum
			var fight := float(bo.ttk) * bhr * float(bo.dmg)
			cum += fight
			hp = maxf(0.0, hp - fight)
			hp = minf(mx, hp + haven * mx)
			var ab := String(((T.locations[key] as Dictionary).get("alt_boss", {}) as Dictionary).get("boss", ""))
			if ab != "":
				var alt := _route_boss(key, t, builds, true)
				tiers[str(t) + "_alt"] = { "loc": key, "boss": alt.boss, "boss_hp": alt.hp, "ttk": alt.ttk, "p90": alt.p90, "boss_dmg": alt.dmg }
				print("ROUTE %s tier %d loc %s alt boss %s hp %.0f TTK med %.1f p90 %.1f dmg %.1f" % [name, t, key, alt.boss, float(alt.hp), float(alt.ttk), float(alt.p90), float(alt.dmg)])
			tiers[str(t)] = { "loc": key, "boss": bo.boss, "boss_hp": bo.hp, "ttk": bo.ttk, "p90": bo.p90, "boss_dmg": bo.dmg,
				"rooms_lost": lost, "lair_entry_hp": entry, "boss_fight_lost": fight, "lost_to_lair": cum_entry }
			print("ROUTE %s tier %d loc %s boss %s hp %.0f TTK med %.1f p90 %.1f dmg %.1f | rooms lost %.1f lair entry hp %.1f boss fight lost %.1f | lost before this lair %.1f" % [
				name, t, key, bo.boss, float(bo.hp), float(bo.ttk), float(bo.p90), float(bo.dmg), lost, entry, fight, cum_entry])
		rows[name] = tiers
	out["route"] = rows
