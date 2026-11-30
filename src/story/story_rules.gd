## Story memory and line picking outside the base (design/narrative/
## prologue-and-endings.md §1-2, §7; dialogue/bosses.md §0, gods.md §0, hero.md;
## living-world.md §1.2). Pure logic over MetaState / RunState dictionaries and
## the dialogue.json arrays boss_lines, god_lines, hero_lines:
## - run events (rune_first, duo_first, weapon_found, needle_found, koschei_fled)
##   collect in RunState.story_ev and become fresh base events at endRun;
## - base events (embers_spent) wait in meta.story.pending for the next visit;
## - death_streak lives in meta.story.death_streak (save field);
## - choices set one flag forever (§7 table);
## - every finished run leaves a short entry in meta.story.history.
class_name StoryRules
extends RefCounted

## §7: choice id -> option -> flag it sets for good.
const CHOICES: Dictionary = {
	"potap_confess": { "forgive": "potap_forgiven", "silent": "potap_silent" },
	"ofenya_confess": { "tell": "ofenya_told", "keep": "ofenya_kept" },
	"gor_choice": { "free": "gorynych_freed", "kill": "gorynych_killed" },
	"ending": { "cross": "ending_crossed", "stay": "ending_stayed" },
}

# ---------------- events ----------------

## A rune was taken in the run (Events.rune_taken). `god` "" for duos; `slot`
## "duo" counts a union. Appends rune_first (first rune of that god in the save)
## and duo_first (n = distinct unions taken so far) to `run_ev`.
static func note_rune(meta: MetaState, run_ev: Array, id: String, god: String, slot: String) -> void:
	var st := meta.story
	if god != "" and not (st.gods_seen as Dictionary).has(god):
		st.gods_seen[god] = true
		run_ev.append({ "event": "rune_first", "god": god })
	if slot == "duo" and not (st.duos_seen as Dictionary).has(id):
		st.duos_seen[id] = true
		run_ev.append({ "event": "duo_first", "n": (st.duos_seen as Dictionary).size() })

## A weapon dropped for the hero: weapon_found with n = weapons found in the save.
static func note_weapon(meta: MetaState, run_ev: Array, id: String) -> void:
	meta.story.weapons_found = int(meta.story.weapons_found) + 1
	# late-weapons-prices.md §3.4: drops per kind, the Перековка «found» gate.
	var af: Dictionary = meta.story.get("arms_found", {}) if meta.story.get("arms_found") is Dictionary else {}
	af[id] = int(af.get(id, 0)) + 1
	meta.story["arms_found"] = af
	run_ev.append({ "event": "weapon_found", "n": int(meta.story.weapons_found), "weapon": id })

## The needle of Кощей was broken and he fell (RunDirector._on_enemy_killed on a
## KoscheiBoss with needle_broken, redesign Н-1): needle_found, n = needles in the save.
static func note_needle(meta: MetaState, run_ev: Array) -> void:
	meta.story.needles = int(meta.story.needles) + 1
	run_ev.append({ "event": "needle_found", "n": int(meta.story.needles) })

## Кощей outlived the chain of phase 2 `koschei_fled_cycles` times on a Навий
## виток (KoscheiBoss.note_lapse, narrative N-4 option Б): koschei_fled once per
## run, n = such runs in the save. Пряха answers it at the base.
static func note_koschei_fled(meta: MetaState, run_ev: Array) -> void:
	for e: Dictionary in run_ev:
		if String(e.get("event", "")) == "koschei_fled":
			return
	meta.story.koschei_fled = int(meta.story.get("koschei_fled", 0)) + 1
	run_ev.append({ "event": "koschei_fled", "n": int(meta.story.koschei_fled) })

## Embers were spent at the base: the event waits for the next visit.
static func note_embers_spent(meta: MetaState, amount: int) -> void:
	if amount <= 0:
		return
	meta.story.embers_spent = int(meta.story.embers_spent) + 1
	meta.story.embers_spent_total = int(meta.story.embers_spent_total) + amount
	(meta.story.pending as Array).append({ "event": "embers_spent", "n": int(meta.story.embers_spent) })

## endRun part of the story (call after DialogueRules.record_run, which set
## fresh and counted the win): adds the run's events, the waiting base events,
## death_streak (deaths in a row with no boss beaten) and the history entry. `run` is RunState.to_dict(). Returns the fresh list.
static func record_run(meta: MetaState, outcome: String, run: Dictionary, max_history: int = 20) -> Array:
	var st := meta.story
	var ev: Array = st.fresh
	ev.append_array(run.get("story_ev", []))
	ev.append_array(st.pending)
	st.pending = []
	var beat := int(run.get("bosses", 0)) > 0
	if outcome == "dead" and not beat:
		st.death_streak = int(st.death_streak) + 1
		ev.append({ "event": "death_streak", "n": int(st.death_streak) })
	elif outcome != "quit":
		st.death_streak = 0
	var hist: Array = st.history
	hist.append({ "run": meta.runs, "outcome": outcome, "tier": int(run.get("tier", 1)),
		"killer": String(run.get("killer_id", "")), "wins": meta.wins,
		"events": ev.map(func(e: Dictionary) -> String: return String(e.event)) })
	while hist.size() > max_history:
		hist.pop_front()
	# the cap of DialogueRules.record_run again: story_ev / pending came after it (review2 logic B15)
	st.fresh = DialogueRules.trim_fresh(ev, int(Tune.f("story_fresh_max")))
	return st.fresh

## Sets the flag of `choice` / `option` (§7). False when the pair is unknown.
static func choose(meta: MetaState, choice: String, option: String) -> bool:
	var flag := String((CHOICES.get(choice, {}) as Dictionary).get(option, ""))
	if flag == "":
		return false
	meta.story.flags[flag] = true
	meta.story.said["choice:" + choice] = true
	return true

## True when the choice was already made.
static func chosen(meta: MetaState, choice: String) -> bool:
	return meta.story.said.has("choice:" + choice)

## Buttons of the Змей's choice when its line has no `options`
## [{label, key}] of its own: «Порвать цепь» frees him, «Добить» kills him.
const GOR_CHOICE_OPTIONS: Array = [{ "label": "Порвать цепь", "key": "free" }, { "label": "Добить", "key": "kill" }]
## The Змей's words over the choice when the bank has no "choice" line whose
## gate holds (neutral: names neither outcome).
const GOR_CHOICE_FALLBACK := "Цепь в мосту. Три головы ждут, что ты сделаешь."

## The Горыныч choice (CHOICES gor_choice) offered at his defeat in the lair:
## {ru, id, options: [{label, key}]} when it is due — the 4th win is scored
## (flag won_4) and neither gorynych_freed nor gorynych_killed is set (nor the
## choice made) — else {}. The words are the bank's moment "choice" line of
## gorynych whose gate holds (dialogue.json gor_choice), else
## GOR_CHOICE_FALLBACK; its `options` [{id, ru}] become the buttons {label, key}. Pure over meta.
static func gor_choice_offer(meta: MetaState, bank: Array, kills: int) -> Dictionary:
	var fl: Dictionary = meta.story.flags
	if chosen(meta, "gor_choice") or not fl.has("won_4") or fl.has("gorynych_freed") or fl.has("gorynych_killed"):
		return {}
	var l := boss_line(bank, "gorynych", "choice", boss_ctx(meta, "gorynych", kills))
	var opts: Array = []
	# dialogue.json options are [{id: free|kill, ru: button}]; normalised to {label, key}
	for o: Variant in (l.get("options", []) if l.get("options") is Array else []):
		if o is Dictionary:
			var d: Dictionary = o
			opts.append({ "label": String(d.get("ru", d.get("label", ""))), "key": String(d.get("id", d.get("key", ""))) })
	if opts.size() < 2:
		opts = GOR_CHOICE_OPTIONS.duplicate(true)
	return { "id": String(l.get("id", "")), "ru": String(l.get("ru", GOR_CHOICE_FALLBACK)), "options": opts,
		"parts": l.get("parts", []) if l.get("parts") is Array else [] }

# ---------------- chorus (r4 ТЗ-WR-01) ----------------

## The chorus settings of dialogue.json: {names: head_names, colours:
## head_colours, chorus: {part_gap_s, choice_max_lines}}.
static func chorus_cfg() -> Dictionary:
	var d := Tune.table("dialogue")
	return { "names": d.get("head_names", {}), "colours": d.get("head_colours", {}), "chorus": d.get("chorus", {}) }

## Seconds one part of a chorus line stays up in a fight (chorus.part_gap_s).
static func chorus_gap(cfg: Dictionary) -> float:
	return float((cfg.get("chorus", {}) as Dictionary).get("part_gap_s", 1.6))

## The parts of a multi-head line [{head, name, text, colour}], each text and
## head name through Loc.key; [] for a line without `parts`. Pure over `cfg`
## (chorus_cfg()). Example: a row {parts: [{head: "mid", ru: "Ты."}]} ->
## [{head: "mid", name: "Средняя голова", text: "Ты.", colour: #FFB04A}].
static func chorus_parts(l: Dictionary, cfg: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ps: Variant = l.get("parts")
	if not ps is Array:
		return out
	var names: Dictionary = cfg.get("names", {})
	var cols: Dictionary = cfg.get("colours", {})
	for p: Variant in ps:
		if not p is Dictionary:
			continue
		var head := String((p as Dictionary).get("head", "mid"))
		var nr: Variant = names.get(head, {})
		var nm := head
		if nr is Dictionary:
			nm = Loc.key(String((nr as Dictionary).get("text", "")), String((nr as Dictionary).get("ru", head)))
		out.append({ "head": head, "name": nm,
			"text": Loc.key(String((p as Dictionary).get("text", "")), String((p as Dictionary).get("ru", ""))),
			"colour": Color(String(cols.get(head, "#FFC94A"))) })
	return out

## The `ru` a chorus row must carry: the Russian of its parts joined by spaces
## (logs and readers that know no parts). Pure.
static func chorus_join(l: Dictionary) -> String:
	var bits: PackedStringArray = []
	for p: Variant in (l.get("parts", []) if l.get("parts") is Array else []):
		if p is Dictionary:
			bits.append(String((p as Dictionary).get("ru", "")))
	return " ".join(bits)

## A fight banner line of one part: «Средняя голова: Ты.» Pure.
static func chorus_banner(part: Dictionary) -> String:
	return "%s: %s" % [String(part.get("name", "")), String(part.get("text", ""))]

## The key of option `i` of the choice `opts` ([{label, key}]); "" when no
## option was picked (i < 0 or out of range: the box was closed without a
## button — review2 logic B5: that used to record «Порвать цепь» for good). Pure.
static func gor_choice_key(opts: Array, i: int) -> String:
	if i < 0 or i >= opts.size():
		return ""
	return String((opts[i] as Dictionary).get("key", ""))

## The Змей's answer after the choice `key` ("free" / "kill"): the bank's
## gorynych line of moment "choice_<key>" whose gate holds (flags are already
## set), {} when the bank has none.
static func gor_choice_answer(meta: MetaState, bank: Array, key: String, kills: int) -> Dictionary:
	return boss_line(bank, "gorynych", "choice_" + key, boss_ctx(meta, "gorynych", kills))

# ---------------- boss lines ----------------

## Context of a boss line: kills (beaten before this fight), deaths to it, ash
## (Пепел level, 0 until it exists), needle, flags, said.
static func boss_ctx(meta: MetaState, boss: String, kills: int, needle: bool = false) -> Dictionary:
	return { "kills": kills, "deaths": int((meta.story.deaths_by as Dictionary).get(boss, 0)),
		"ash": int(meta.story.get("ash", 0)), "needle": needle, "flags": meta.story.flags, "said": meta.story.said,
		"meta": meta }

## Rank of a `once` boss line gated by a виток (when navi_min / navi_max /
## navi_reached_min) that sets no `priority` of its own: the story-layer
## secrets of navi_boss_lines.json (Кощей «мать звала меня кощеем», «Дуб
## треснул», Кикимора «Бери. Пусть идёт»...) win over the more specific
## repeatable lines of dialogue.json whenever their gate holds (review logic #1-2).
const NAVI_SECRET_PRIORITY := 1

## The rank boss_line() sorts by first: the line's `priority` when set, else
## NAVI_SECRET_PRIORITY for a once line gated by a виток, else 0. Pure.
static func boss_priority(l: Dictionary) -> int:
	if l.has("priority"):
		return int(l.priority)
	var w: Dictionary = l.get("when", {})
	if bool(l.get("once", false)) and (w.has("navi_min") or w.has("navi_max") or w.has("navi_reached_min")):
		return NAVI_SECRET_PRIORITY
	return 0

## bosses.md §0: the line of `boss` for `moment` (intro, hero_death, defeat,
## choice, navi_stage): of the lines whose `when` holds, the highest
## boss_priority (a `priority` field, or the виток-gated once secrets), then
## the most specific (most fields), then `once` before repeat, then file order.
## {} when none.
static func boss_line(bank: Array, boss: String, moment: String, ctx: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_key: Array = []
	for i in bank.size():
		var l: Dictionary = bank[i]
		if String(l.get("boss", "")) != boss or String(l.get("moment", "")) != moment:
			continue
		if not boss_when_ok(l, ctx):
			continue
		var key := [boss_priority(l), (l.get("when", {}) as Dictionary).size(), 1 if bool(l.get("once", false)) else 0, -i]
		if best_key.is_empty() or _greater(key, best_key):
			best = l
			best_key = key
	return best

## True when `line`'s `when` holds for `ctx` and a once line was not said.
static func boss_when_ok(line: Dictionary, ctx: Dictionary) -> bool:
	if bool(line.get("once", false)) and (ctx.get("said", {}) as Dictionary).has(line.id):
		return false
	var w: Dictionary = line.get("when", {})
	var kills := int(ctx.get("kills", 0))
	var deaths := int(ctx.get("deaths", 0))
	if kills < int(w.get("kills_min", 0)) or (w.has("kills_max") and kills > int(w.kills_max)):
		return false
	if deaths < int(w.get("deaths_min", 0)) or (w.has("deaths_max") and deaths > int(w.deaths_max)):
		return false
	if int(ctx.get("ash", 0)) < int(w.get("ash_min", 0)):
		return false
	if w.has("needle") and bool(w.needle) != bool(ctx.get("needle", false)):
		return false
	if ctx.get("meta") is MetaState and not NaviStory.when_ok(w, ctx.meta):
		return false
	var flags: Dictionary = ctx.get("flags", {})
	for f: String in w.get("flags_all", []):
		if not flags.has(f):
			return false
	for f: String in w.get("flags_none", []):
		if flags.has(f):
			return false
	return true

# ---------------- god lines ----------------

## gods.md §0 and the offer: the line a god says over the rune offer.
## ctx: seen (offers of this god before), union (partner god of a union card in
## the offer, "" if none), recent (ids said lately), roll (0..1).
## First time: the god's first line (the bible sample). A union card: the
## partner god answers from its pool. Repeat: a random line of the pool that is
## not in `recent` (the last 3). {} when the pool is empty.
static func god_line(bank: Array, god: String, ctx: Dictionary) -> Dictionary:
	var speaker := god
	var union := String(ctx.get("union", ""))
	if union != "" and union != god:
		speaker = union
	var pool: Array = bank.filter(func(l: Dictionary) -> bool: return String(l.get("god", "")) == speaker and not l.has("kind"))
	if pool.is_empty():
		return {}
	if speaker == god and int(ctx.get("seen", 0)) <= 0:
		return pool[0]
	var recent: Array = ctx.get("recent", [])
	var fresh: Array = pool.filter(func(l: Dictionary) -> bool: return not recent.has(l.id))
	if fresh.is_empty():
		fresh = pool
	var i := clampi(int(floorf(float(ctx.get("roll", 0.0)) * fresh.size())), 0, fresh.size() - 1)
	return fresh[i]

# ---------------- the gods as a family (redesign-plan Н-6) ----------------

## Family line kinds of god_lines (a plain line has no "kind").
const FAMILY_KINDS: Array[String] = ["refused_n", "union_with", "nedolya", "rival_taken"]

## Н-6: the family line `god` says over its offer, {} when none fits. Kinds, in
## this order: refused_n (the hero took another god's card at this god's
## doors at least `n` times; once per save, the largest n), union_with (a union
## card with god `with` is shown: the partner speaks), nedolya (Мокошь, while
## Недоля's curse holds; `roll` < chance), rival_taken (the hero holds runes of
## a god of `rival`, or of all of them with "rival_all": true; `roll` < chance).
## ctx: held (gods with runes), union, refused (count for `god`), curse (bool),
## said, recent, roll (0..1), chance. Lines in `recent` rest.
static func family_line(bank: Array, god: String, ctx: Dictionary) -> Dictionary:
	var said: Dictionary = ctx.get("said", {})
	var recent: Array = ctx.get("recent", [])
	var held: Array = ctx.get("held", [])
	var union := String(ctx.get("union", ""))
	var roll := float(ctx.get("roll", 1.0))
	var chance := float(ctx.get("chance", 0.5))
	var best: Dictionary = {}
	for l: Dictionary in bank:
		if String(l.get("kind", "")) == "refused_n" and String(l.get("god", "")) == god \
				and int(ctx.get("refused", 0)) >= int(l.get("n", 1)) and not said.has("god:" + String(l.id)) \
				and (best.is_empty() or int(l.get("n", 1)) > int(best.get("n", 1))):
			best = l
	if not best.is_empty():
		return best
	var pick := func(kind: String, ok: Callable) -> Array:
		return bank.filter(func(l: Dictionary) -> bool: return String(l.get("kind", "")) == kind and ok.call(l))
	var lists: Array = []
	if union != "" and union != god:
		lists.append(pick.call("union_with", func(l: Dictionary) -> bool:
			return String(l.get("god", "")) == union and String(l.get("with", "")) == god))
	if roll < chance:
		if bool(ctx.get("curse", false)):
			lists.append(pick.call("nedolya", func(l: Dictionary) -> bool: return String(l.get("god", "")) == god))
		lists.append(pick.call("rival_taken", func(l: Dictionary) -> bool:
			return String(l.get("god", "")) == god and rival_held(l, held)))
	for pool: Array in lists:
		if pool.is_empty():
			continue
		var fresh: Array = pool.filter(func(l: Dictionary) -> bool: return not recent.has(l.id))
		if fresh.is_empty():
			fresh = pool
		return fresh[clampi(int(floorf(roll / maxf(chance, 0.001) * fresh.size())) if roll < chance else 0, 0, fresh.size() - 1)]
	return {}

## True when the hero holds the line's rival gods: any of `rival`, or all of
## them when "rival_all" is true.
static func rival_held(line: Dictionary, held: Array) -> bool:
	var rv: Array = line.get("rival", [])
	if rv.is_empty():
		return false
	if bool(line.get("rival_all", false)):
		return rv.all(func(g: Variant) -> bool: return held.has(String(g)))
	return rv.any(func(g: Variant) -> bool: return held.has(String(g)))

## Н-6: a card was taken at `door_god`'s door. Taking a card of another god (a
## Rod rune, «Передышка», a partner's union does not count) adds a refusal for
## `door_god` in meta.story.god_refused. Returns the new count.
static func note_god_pick(meta: MetaState, door_god: String, taken_god: String, slot: String) -> int:
	if door_god == "" or door_god == "rod" or slot == "duo" or taken_god == door_god:
		return int((meta.story.get("god_refused", {}) as Dictionary).get(door_god, 0))
	var r: Dictionary = meta.story.get("god_refused", {})
	r[door_god] = int(r.get(door_god, 0)) + 1
	meta.story["god_refused"] = r
	return int(r[door_god])

## A family line was said: refused_n lines are once per save.
static func note_family_line(meta: MetaState, line: Dictionary) -> void:
	if String(line.get("kind", "")) == "refused_n":
		meta.story.said["god:" + String(line.id)] = true

## Records a god line: offers seen per god and the last `keep` ids.
static func note_god_line(meta: MetaState, god: String, line: Dictionary, keep: int = 3) -> void:
	var st := meta.story
	st.god_seen[god] = int((st.god_seen as Dictionary).get(god, 0)) + 1
	if line.is_empty():
		return
	var rec: Array = st.god_recent
	rec.append(String(line.id))
	while rec.size() > keep:
		rec.pop_front()

# ---------------- hero lines ----------------

## The hero line bank: dialogue.json hero_lines, then the story layers'
## (navi_lines.json hero_lines; ids never clash, file order = preference).
static func hero_bank() -> Array:
	var bank: Array = (Tune.table("dialogue").get("hero_lines", []) as Array).duplicate()
	bank.append_array(NaviStory.hero_lines())
	return bank

## The boss line bank: dialogue.json boss_lines, then the story layers'
## (navi_boss_lines.json: moment navi_stage, the secrets' defeat / hero_death).
static func boss_bank() -> Array:
	var bank: Array = (Tune.table("dialogue").get("boss_lines", []) as Array).duplicate()
	bank.append_array(NaviStory.boss_lines())
	return bank

## hero.md: the hero's line after `key` (an NPC line id, "first_visit:dolya",
## "death_streak", "prologue:old_man", "scene:first_win:2.4"...). `after` may hold
## several keys split by "|". Each line once per save except death_streak.
static func hero_line(bank: Array, key: String, said: Dictionary) -> Dictionary:
	for l: Dictionary in bank:
		var keys := String(l.get("after", "")).split("|")
		if not key in keys:
			continue
		if key != "death_streak" and said.has("hero:" + String(l.id)):
			return {}
		return l
	return {}

## Remembers a hero line as said.
static func note_hero_line(meta: MetaState, line: Dictionary) -> void:
	if not line.is_empty():
		meta.story.said["hero:" + String(line.id)] = true

static func _greater(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] != b[i]:
			return a[i] > b[i]
	return false

# ---------------- death as a scene (fix-plan P1-13) ----------------

## Доля's line for the red thread: of `pool` (dialogue.json death_pull_lines),
## the lines naming `killer` if any, else those of `location`, else the plain
## ones; `turn` (runs so far) rotates among them. {} when the pool is empty.
static func death_pull_line(pool: Array, location: String, killer: String, turn: int) -> Dictionary:
	var by_killer: Array = []
	var by_loc: Array = []
	var plain: Array = []
	for l: Dictionary in pool:
		if l.has("killer"):
			if String(l.killer) == killer:
				by_killer.append(l)
		elif l.has("location"):
			if String(l.location) == location:
				by_loc.append(l)
		else:
			plain.append(l)
	var pick: Array = by_killer if not by_killer.is_empty() else (by_loc if not by_loc.is_empty() else plain)
	return pick[posmod(turn, pick.size())] if not pick.is_empty() else {}

# ---------------- found lore and the codex (fix-plan P1-14) ----------------

## Unread lore lines (dialogue.json lore_lines) of `location` whose `when`
## (title_min / title_max) holds for armor title `title`, in file order.
static func lore_pool(lines: Array, location: String, said: Dictionary, title: int) -> Array:
	var out: Array = []
	for l: Dictionary in lines:
		if String(l.get("location", "")) != location or said.has(String(l.id)):
			continue
		var w: Dictionary = l.get("when", {})
		if title < int(w.get("title_min", -1)) or (w.has("title_max") and title > int(w.title_max)):
			continue
		out.append(l)
	return out

## A lore line was read: it is said (never offered again) and in the codex.
static func note_lore(meta: MetaState, id: String) -> void:
	meta.story.said[id] = true

## An enemy of `kind` was killed: counted for the codex (story.met).
static func note_kill(meta: MetaState, kind: String) -> void:
	var met: Dictionary = meta.story.get("met", {})
	met[kind] = int(met.get(kind, 0)) + 1
	meta.story["met"] = met

## The codex place key of tier `tier` (dialogue.json "locations": "5" -> kingdom),
## "" when the table has none. RunDirector notes it on entering every room and
## level of the tier, so the codex «Места» page reaches 5/5 in tier 5. Pure.
static func place_of_tier(tier: int, dialogue: Dictionary) -> String:
	return String((dialogue.get("locations", {}) as Dictionary).get(str(tier), ""))

## The hero entered location `location`: it opens in the codex.
static func note_place(meta: MetaState, location: String) -> void:
	var pl: Dictionary = meta.story.get("places", {})
	pl[location] = true
	meta.story["places"] = pl

## A death in `location` pulls the next thread of it (k = 1..max_k) into the codex.
static func note_thread(meta: MetaState, location: String, max_k: int) -> int:
	var th: Dictionary = meta.story.get("threads", {})
	var k := mini(int(th.get(location, 0)) + 1, max_k)
	th[location] = k
	meta.story["threads"] = th
	return k

## ТЗ N-2 (no ceiling on threads): a death to `killer` in `location` counts
## the pair in meta.story.threads_k ({"swamp:kikimora": n}) and opens every
## killer thread of thread_lines (rows with `killer`) of that pair whose `n` the
## count reached. Returns the ids opened by this death. Nothing for an empty
## location or killer.
static func note_killer_thread(meta: MetaState, location: String, killer: String, lines: Array) -> Array[String]:
	var out: Array[String] = []
	if location == "" or killer == "":
		return out
	var tk: Dictionary = meta.story.get("threads_k", {}) if meta.story.get("threads_k") is Dictionary else {}
	var key := location + ":" + killer
	var n := int(tk.get(key, 0)) + 1
	tk[key] = n
	meta.story["threads_k"] = tk
	for l: Dictionary in lines:
		if String(l.get("location", "")) == location and String(l.get("killer", "")) == killer and int(l.get("n", 1)) == n:
			out.append(String(l.id))
	return out

## True when thread line `l` (dialogue.json thread_lines) is open on story `st`:
## a place thread (no `killer`) when story.threads[location] >= its k, a killer
## thread when story.threads_k["location:killer"] >= its n. Pure.
static func thread_open(st: Dictionary, l: Dictionary) -> bool:
	var loc := String(l.get("location", ""))
	if l.has("killer"):
		var tk: Dictionary = st.get("threads_k", {}) if st.get("threads_k") is Dictionary else {}
		return int(tk.get(loc + ":" + String(l.killer), 0)) >= int(l.get("n", 1))
	var th: Dictionary = st.get("threads", {}) if st.get("threads") is Dictionary else {}
	return int(th.get(loc, 0)) >= int(l.get("k", 1))

## ТЗ N-6: Пряха's answer under a find (dialogue.json lore_lines row with
## `answers` = a thread id and `answer` {text, ru}): its ru when the find was
## read (story.said) and that thread is open, else "". Pure over `st`.
static func lore_answer(st: Dictionary, lore: Dictionary, threads: Array) -> String:
	var tid := String(lore.get("answers", ""))
	if tid == "" or not (st.get("said", {}) as Dictionary).has(String(lore.get("id", ""))):
		return ""
	for l: Dictionary in threads:
		if String(l.get("id", "")) == tid:
			return String((lore.get("answer", {}) as Dictionary).get("ru", "")) if thread_open(st, l) else ""
	return ""

# ---------------- main line scenes (redesign Н-1) ----------------

## prologue-and-endings §2-4: the story scenes a won run plays, in order.
## `wins_before` = meta.wins before this win, `needle` = the needle was broken
## this run, `flags` = meta.story.flags, `trig` = scenes.json "triggers"
## (truth_wins_min, ending_wins_min). First win: koschei_first then first_win
## (end of act I). A needle win with wins_before >= ending_wins_min and no
## finale_seen: the true end «bridge_whole» (its own ending and epilogue_base
## follow inside it), after koschei_truth if that was never seen. A needle win
## with wins_before >= truth_wins_min: koschei_truth once. Otherwise none.
static func win_scenes(wins_before: int, needle: bool, flags: Dictionary, trig: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if wins_before <= 0:
		out.append_array(["koschei_first", "first_win"])
		return out
	if not needle or flags.has("finale_seen"):
		return out
	var truth_ok := wins_before >= int(trig.get("truth_wins_min", 1)) and not flags.has("koschei_truth_seen")
	if wins_before >= int(trig.get("ending_wins_min", 4)):
		if truth_ok:
			out.append("koschei_truth")
		out.append("bridge_whole")
	elif truth_ok:
		out.append("koschei_truth")
	return out

## True when a scene step's optional `if` holds: flags_all / flags_none against
## `flags`, `needle` (bool) against `needle`. A step without `if` always plays.
static func step_ok(step: Dictionary, flags: Dictionary, needle: bool = false) -> bool:
	var w: Dictionary = step.get("if", {})
	for f: String in w.get("flags_all", []):
		if not flags.has(f):
			return false
	for f: String in w.get("flags_none", []):
		if flags.has(f):
			return false
	if w.has("needle") and bool(w.needle) != needle:
		return false
	return true
