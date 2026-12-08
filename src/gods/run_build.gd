## The hero's runes for one run (GDD gods-and-runes §3.2, §3.10-3.12): the three
## combat slots (Удар, Рывок, Вспышка), unlimited Свойства, duos and the legend,
## rune levels 1-3. Turns the build into what combat reads: status payloads for
## a Hit (payload()), damage multipliers (damage_mods()) and the status context
## enemies use (ctx()). All numbers come from assets/data/runes.json (`table`)
## and tuning (`tune` parameters). Injected into the hero: player.build = build.
class_name RunBuild
extends RefCounted

## Combat slots in Гнев богов order (§3.12: Удар → Рывок → Вспышка → Удар).
const COMBAT_SLOTS: Array[String] = ["strike", "dash", "flare"]
## One-rune slots: the combat slots and «Сияние» (redesign С-5, src/gods/light_aura.gd).
const SINGLE_SLOTS: Array[String] = ["strike", "dash", "flare", "aura"]
## The one source of slot names (r4 ТЗ-UX-12): assets/data/build_slots.json.
const SLOT_NAMES_PATH: String = "res://assets/data/build_slots.json"
## Slot labels shown to the player (slot id -> Russian name), read once from
## build_slots.json; HUD, rune card, «Сборка» and the summary all use it.
## A slot missing from the file shows its id.
static var SLOT_LABEL: Dictionary = slot_labels_from(JSON.parse_string(FileAccess.get_file_as_string(SLOT_NAMES_PATH)))

## Slot id -> Russian name from parsed build_slots.json data (pure; tests).
## Example: slot_labels_from({"slots": {"dash": {"ru": "Рывок"}}}) -> {"dash": "Рывок"}.
static func slot_labels_from(parsed: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not parsed is Dictionary:
		return out
	var slots: Variant = (parsed as Dictionary).get("slots", {})
	if not slots is Dictionary:
		return out
	for id: Variant in slots:
		var row: Variant = slots[id]
		if row is Dictionary and (row as Dictionary).has("ru"):
			out[String(id)] = String(row["ru"])
	return out
const MAX_LEVEL: int = 3
## Timer statuses of gods-expansion §3.2: amount × tune["<status>_time"] seconds.
const TIMER_STATUSES: Array[String] = ["wet", "thread", "blind", "halo", "yar", "gloom", "prey", "expose"]
## Old rune ids of saves and --runes (gods-expansion §3.3: Svarog's runes went to Kupala).
const RENAMED: Dictionary = { "svarog_s": "kupala_s", "svarog_d": "kupala_d", "svarog_f": "kupala_f", "svarog_p": "kupala_p" }

## Rows of runes.json (id -> row). Injected in tests.
var table: Dictionary = {}
## Rune id per combat slot, "" = empty.
var slots: Dictionary = { "strike": "", "dash": "", "flare": "", "aura": "" }
## Level of every taken slot rune and passive (duos/legend have none).
var levels: Dictionary = {}
var passives: Array[String] = []
var duos: Array[String] = []
var legends: Array[String] = []
## Горн Сварога upgrades taken this run (gods-expansion §3.12), in order.
var forge: Array[String] = []
## svarog.json "ups" (id -> row). Injected in tests.
var forge_table: Dictionary = {}
## Rarity of every held slot rune and passive (redesign-plan С-3): id -> rarity
## id of rune_rarity.json; a missing id is Простая.
var rarity: Dictionary = {}
## rune_rarity.json. Injected in tests (p_table["_rarity"]).
var rarity_table: Dictionary = {}
## Slot runes and passives in the order they were taken (Рогатина Громовника,
## redesign-plan С-16: the gods of the last runes).
var take_log: Array[String] = []
var _ctx: Dictionary = {}
var _body_cache: Dictionary = {}

## A build reading `p_table` (empty = Tune.table("runes")).
static func make(p_table: Dictionary = {}) -> RunBuild:
	var b := RunBuild.new()
	b.table = p_table if not p_table.is_empty() else Tune.table("runes")
	b.forge_table = Tune.table("svarog").get("ups", {}) if p_table.is_empty() else p_table.get("_forge", {})
	b.rarity_table = Tune.table("rune_rarity") if p_table.is_empty() else p_table.get("_rarity", {})
	return b

## Parses the `--runes=` argument: "kupala_s:2,perun_d,duo_storm". Unknown ids
## are reported and skipped.
static func from_arg(arg: String, p_table: Dictionary = {}) -> RunBuild:
	var b := make(p_table)
	for part in arg.split(",", false):
		var bits := part.strip_edges().split(":")
		var id := String(RENAMED.get(bits[0], bits[0]))
		if b.forge_table.has(id):
			b.take_forge(id)
			continue
		if not b.table.has(id) or id.begins_with("_"):
			push_error("RunBuild: unknown rune '%s' in --runes" % id)
			continue
		b.take(id)
		if bits.size() > 1:
			for i in clampi(int(bits[1]), 1, MAX_LEVEL) - 1:
				b.level_up(id)
	return b

## Save snapshot (ADR-0003 RunState.build): ids and levels only.
func to_dict() -> Dictionary:
	return { "slots": slots.duplicate(), "levels": levels.duplicate(), "passives": Array(passives),
		"duos": Array(duos), "legends": Array(legends), "forge": Array(forge),
		"rarity": rarity.duplicate(), "take_log": Array(take_log) }

## Rebuilds a build from to_dict(). Unknown ids are dropped.
static func from_dict(d: Dictionary, p_table: Dictionary = {}) -> RunBuild:
	var b := make(p_table)
	var s: Dictionary = d.get("slots", {})
	for k: String in b.slots:
		var id := String(RENAMED.get(String(s.get(k, "")), String(s.get(k, ""))))
		b.slots[k] = id if b.table.has(id) else ""
	for old_id: String in (d.get("levels", {}) as Dictionary):
		var id := String(RENAMED.get(old_id, old_id))
		if b.table.has(id):
			b.levels[id] = int(d.levels[old_id])
	for key: String in ["passives", "duos", "legends"]:
		var arr: Array[String] = b.get(key)
		for raw: Variant in (d.get(key, []) as Array):
			var id := String(RENAMED.get(String(raw), String(raw)))
			if b.table.has(id):
				arr.append(id)
	for id: Variant in (d.get("forge", []) as Array):
		if b.forge_table.has(String(id)) and not String(id) in b.forge:
			b.forge.append(String(id))
	var rar: Dictionary = d.get("rarity", {}) if d.get("rarity") is Dictionary else {}
	for id: String in rar:
		if b.has(id):
			b.rarity[id] = String(rar[id])
	for id: Variant in (d.get("take_log", []) as Array):
		if b.has(String(id)):
			b.take_log.append(String(id))
	return b

## Held runes that Сурица can raise (level < MAX_LEVEL), sorted (§3.10).
func raisable() -> Array[String]:
	var out: Array[String] = []
	for id: String in levels:
		if has(id) and int(levels[id]) < MAX_LEVEL:
			out.append(id)
	out.sort()
	return out

## Every held rune id: slots, passives, duos, legend.
func held() -> Array[String]:
	var out: Array[String] = []
	for s in SINGLE_SLOTS:
		if slots[s] != "":
			out.append(slots[s])
	out.append_array(passives + duos + legends)
	return out

func row(id: String) -> Dictionary:
	var r: Variant = table.get(id, {})
	return r if r is Dictionary else {}

## Slot of a rune id ("strike", "passive", "duo"...).
func slot_of(id: String) -> String:
	return String(row(id).get("slot", ""))

## God of a rune id ("" for duos and the legend).
func god_of(id: String) -> String:
	return String(row(id).get("god", ""))

## Takes rune `id` (§3.2). A combat-slot rune replaces the old one of its slot
## together with its level; returns the replaced id ("" if none). Taking a rune
## already held does nothing ("rest" can be taken again and is not stored).
## `rar` = the card's rarity (С-3, "" = Простая); duos and the legend ignore it.
func take(id: String, rar: String = "") -> String:
	var slot := slot_of(id)
	if slot == "" or (has(id) and slot != "rest"):
		return ""
	var old := ""
	match slot:
		"strike", "dash", "flare", "aura":
			old = slots[slot]
			# Balance pass 4: the new rune of a slot keeps the old one's level
			# (tuning rune_level_carry), so a swap never burns a Сурица.
			var carry := int(levels.get(old, 1)) if old != "" and bool(Tune.data.get("rune_level_carry", false)) else 1
			if old != "":
				levels.erase(old)
				rarity.erase(old)
				take_log.erase(old)
			slots[slot] = id
			levels[id] = clampi(carry, 1, MAX_LEVEL)
			_note_take(id, rar)
		"passive":
			passives.append(id)
			levels[id] = 1
			_note_take(id, rar)
		"duo":
			duos.append(id)
		"legend":
			legends.append(id)
	_ctx.clear()
	return old

func _note_take(id: String, rar: String) -> void:
	if rar != "" and rar != RuneRarity.BASE:
		rarity[id] = rar
	take_log.append(id)

## Rarity of held rune `id` (С-3): "simple" when none was recorded.
func rarity_of(id: String) -> String:
	return String(rarity.get(id, RuneRarity.BASE))

## Up to `n` distinct gods (not Rod) of the most recently taken held runes,
## newest first (Рогатина Громовника, redesign-plan С-16).
func recent_gods(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in range(take_log.size() - 1, -1, -1):
		if out.size() >= n:
			break
		var g := god_of(take_log[i])
		if g != "" and g != "rod" and not g in out and has(take_log[i]):
			out.append(g)
	return out

## True when rune `id` is in the build.
func has(id: String) -> bool:
	return id in slots.values() or id in passives or id in duos or id in legends

## Level of a held rune (0 = not held or no levels).
func level(id: String) -> int:
	return int(levels.get(id, 0))

## Сурица (§3.10): +1 level, at most 3. False when it cannot rise.
func level_up(id: String) -> bool:
	if not levels.has(id) or int(levels[id]) >= MAX_LEVEL:
		return false
	levels[id] = int(levels[id]) + 1
	_ctx.clear()
	return true

## Value `key` of a HELD rune at its level: arrays are per-level (§3.10), a
## scalar is level-independent. Not held -> `fallback`.
func value(id: String, key: String, fallback: float = 0.0) -> float:
	if not has(id):
		return fallback
	var r := row(id)
	var v := level_value(r, key, maxi(level(id), 1), fallback)
	if not rarity.has(id) or not r.has(key):
		return v
	return RuneRarity.scale(v, RuneRarity.mode_of(key, r, rarity_table), String(rarity[id]), rarity_table)

## Value `key` of a row at level `lvl` (1-3).
static func level_value(r: Dictionary, key: String, lvl: int, fallback: float = 0.0) -> float:
	var v: Variant = r.get(key, null)
	if v is Array:
		var arr: Array = v
		return float(arr[clampi(lvl, 1, arr.size()) - 1]) if not arr.is_empty() else fallback
	if v == null:
		return fallback
	return float(v)

## God of the rune in a combat slot ("" when empty).
func slot_god(slot: String) -> String:
	var id: String = slots.get(slot, "")
	return god_of(id) if id != "" else ""

## godsTaken (§3.2): every god but Rod with at least one slot rune or passive.
func gods_taken() -> Array[String]:
	var out: Array[String] = []
	for id: String in slots.values() + passives:
		var g := god_of(id)
		if id != "" and g != "" and g != "rod" and not g in out:
			out.append(g)
	return out

## slotGods (§3.2): distinct gods (not Rod) in the three combat slots, 0-3.
func slot_gods() -> int:
	var seen: Array[String] = []
	for s in COMBAT_SLOTS:
		var g := slot_god(s)
		if g != "" and g != "rod" and not g in seen:
			seen.append(g)
	return seen.size()

## Every duo of the data whose both gods the hero has and which is not taken
## (§3.4 step 1). Data-driven: a duo is any row with slot "duo" and "gods".
func available_duos() -> Array[String]:
	var mine := gods_taken()
	var out: Array[String] = []
	for id: String in table:
		var r := row(id)
		if id.begins_with("_") or String(r.get("slot", "")) != "duo" or has(id) or not bool(r.get("implemented", true)):
			continue
		var gs: Array = r.get("gods", [])
		if gs.size() == 2 and String(gs[0]) in mine and String(gs[1]) in mine:
			out.append(id)
	out.sort()
	return out

## available_duos() that involve `god` (the god whose door was opened).
func duos_for(god: String) -> Array[String]:
	var out: Array[String] = []
	for id in available_duos():
		if god in (row(id).get("gods", []) as Array):
			out.append(id)
	return out

## Flare element (amulet-and-flare §3.6): god of the Flare-slot rune, or pure.
func flare_element() -> String:
	var g := slot_god("flare")
	return g if g != "" and g != "rod" else FlareElement.PURE

## movement-and-combat F5 with the rune factors: «Лёгкая поступь», «Вихрь».
## `legs` (armour) and `vow` (Обет Перуна) are hooks, 0 and 1 for now.
func dash_cd(tune: Dictionary, dash_dur: float, legs: float = 0.0, vow: float = 1.0) -> float:
	var raw := float(tune.get("dash_cooldown", 0.55)) * value("swift", "cd", 1.0) * (1.0 - legs) * vow
	if slots.dash != "":
		raw *= float(row(slots.dash).get("dash_cd_mult", 1.0))
	raw *= GodLegends.mult(self, "dash_cd_mult")  # С-13 «Сто ветров»
	return maxf(maxf(float(tune.get("dash_cd_floor", 0.25)), dash_dur + float(tune.get("dash_gap", 0.2))), raw)

## Damage multipliers for Hit.mods (DamageRules.status_mult). `strike` adds edge.
func damage_mods(strike: bool) -> Dictionary:
	var m := {}
	if has("kupala_p"):
		m["heat"] = value("kupala_p", "heat", 1.0)
	if has("chernobog_p"):
		m["gloom"] = value("chernobog_p", "gloom_mult", 1.0)
	if has("reaper"):
		m["reaper"] = value("reaper", "mult", 1.0)
	if strike and has("edge"):
		m["edge"] = value("edge", "mult", 1.0)
	if strike and slot_god("strike") == "chernobog":
		m["pact"] = slot_value("strike", "dmg", 1.0)
	return m

## The status context enemies read (StatusSet.tick, Enemy._discharge): shock
## stacks needed, extra jumps, root multiplier, duo rows by id, damage mods.
func ctx(tune: Dictionary) -> Dictionary:
	if not _ctx.is_empty():
		return _ctx
	var d := {}
	for id in duos:
		d[id] = row(id)
	var need := int(tune.get("shock_stacks", 3))
	var bonus := int(value("perun_p", "jumps", 0.0))
	var share := float(tune.get("thread_share", 0.35)) * value("mokosh_p", "share", 1.0)
	_ctx = { "shock_need": need, "jumps_bonus": bonus, "root_mult": value("zhiva_p", "root_mult", 1.0),
		"shield_on_rooted": value("zhiva_p", "shield_on_rooted", 0.0), "duos": d, "mods": damage_mods(false),
		"thread_max": int(value("mokosh_s", "links", float(tune.get("thread_max", 3)))), "thread_share": share,
		"thread_pass": value("mokosh_p", "pass_r", 0.0), "steam_k": value("kupala_d", "steam_k", 1.0),
		"gloom_mult": value("chernobog_p", "gloom_mult", 1.0) }
	if not legends.is_empty():  # С-13 god legends change the rules of the statuses
		_ctx.jumps_bonus = int(_ctx.jumps_bonus) + int(GodLegends.plus(self, "jumps_plus"))
		_ctx.root_mult = float(_ctx.root_mult) * GodLegends.mult(self, "root_mult")
		_ctx.thread_max = int(_ctx.thread_max) + int(GodLegends.plus(self, "thread_plus"))
		_ctx.thread_share = float(_ctx.thread_share) * GodLegends.mult(self, "share_mult")
		_ctx.steam_k = float(_ctx.steam_k) * GodLegends.mult(self, "steam_mult")
	return _ctx

## Statuses the rune in combat `slot` puts on one enemy (§3.5, §3.10), plus the
## Гнев богов second status (§3.12) unless `nested`. `power` = Flare power P
## (1 for strikes and dashes); `finisher` = last swing of the combo.
## Held god legends (С-13, GodLegends.adds) put their statuses on top, whatever
## rune sits in the slot.
func payload(slot: String, power: float, tune: Dictionary, finisher: bool = false, nested: bool = false) -> Dictionary:
	var p := _rune_payload(slot, power, tune, finisher, nested)
	if not nested and not legends.is_empty():
		var a := GodLegends.adds(self, slot)
		for st: String in a:
			_add_status(p, st, float(a[st]), tune)
	return p

func _rune_payload(slot: String, power: float, tune: Dictionary, finisher: bool, nested: bool) -> Dictionary:
	var id: String = slots.get(slot, "")
	if id == "":
		return {}
	var r := row(id)
	var lvl := maxi(level(id), 1)
	var p := {}
	if not (bool(r.get("finisher_only", false)) and not finisher):
		var amount := value(id, "amount", level_value(r, "amount", lvl, 0.0)) * (power if bool(r.get("scale_p", false)) else 1.0)
		_add_status(p, String(r.get("status", "")), amount, tune)
		if String(r.get("status", "")) == "discharge":
			p["extra_jumps"] = int(value(id, "jumps", 0.0))
		# Костёр на воде (gods-expansion §3.3): a second status, wet.
		if r.has("wet"):
			_add_status(p, "wet", value(id, "wet", 0.0), tune)
		if bool(r.get("ignore_cap", false)):
			p["ignore_cap"] = true
	if r.has("boss_burst_min"):
		p["boss_burst_min"] = int(r["boss_burst_min"])
	if not nested and not p.is_empty() and has("wrath"):
		var i := COMBAT_SLOTS.find(slot)
		var next_god := slot_god(COMBAT_SLOTS[(i + 1) % COMBAT_SLOTS.size()])
		if next_god != "" and next_god != "rod":
			var st := String((Tune.table("gods").get(next_god, {}) as Dictionary).get("wrath_status", ""))
			_add_status(p, st, float(tune.get("wrath_power", 0.5)), tune)
	return p

## A payload of one status `st` at strength `amount` (weapons-and-loot §3.4
## secondary weapons, §3.6 god affixes, Рогатина Громовника).
static func status_payload(st: String, amount: float, tune: Dictionary) -> Dictionary:
	var p := {}
	_add_status(p, st, amount, tune)
	return p

## Adds status `st` of strength `amount` to payload `p`: durations take the
## larger, stacks add (0.5 rounds up to 1 stack, §3.12).
static func _add_status(p: Dictionary, st: String, amount: float, tune: Dictionary) -> void:
	if amount <= 0.0 and st != "discharge":
		return
	match st:
		"burn":
			p["burn"] = maxf(float(p.get("burn", 0.0)), float(tune.get("burn_time", 3.0)) * amount)
		"curse":
			p["curse"] = maxf(float(p.get("curse", 0.0)), float(tune.get("curse_time", 6.0)) * amount)
		"root":
			p["root"] = maxf(float(p.get("root", 0.0)), float(tune.get("root_time", 1.5)) * amount)
		"shock":
			p["shock"] = int(p.get("shock", 0)) + ceili(amount)
		"cuts":
			p["cuts"] = int(p.get("cuts", 0)) + ceili(amount)
		"discharge":
			p["discharge"] = true
		_:
			if st in TIMER_STATUSES:
				p[st] = maxf(float(p.get(st, 0.0)), float(tune.get(st + "_time", 3.0)) * amount)

## Value `key` of the rune in combat `slot` at its level (0 / fallback when the
## slot is empty).
func slot_value(slot: String, key: String, fallback: float = 0.0) -> float:
	var id: String = slots.get(slot, "")
	return value(id, key, fallback) if id != "" else fallback

## Yarilo's rage (gods-expansion §3.7): 1 + k × (1 − hp / hp_max) for the
## Yarilo rune in `slot`; 1 when the slot holds no Yarilo rune.
## С-13 «Ярая сила»: a slot without a Yarilo rune uses the legend's yar_k.
func yar_mult(slot: String, hp: float, hp_max: float) -> float:
	var k := slot_value(slot, "k", 0.0) if slot_god(slot) == "yarilo" else GodLegends.plus(self, "yar_k")
	if k <= 0.0:
		return 1.0
	return 1.0 + k * clampf(1.0 - hp / maxf(hp_max, 1.0), 0.0, 1.0)

## Damage factor of the rune in combat `slot` by its level (balance pass 3,
## «Сурица»): tuning rune_level_dmg[level - 1], 1.0 for an empty slot, a
## missing key or level 1. It multiplies the slot's own hit (Удар, Рывок,
## Вспышка), so raising a rune is a felt power step. Pure over `tune`.
## E.g. rune_level_dmg [1.0, 1.35, 1.7], strike rune at level 3 -> 1.7.
func level_k(slot: String, tune: Dictionary) -> float:
	var id: String = slots.get(slot, "")
	var ks: Array = tune.get("rune_level_dmg", [])
	if id == "" or ks.is_empty():
		return 1.0
	return float(ks[clampi(level(id), 1, ks.size()) - 1])

## Gods with a held rune of any slot (the Semargl dog, Khors orbit), not Rod.
func has_god(god: String) -> bool:
	for id in held():
		if god_of(id) == god:
			return true
	return false

## Chernobog's price of rune `id` ({} = none): hp, hp_per_use, embers, hurt_mult.
func price(id: String) -> Dictionary:
	var pr: Variant = row(id).get("price", {})
	return pr if pr is Dictionary else {}

## Product of the hurt_mult prices of the held runes (Цена крови). «Чёрная
## чаша» (chernobog_leg, ТЗ SD-05) sets the price instead: its hurt_mult_set
## replaces the runes' hurt_mult prices.
func hurt_mult() -> float:
	for id in legends:
		if row(id).has("hurt_mult_set"):
			return float(row(id).hurt_mult_set)
	var m := 1.0
	for id in held():
		m *= float(price(id).get("hurt_mult", 1.0))
	return m

# ---------------- Горн Сварога (gods-expansion §3.12) ----------------

## Family of a main weapon: "stick" for the Дрын, else its body.
static func family_of(w: Weapon) -> String:
	if w == null:
		return ""
	return "stick" if w.id == "stick" else w.body_id()

func forge_row(id: String) -> Dictionary:
	var r: Variant = forge_table.get(id, {})
	return r if r is Dictionary else {}

## Takes upgrade `id` (no levels, never twice). A god upgrade with rune_level
## (Наковальня богов, SD-06) raises the rune in its needs_slot at once, at most
## to MAX_LEVEL; a save rebuilt by from_dict keeps the levels and skips this.
func take_forge(id: String) -> void:
	if forge_table.has(id) and not id in forge:
		forge.append(id)
		_body_cache.clear()
		var r := forge_row(id)
		for i in int(r.get("rune_level", 0)):
			level_up(String(slots.get(String(r.get("needs_slot", "strike")), "")))

## True when god upgrade row `r` (SD-06) may be offered now: its needs_slot
## holds a god's rune, a paid_only row only on the paid third reforge, a
## rune_level row only while that rune can still rise. Plain rows: true.
func forge_row_ok(r: Dictionary, paid: bool = false) -> bool:
	var need := String(r.get("needs_slot", ""))
	if need != "":
		var g := slot_god(need)
		if g == "" or g == "rod":
			return false
	if bool(r.get("paid_only", false)) and not paid:
		return false
	if int(r.get("rune_level", 0)) > 0 and level(String(slots.get(need, ""))) >= MAX_LEVEL:
		return false
	return true

## Status payload the held god upgrades (SD-06 god_status: Клеймо бога, Закалка
## в стихии) put on a forge hit of kind `on` ("fin_shot", "charged", "deflect"):
## the wrath_status (gods.json) of the god in the row's slot at its amount.
## {} when none applies. Pure apart from the gods table.
func forge_god_payload(on: String, tune: Dictionary) -> Dictionary:
	var p := {}
	for id in forge:
		var gs: Variant = forge_row(id).get("god_status", {})
		if not gs is Dictionary or not on in ((gs as Dictionary).get("on", []) as Array):
			continue
		var g := slot_god(String((gs as Dictionary).get("slot", "strike")))
		if g == "" or g == "rod":
			continue
		var st := String((Tune.table("gods").get(g, {}) as Dictionary).get("wrath_status", ""))
		_add_status(p, st, float((gs as Dictionary).get("amount", 1.0)), tune)
	return p

## Sum of numeric key `key` over the held upgrades of any family (fin_fill, SD-06).
func forge_sum(key: String) -> float:
	var s := 0.0
	for id in forge:
		s += float(forge_row(id).get(key, 0.0))
	return s

## Upgrades working with `family` now ("any" ones always).
func forge_active(family: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in forge:
		var r := forge_row(id)
		if String(r.get("family", "")) in ["any", family]:
			out.append(r)
	return out

## Product of numeric hook `key` over the active upgrades.
func forge_mult(family: String, key: String) -> float:
	var m := 1.0
	for r in forge_active(family):
		if r.get(key) is float or r.get(key) is int:
			m *= float(r[key])
	return m

## The dictionary hook `key` of the last active upgrade having it ({} = none).
func forge_hook(family: String, key: String) -> Dictionary:
	var out := {}
	for r in forge_active(family):
		if r.get(key) is Dictionary:
			out = r[key]
	return out

## Untaken upgrades for a weapon of `family`: {fam: [...], any: [...]}, sorted.
## `paid` = the paid third reforge (С-4) is being offered (forge_row_ok).
func forge_pool(family: String, paid: bool = false) -> Dictionary:
	var fam: Array[String] = []
	var any: Array[String] = []
	for id: String in forge_table:
		if id in forge or not forge_row_ok(forge_row(id), paid):
			continue
		var f := String(forge_row(id).get("family", ""))
		if f == family:
			fam.append(id)
		elif f == "any":
			any.append(id)
	fam.sort()
	any.sort()
	return { "fam": fam, "any": any }

## The strike body `body` of a `family` weapon with the active upgrades applied
## (swing, damage steps, extra step, reach, lunge, arc, finisher knockback,
## stun, quake). Cached per family and upgrade count; `floor` = swing_floor.
func forged_body(body: Dictionary, family: String, floor: float = 0.09) -> Dictionary:
	var act := forge_active(family)
	if act.is_empty():
		return body
	var key := "%s|%d" % [family, forge.size()]
	if _body_cache.has(key) and _body_cache[key + "#src"] == body.hash():
		return _body_cache[key]
	var b := body.duplicate(true)
	var times: Array = b.get("times", [0.3])
	var mult: Array = b.get("mult", [1.0])
	for r in act:
		if r.has("times"):
			times = (r.times as Array).duplicate()
		if r.has("mult"):
			mult = (r.mult as Array).duplicate()
	for r in act:
		var st: Dictionary = r.get("step_set", {})
		for k: String in st:
			var i := int(k) - 1
			if i >= 0 and i < mult.size():
				mult[i] = float(st[k])
		var ex: Dictionary = r.get("extra_step", {})
		if not ex.is_empty():
			times.append(float(ex.get("time", 0.3)))
			mult.append(float(ex.get("mult", 1.5)))
			if bool(ex.get("both", false)):
				b["fin_both"] = true
		if r.has("fin_time") and not times.is_empty():
			times[-1] = float(times[-1]) * float(r.fin_time)
		if r.has("fin_mult_set") and not mult.is_empty():
			mult[-1] = float(r.fin_mult_set)
	var swing := forge_mult(family, "swing")
	var dmg := forge_mult(family, "dmg")
	var step := forge_mult(family, "step_dmg")
	var fin := forge_mult(family, "fin_dmg")
	for i in times.size():
		times[i] = maxf(floor, float(times[i]) / swing)
	for i in mult.size():
		mult[i] = float(mult[i]) * dmg * (fin if i == mult.size() - 1 else step)
	b["times"] = times
	b["mult"] = mult
	b["reach"] = float(b.get("reach", 78.0)) * forge_mult(family, "reach")
	b["lunge"] = float(b.get("lunge", 100.0)) * forge_mult(family, "lunge")
	for r in act:
		if r.has("arc_deg"):
			b["arc_deg"] = float(r.arc_deg)
		if r.has("stun") and not r.get("stun") is Dictionary:
			b["fin_stun"] = maxf(float(b.get("fin_stun", 0.0)), float(r.stun))
	b["fin_kb_x"] = forge_mult(family, "fin_kb")
	var q: Dictionary = forge_hook(family, "quake")
	if b.has("quake") and not q.is_empty():
		var bq: Dictionary = (b.quake as Dictionary).duplicate()
		bq["r"] = float(bq.get("r", 200)) * float(q.get("r", 1.0))
		bq["k"] = float(bq.get("k", 0.6)) * float(q.get("k", 1.0))
		b["quake"] = bq
	_body_cache[key] = b
	_body_cache[key + "#src"] = body.hash()
	return b

## Knockback multiplier of the rune in `slot` (Stribog), 1 otherwise.
func kb_mult(slot: String) -> float:
	var id: String = slots.get(slot, "")
	return value(id, "kb", 1.0) if id != "" else 1.0

## Short text of the build for the HUD: slot names with level dots.
func hud_text() -> String:
	var parts: PackedStringArray = []
	for s in SINGLE_SLOTS:
		var id: String = slots[s]
		if s == "aura" and id == "":
			continue
		parts.append("%s: %s" % [Loc.t(SLOT_LABEL[s]), "—" if id == "" else "%s %s" % [Loc.t(String(row(id).get("name", id))), "●".repeat(level(id))]])
	if not passives.is_empty() or not duos.is_empty():
		var extra: PackedStringArray = []
		for id in passives + duos + legends:
			extra.append(Loc.t(String(row(id).get("name", id))))
		parts.append(Loc.t("Свойства: %s") % ", ".join(extra))
	return "   ".join(parts)
