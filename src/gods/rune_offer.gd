## Builds the list of runes offered at a god's door (GDD gods-and-runes §3.4,
## F9). Pure: the random stream, build and tuning are parameters (ADR-0003: the
## caller passes its named RunRng stream; tests pass a seeded RNG).
class_name RuneOffer
extends RefCounted

## Rune ids to show for `god` ("rod" for a Rod door). `count` = 3, or 4 for
## «Широкий выбор». `opts`: duos_open, legend_open (§3.13 unlocks, default true
## / false), duo_force (redesign-plan С-2 duo pity: an available duo is shown
## without the duo_chance roll), duo_add (Родовое древо «Сродство», added to
## duo_chance), legend_add («Былинная руна», added to legend_chance), extra (more
## cards, read by World.open_rune_offer), god_legend_open (С-13 god legends, default
## true; legend_god_chance per door). Never contains a held rune, except the repeatable "rest".
static func build_offer(god: String, b: RunBuild, rng: RandomNumberGenerator, tune: Dictionary,
		count: int, opts: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	if god != "rod" and bool(opts.get("duos_open", true)):
		var ds := b.duos_for(god)
		if not ds.is_empty() and (bool(opts.get("duo_force", false)) or rng.randf() < float(tune.get("duo_chance", 0.5)) + float(opts.get("duo_add", 0.0))):
			out.append(ds[rng.randi_range(0, ds.size() - 1)])
	if god != "rod" and bool(opts.get("legend_open", false)) and b.table.has("wrath") \
			and not b.has("wrath") and b.slot_gods() == 3 and rng.randf() < float(tune.get("legend_chance", 0.35)) + float(opts.get("legend_add", 0.0)):
		out.append("wrath")
	# С-13: the god's own legend once the hero holds `needs` of its runes.
	var leg := GodLegends.offerable(b, god) if bool(opts.get("god_legend_open", true)) else ""
	if leg != "" and out.size() < count and GodLegends.rolls(float(tune.get("legend_god_chance", 0.5)), rng.randf()):
		out.append(leg)
	_fill(out, _pool(b, god, int(opts.get("embers", 1 << 30))), count, rng)
	if god != "rod":
		_fill(out, _pool(b, "rod", 1 << 30, true), count, rng)
	while out.size() < count and b.table.has("rest") and not "rest" in out:
		out.append("rest")
	return out

## Untaken slot runes and passives of `god`, sorted (deterministic before shuffle).
## Rows with "implemented": false stay out (review P0-4).
## `embers` = what the hero can pay: a rune whose price asks more is left out
## (Затмение, gods-expansion §3.8). `filler` = Rod runes topping up a god's
## door: rod_door_only rows (Тяга добычи, SD-04) stay out, they show at Rod's own door.
static func _pool(b: RunBuild, god: String, embers: int = 1 << 30, filler: bool = false) -> Array[String]:
	var out: Array[String] = []
	for id: String in b.table:
		if id.begins_with("_"):
			continue
		var r := b.row(id)
		if not bool(r.get("implemented", true)):  # no code behind it yet: never offered
			continue
		if filler and bool(r.get("rod_door_only", false)):
			continue
		if String(r.get("god", "")) == god and String(r.get("slot", "")) in ["strike", "dash", "flare", "aura", "passive"] \
				and not b.has(id) and int(b.price(id).get("embers", 0)) <= embers:
			out.append(id)
	out.sort()
	return out

static func _fill(out: Array[String], pool: Array[String], count: int, rng: RandomNumberGenerator) -> void:
	var p := pool.duplicate()
	for i in range(p.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: String = p[i]
		p[i] = p[j]
		p[j] = t
	for id: String in p:
		if out.size() >= count:
			return
		if not id in out:
			out.append(id)

## True when `ids` hold a duo card (С-2 pity bookkeeping). `b` reads the slots.
static func has_duo(ids: Array[String], b: RunBuild) -> bool:
	for id in ids:
		if b.slot_of(id) == "duo":
			return true
	return false
