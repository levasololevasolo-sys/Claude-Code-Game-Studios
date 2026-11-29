## «Билд виден на герое» (redesign-plan А-6): the swing trails and the hero's
## light take the colour of the run's dominant god. Pure helpers over a
## RunBuild; data: visuals.json "build_tint", colours from gods.json.
class_name BuildTint
extends RefCounted

## Dominant god of a list of held rune gods `gods` (one entry per rune, oldest
## first): the god with the most runes, ties go to the one taken last; Rod
## and "" never count. "" when no god has `min_runes`. Pure (tested).
static func dominant(gods: Array, min_runes: int = 1) -> String:
	var n: Dictionary = {}
	var last: Dictionary = {}
	for i in gods.size():
		var g := String(gods[i])
		if g == "" or g == "rod":
			continue
		n[g] = int(n.get(g, 0)) + 1
		last[g] = i
	var best := ""
	for g: String in n:
		if int(n[g]) < min_runes:
			continue
		if best == "" or int(n[g]) > int(n[best]) or (int(n[g]) == int(n[best]) and int(last[g]) > int(last[best])):
			best = g
	return best

## Gods of every rune `b` holds, in held order (RunBuild.held()).
static func held_gods(b: RunBuild) -> Array:
	var out: Array = []
	if b == null:
		return out
	for id: String in b.held():
		out.append(b.god_of(id))
	return out

## `base` mixed `mix` of the way toward `god_col`, keeping base's alpha; `base`
## unchanged when `god` is "". Pure (tested).
static func tint(base: Color, god: String, god_col: Color, mix: float) -> Color:
	if god == "":
		return base
	var c := base.lerp(god_col, clampf(mix, 0.0, 1.0))
	c.a = base.a
	return c

## The hero's tint for `key` ("smear_mix" or "glow_mix") over colour `base`.
static func for_hero(p: Player, base: Color, key: String) -> Color:
	if p == null or p.build == null:
		return base
	var cfg: Dictionary = Tune.table("visuals").get("build_tint", {})
	if cfg.is_empty():
		return base
	var g := dominant(held_gods(p.build), int(cfg.get("min_runes", 1)))
	return tint(base, g, Enemy.god_colour(g), float(cfg.get(key, 0.5)))
