## Сюжет слоями по виткам (design/narrative/story-layers.md): the layered base
## lines (assets/data/navi_lines.json), boss stage lines
## (assets/data/navi_boss_lines.json) and the major scenes
## (assets/data/navi_scenes.json), plus the `when` keys they add to the
## dialogue rules: navi_min / navi_max (picked виток), navi_reached_min (highest
## opened виток), wins_min / wins_max (meta.wins), hosts_min (mini-bosses beaten,
## meta extra "hosts"). Pure logic over MetaState and the tables.
class_name NaviStory
extends RefCounted

## Base NPC lines of the layers (dialogue.json `lines` shape).
static func lines() -> Array:
	return Tune.table("navi_lines").get("lines", [])

## Boss lines of the layers (dialogue.json `boss_lines` shape).
static func boss_lines() -> Array:
	return Tune.table("navi_boss_lines").get("boss_lines", [])

## Clear count of the save's «Деды» (story.true_end_wins, written by
## mark_seen); an older save that saw it before the field existed: 20.
const TRUE_END_WINS_DEFAULT := 20

## The run-summary line of a clear after the true ending (navi_lines.json
## epilogue_lines, story-layers §6.1): with flag nv_true_end and `wins` past the
## clear of «Деды» (`true_end_wins`, the clear it played on) the rotation
## epilogue_lines[(wins - true_end_wins - 1) % size]; "" otherwise — so the
## rotation starts at the first line for a player who got there late (review
## logic #17), and the «Деды» clear itself shows no post-game line.
static func epilogue_line(wins: int, flags: Dictionary, true_end_wins: int = TRUE_END_WINS_DEFAULT) -> String:
	var epi: Array = Tune.table("navi_lines").get("epilogue_lines", [])
	if epi.is_empty() or not flags.has("nv_true_end") or wins <= true_end_wins:
		return ""
	return String((epi[(wins - true_end_wins - 1) % epi.size()] as Dictionary).get("ru", ""))

## The run-summary one-liner of a win (review canon #10, logic #28/#29): the
## line of the виток the run CONQUERED (`s.navi_before`), shown only on the
## win that opened a new виток (no repeats for a player who went back down) and
## only once the scene of that виток has played (summary_scene), so the line
## recaps a scene instead of giving it away. On the «Деды» clear: the line of
## the last виток (navi_after) as the closing line; after it the epilogue
## rotation. `s` = Game.end_run summary. "" when nothing fits. Pure.
## (Game.end_run shows it through summary_settle, which keeps a line whose
## scene lagged for a later win.)
static func summary_for(s: Dictionary) -> String:
	if String(s.get("outcome", "")) != "win":
		return ""
	var bank: Dictionary = s.get("bank_after", {}) if s.get("bank_after") is Dictionary else {}
	var st: Dictionary = bank.get("story", {}) if bank.get("story") is Dictionary else {}
	var flags: Dictionary = st.get("flags", {}) if st.get("flags") is Dictionary else {}
	var wins := int(bank.get("wins", 0))
	var te := int(st.get("true_end_wins", TRUE_END_WINS_DEFAULT))
	if flags.has("nv_true_end"):
		if wins > te:
			return epilogue_line(wins, flags, te)
		if wins == te:
			# the виток the «Деды» clear conquered (19 for most: «Посмотрел вниз…»; review2 canon B3)
			var last := int(s.get("navi_before", 0))
			var cl := summary_line(last)
			return "Виток %d. %s" % [last, cl] if cl != "" else ""
	var mx := int(s.get("navi_max_after", 0))
	if mx <= int(s.get("navi_max_before", mx)):
		return ""
	var n := int(s.get("navi_before", 0))
	var l := summary_line(n)
	if l == "":
		return ""
	var sc := summary_scene(n, Tune.table("navi_lines"), Tune.table("navi_scenes"))
	var seen: Dictionary = st.get("navi_scenes", {}) if st.get("navi_scenes") is Dictionary else {}
	if sc != "" and not seen.has(sc):
		return ""
	return "Виток %d. %s" % [n, l]

## The summary line of this end of run, settled into `meta` (review2 logic
## B12): summary_for over the save as it is now; when the win opened a new
## виток but the scene of the виток conquered has not played yet, its number
## waits in story.sum_pending and its line shows on a later win once the scene
## has played (a player whose base visits lag lost most of them). A shown line
## clears the waiting one. `s` = the Game.end_run summary so far.
static func summary_settle(meta: MetaState, s: Dictionary) -> String:
	if String(s.get("outcome", "")) != "win":
		return ""
	var st := meta.story
	var view := s.duplicate()
	view["bank_after"] = { "wins": meta.wins, "story": st }
	var line := summary_for(view)
	if line != "" or (st.flags as Dictionary).has("nv_true_end"):
		st.erase("sum_pending")
		return line
	var n := int(s.get("navi_before", 0))
	var ready := ""
	if st.has("sum_pending"):
		var p := int(st.sum_pending)
		var sc := summary_scene(p, Tune.table("navi_lines"), Tune.table("navi_scenes"))
		if sc == "" or (st.get("navi_scenes", {}) as Dictionary).has(sc):
			st.erase("sum_pending")
			ready = "Виток %d. %s" % [p, summary_line(p)]
	if int(s.get("navi_max_after", 0)) > int(s.get("navi_max_before", 0)) and summary_line(n) != "":
		st["sum_pending"] = n  # this win's line waits; an older one that is ready shows now
	return ready

## The scene a summary line of виток `n` waits for: the summary_lines row's
## `scene` (an id of navi_scenes.json) when set, else the scene whose trigger
## wins_min == n (the scene of clear n), else "" (no wait). Pure.
static func summary_scene(n: int, lines_t: Dictionary, scenes_t: Dictionary) -> String:
	for r: Dictionary in lines_t.get("summary_lines", []):
		if int(r.get("navi", -1)) == n and r.has("scene"):
			return String(r.scene)
	var all := scenes(scenes_t)
	for id: String in all:
		var trg: Dictionary = (all[id] as Dictionary).get("trigger", {})
		if trg.has("wins_min") and int(trg.wins_min) == n:
			return id
	return ""

## A win opened виток `after` (> `before`): the fresh base-visit event
## {event: "navi_new", n: after} for the Пророк's виток lines, so they follow the
## виток opened, not the clear count (review logic #8). Game.end_run calls it
## after Navi.on_win; nothing when no new виток opened.
static func note_new(meta: MetaState, before: int, after: int) -> void:
	if after > before:
		_fresh(meta, { "event": "navi_new", "n": after })

## The player picked виток `now` at the Пророк (was `was`): the fresh event
## {event: "navi_pick", n: now, from: was} for the next base visit, with
## "up": true when the pick went back up. Nothing when it did not change.
static func note_pick(meta: MetaState, was: int, now: int) -> void:
	if now == was:
		return
	var e := { "event": "navi_pick", "n": now, "from": was }
	if now > was:
		e["up"] = true
	_fresh(meta, e)

static func _fresh(meta: MetaState, e: Dictionary) -> void:
	meta.story["fresh"] = DialogueRules.merge_fresh(meta.story.get("fresh", []), [e], int(Tune.f("story_fresh_max")))

## Hero answers of the layers (dialogue.json `hero_lines` shape).
static func hero_lines() -> Array:
	return Tune.table("navi_lines").get("hero_lines", [])

## The run-summary one-liner of виток `n` (navi_lines.json summary_lines row
## with navi == n; "" when none, so виток 0 shows nothing).
static func summary_line(n: int) -> String:
	for r: Dictionary in Tune.table("navi_lines").get("summary_lines", []):
		if int(r.get("navi", -1)) == n:
			return String(r.get("ru", ""))
	return ""

## The omen of `boss` (navi_lines.json line id "omen_<boss>", npc "omen"): the
## run-level warning on a виток that changes the boss. "" when none.
static func omen_line(boss: String) -> String:
	for l: Dictionary in lines():
		if String(l.get("npc", "")) == "omen" and String(l.get("id", "")) == "omen_" + boss:
			return String(l.get("ru", ""))
	return ""

## Base NPC lines of the layers without the omens (npc "omen" is not a base
## speaker: the run shows those through omen_line()).
static func base_lines() -> Array:
	return lines().filter(func(l: Dictionary) -> bool: return String(l.get("npc", "")) != "omen")

## True when the виток / win keys of `w` hold for `meta` (missing keys hold).
static func when_ok(w: Dictionary, meta: MetaState) -> bool:
	if w.is_empty():
		return true
	var pick := Navi.picked(meta) if (w.has("navi_min") or w.has("navi_max")) else 0
	if w.has("navi_min") and pick < int(w.navi_min):
		return false
	if w.has("navi_max") and pick > int(w.navi_max):
		return false
	if w.has("navi_reached_min") and Navi.reached(meta) < int(w.navi_reached_min):
		return false
	if w.has("wins_min") and meta.wins < int(w.wins_min):
		return false
	if w.has("wins_max") and meta.wins > int(w.wins_max):
		return false
	if w.has("hosts_min") and hosts(meta) < int(w.hosts_min):
		return false
	return true

## Mini-bosses («Хозяева мест») ever beaten: MetaState.hosts when the field
## exists, else the extra key "hosts" (array of ids).
static func hosts(meta: MetaState) -> int:
	var h: Variant = meta.get("hosts") if "hosts" in meta else meta.extra.get("hosts", [])
	return (h as Array).size() if h is Array else 0

# ---------------- scenes ----------------

## Scenes of the layers (navi_scenes.json `scenes`: id -> scene).
static func scenes(t: Dictionary) -> Dictionary:
	return t.get("scenes", {})

## True when scene `sc` triggers on `on` ("base_visit", "win", "summary",
## "lair") for `meta` and was not seen. Trigger keys (scene "trigger"): on,
## win_n (meta.wins == n), wins_min, navi (picked виток == n), navi_min,
## navi_reached_min, flags_all, flags_none, boss (lair boss id, `on` lair).
static func scene_ready(id: String, sc: Dictionary, on: String, meta: MetaState, boss: String = "") -> bool:
	var trg: Dictionary = sc.get("trigger", {})
	if String(trg.get("on", "base_visit")) != on:
		return false
	if (meta.story.get("navi_scenes", {}) as Dictionary).has(id):
		return false
	# On "win" the win being scored is not in meta.wins yet (record_run adds it
	# after the scene): it counts here, so «Деды» wins_min 20 plays on the 20th.
	var wins := meta.wins + (1 if on == "win" else 0)
	if trg.has("win_n") and wins != int(trg.win_n):
		return false
	if trg.has("wins_min") and wins < int(trg.wins_min):
		return false
	if trg.has("navi") and Navi.picked(meta) != int(trg.navi):
		return false
	if trg.has("navi_min") and Navi.picked(meta) < int(trg.navi_min):
		return false
	if trg.has("navi_reached_min") and Navi.reached(meta) < int(trg.navi_reached_min):
		return false
	if trg.has("boss") and String(trg.boss) != boss:
		return false
	if trg.has("hosts_min") and hosts(meta) < int(trg.hosts_min):
		return false
	var flags: Dictionary = meta.story.flags
	for f: String in trg.get("flags_all", []):
		if not flags.has(f):
			return false
	for f: String in trg.get("flags_none", []):
		if flags.has(f):
			return false
	return true

## The first ready scene id for `on` in file order ("" when none). Pure.
static func next_scene(t: Dictionary, on: String, meta: MetaState, boss: String = "") -> String:
	var all := scenes(t)
	for id: String in all:
		if scene_ready(id, all[id], on, meta, boss):
			return id
	return ""

## Marks scene `id` seen and sets its `sets` flags.
static func mark_seen(id: String, sc: Dictionary, meta: MetaState) -> void:
	var seen: Dictionary = meta.story.get("navi_scenes", {})
	seen[id] = true
	meta.story["navi_scenes"] = seen
	for f: String in sc.get("sets", []):
		(meta.story.flags as Dictionary)[f] = true
	if "nv_true_end" in sc.get("sets", []) and not meta.story.has("true_end_wins"):
		# the clear «Деды» played on: a "win" scene plays before record_run counts it
		var on_win := String((sc.get("trigger", {}) as Dictionary).get("on", "")) == "win"
		meta.story["true_end_wins"] = meta.wins + (1 if on_win else 0)
