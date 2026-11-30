## The save file (ADR-0003 § File): one versioned JSON, written to a temp file
## and renamed over the real one; the previous file is kept as <name>.bak.json.
## A broken file is moved aside as <name>.bad.<time>.json and the backup is
## read instead. A file from a newer game version reads as {"_foreign": true}:
## the game then never writes over it (review P1-5). Before the first upgrade
## of an older file a copy is kept as <name>.v<N>.json.
class_name SaveFile
extends RefCounted

## 2: armor, armor_pick, up, lanterns, lantern, story in meta (base hub).
## 3: story wiring fields in meta.story (StoryRules: gods_seen, death_streak,
## history...) and story_ev / needle in the run snapshot.
## 4: meta.difficulty (GDD difficulty); older saves read as «Былина».
## 5: meta.res cinder / gold, the own resources of locations 4-5 (LD-5).
const VERSION: int = 5

## 4 -> 5: [boss id, old resource, new resource] of locations 4-5 (LD-5) and
## how much of the old one a single clear of that location moves over (about
## one clear's pickup, the armor tier-4 late price, armor.json late.n).
const LATE_MOVES: Array = [["gorynych", "gears", "cinder"], ["koschei", "pearls", "gold"]]
const LATE_SHARE: int = 40

## How much of late resource `res` the armor still needs: armor.json late.n
## for each slot taking `res` that is below late.tier (systems review
## 2026-11-30: a save that already bought tier 4 paid its own resource in full
## and must not have it turned into cinder / gold it cannot use).
static func late_need(armor: Dictionary, res: String) -> int:
	var cfg: Dictionary = Tune.table("armor")
	var late: Dictionary = cfg.get("late", {})
	var need := 0
	for slot: String in cfg.get("slots", {}):
		var row: Dictionary = cfg.slots[slot]
		if String(row.get("late", "")) == res and int(armor.get(slot, 0)) < int(late.get("tier", 99)):
			need += int(late.get("n", 0))
	return need

## Writes `data` (version is added) to `path`. False on any failure.
static func write(path: String, data: Dictionary) -> bool:
	var d := data.duplicate(true)
	d["version"] = VERSION
	var tmp := path.get_basename() + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("SaveFile: cannot open %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	var ok := f.store_string(JSON.stringify(d, "\t"))
	f.close()
	if not ok:
		push_error("SaveFile: store_string failed for %s" % tmp)
		return false
	var a := ProjectSettings.globalize_path(tmp)
	var b := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(b, ProjectSettings.globalize_path(bak_path(path)))
	var err := DirAccess.rename_absolute(a, b)
	if err != OK and FileAccess.file_exists(path):
		# Rename over an existing file is not verified on every platform: drop it and retry.
		DirAccess.remove_absolute(b)
		err = DirAccess.rename_absolute(a, b)
	if err != OK:
		push_error("SaveFile: rename failed (%s)" % error_string(err))
	return err == OK

## Backup of `path`: the file as it was before the last write.
static func bak_path(path: String) -> String:
	return path.get_basename() + ".bak.json"

## Parses one file: its Dictionary, or null when it is missing or broken.
static func _parse(src: String) -> Variant:
	if not FileAccess.file_exists(src):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(src))
	return parsed if parsed is Dictionary else null

## Reads `path`: {version, meta, run}; {} when there is nothing usable;
## {"_foreign": true, "version": N} for a file of a newer game. With
## `side_effects` false (the menu's slot list) nothing is moved or copied.
static func read(path: String, side_effects: bool = true) -> Dictionary:
	var parsed: Variant = _parse(path)
	if parsed == null and FileAccess.file_exists(path):
		var bad := path.get_basename() + ".bad.%d.json" % int(Time.get_unix_time_from_system())
		push_warning("SaveFile: %s is broken, reading the backup%s" % [path, (", kept as " + bad.get_file()) if side_effects else ""])
		if side_effects:
			DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(bad))
	for alt in [bak_path(path), path.get_basename() + ".tmp"]:
		if parsed == null:
			parsed = _parse(alt)
	if parsed == null:
		return {}
	var d: Dictionary = parsed
	var v := int(d.get("version", 0))
	if v > VERSION:
		push_warning("SaveFile: %s is from a newer version %d, not touching it" % [path, v])
		return { "_foreign": true, "version": v }
	if v < VERSION and side_effects and FileAccess.file_exists(path):
		var keep := path.get_basename() + ".v%d.json" % v
		if not FileAccess.file_exists(keep):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(keep))
	return migrate(d)

## Brings an older file up to VERSION, one step per version. 1 -> 2 fills the
## base fields (armor at tier 0, no Капище rules, the free ring, empty story);
## 2 -> 3 the story wiring fields; 3 -> 4 the difficulty; 4 -> 5 the own
## resources of locations 4-5 (cinder, gold).
static func migrate(d: Dictionary) -> Dictionary:
	var out := d.duplicate(true)
	var v := int(out.get("version", 1))
	if v < 2:
		var meta: Dictionary = out.get("meta", {}) if out.get("meta") is Dictionary else {}
		var base := MetaState.defaults()
		for k: String in ["armor", "armor_pick", "up", "lanterns", "lantern", "story"]:
			if not meta.has(k):
				meta[k] = base[k]
		out["meta"] = meta
		v = 2
	if v < 3:
		# 2 -> 3: the story wiring fields; a v2 file never had a prologue, so a
		# save with finished runs counts it as seen (no prologue mid-game).
		var meta3: Dictionary = out.get("meta", {}) if out.get("meta") is Dictionary else {}
		var st: Dictionary = meta3.get("story", {}) if meta3.get("story") is Dictionary else {}
		var sd := MetaState.story_defaults()
		for k: String in sd:
			if not st.has(k):
				st[k] = sd[k]
		if int(meta3.get("runs", 0)) > 0:
			var fl: Dictionary = st.get("flags", {}) if st.get("flags") is Dictionary else {}
			fl["prologue_seen"] = true
			st["flags"] = fl
		meta3["story"] = st
		out["meta"] = meta3
		if out.get("run") is Dictionary:
			var r: Dictionary = out.run
			if not r.has("story_ev"):
				r["story_ev"] = []
			if not r.has("needle"):
				r["needle"] = false
		v = 3
	if v < 4:
		# 3 -> 4: difficulty did not exist, the game was «Былина» (GDD difficulty §5).
		var meta4: Dictionary = out.get("meta", {}) if out.get("meta") is Dictionary else {}
		if not meta4.has("difficulty"):
			meta4["difficulty"] = Difficulty.DEFAULT
		out["meta"] = meta4
		v = 4
	if v < 5:
		# 4 -> 5 (LD-5, story bible §2.6): Калинов мост and Кощеево царство drop
		# their own cinder / gold; before, they dropped gears / pearls into the
		# same bank. Each clear of a location (its boss beaten) moves its share
		# back: LATE_SHARE of gears to cinder per Горыныч, of pearls to gold per
		# Кощей, never more than the bank holds nor than the armor still needs
		# (late_need).
		var meta5: Dictionary = out.get("meta", {}) if out.get("meta") is Dictionary else {}
		var res5: Dictionary = meta5.get("res", {}) if meta5.get("res") is Dictionary else {}
		var b5: Dictionary = meta5.get("bosses", {}) if meta5.get("bosses") is Dictionary else {}
		var arm5: Dictionary = meta5.get("armor", {}) if meta5.get("armor") is Dictionary else {}
		for row: Array in LATE_MOVES:
			var have := int(res5.get(row[1], 0))
			var n := mini(mini(have, int(b5.get(row[0], 0)) * LATE_SHARE), late_need(arm5, String(row[2])))
			res5[row[1]] = have - n
			res5[row[2]] = int(res5.get(row[2], 0)) + n
		meta5["res"] = res5
		out["meta"] = meta5
		v = 5
	out["version"] = v
	return out
