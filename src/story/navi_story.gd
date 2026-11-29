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

## The run-summary line of a clear after the true ending (navi_lines.json
## epilogue_lines, story-layers §6.1): with flag nv_true_end and `wins` > 20 the
## rotation epilogue_lines[(wins - 21) % size]; "" otherwise.
static func epilogue_line(wins: int, flags: Dictionary) -> String:
	var epi: Array = Tune.table("navi_lines").get("epilogue_lines", [])
	if epi.is_empty() or not flags.has("nv_true_end") or wins <= 20:
		return ""
	return String((epi[(wins - 21) % epi.size()] as Dictionary).get("ru", ""))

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
