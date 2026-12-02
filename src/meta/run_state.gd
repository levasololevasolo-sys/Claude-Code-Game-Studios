## One run (ADR-0003): route position, hp, runes, loot of the run, rune pacing
## (room-generation §3.8, F4.4) and the RunRng stream states. Data only — no
## nodes. Owned by the Game autoload, passed to the run scene by reference.
class_name RunState
extends RefCounted

## Emitted by systems that change a field (HUD listens).
signal changed(field: StringName)

var run_seed: int = 0
## Location number 1..5 and combat room 1..rooms_per_loc.
var tier: int = 1
## Маршрут (TZ GD-01 / LD-4, RunRoute): location keys of locations.json played
## at tiers 1..5, e.g. ["1","3","2","4","5"]; [] = linear. Content follows it,
## difficulty follows `tier`.
var route: Array = []
var room_k: int = 1
## "room" (combat), "lair" or "haven".
var stage: String = "room"
var hp: float = 100.0
var max_hp: float = 100.0
var charge: float = 0.0
var amulet: String = "ring"
## RunBuild.to_dict().
var build: Dictionary = {}
var embers: int = 0
var res: Dictionary = {}
var since_god: int = 0
var gap_need: int = 1
## Reward promised for the room being played: {type, god}.
var reward: Dictionary = {}
var rooms_cleared: int = 0
var kills: int = 0
## Hero hits taken from enemies this run, and those of them «unseen» (CD-3:
## the source was outside light and not self-lit when the attack began). The
## balance bot reads both (unseen_hits must stay 0).
var hero_hits: int = 0
var unseen_hits: int = 0
var bosses: int = 0
var killed_by: String = ""
## How the last blow landed, e.g. "выстрел, 14 урона" (run summary), "" = unknown.
var killed_how: String = ""
## Id of the killer (enemy kind, or the location's boss id) for the dialogue events.
var killer_id: String = ""
var rng_states: Dictionary = {}
## Weapons in hand (weapons-and-loot §3.9 p.6): Weapon.to_dict(), {} = empty.
var arm: Dictionary = {}
var sub: Dictionary = {}
## The second main weapon (overhaul plan Б-2), {} = one hand only.
var spare: Dictionary = {}
## Weapons dropped by "auto" sources this run (arms_auto_cap, §3.8).
var arms_auto: int = 0
## Story events of this run (StoryRules: rune_first, duo_first, weapon_found,
## needle_found, koschei_fled); they become fresh base events at endRun.
var story_ev: Array = []
## The needle of Кощей was broken this run and he fell (set by
## RunDirector._on_enemy_killed; win_scenes reads it for the true end).
var needle: bool = false
## How far the hero got on the oak trail «Дубовая тропа» this run (LD-3):
## "" < "chest" (chest on the oak opened) < "hare" (hare caught) < "duck" (duck
## downed) < "egg" (the egg in hand). KoscheiBoss starts its phase-2 quest past it.
var needle_stage: String = ""
## Нить Мокоши tokens spent this run (GDD difficulty F5).
var revives_used: int = 0
## Locations (tiers) where a Горн Сварога door already showed this run (§3.12).
var forge_tiers: Array = []
## Locations where a forge door was put into a fork (redesign-plan С-4: the
## guaranteed forge shows once per svarog_locs location).
var forge_shown: Array = []
## Locations where a Сурица door was put into a fork (balance pass 4: one
## guaranteed Сурица per location from surica_due_from).
var surica_shown: Array = []
## The paid third reforge (С-4, svarog_third_hp) was used this run.
var forge_paid: bool = false
## The run's patron gods (redesign-plan С-2, Patrons.pick); [] = not drawn yet.
var patrons: Array = []
## Offer windows with a possible duo that showed none (С-2 duo pity).
var duo_dry: int = 0

## Узел гибели (GrudgeRules): section where the hero fell, and what became of the
## knot this run ("", "placed", "answered", "found", "burned").
var death_sec: int = 1
var grudge_ev: String = ""

## Перекрёсток (redesign С-9): the running curse {id, left} ({} = none), the
## curse ids whose gift was earned, the tiers where its door already showed.
var curse: Dictionary = {}
var gifts: Array = []
var cross_tiers: Array = []
## Коробейник (redesign С-10): {tier, sold: [good ids]} of the location he last
## stood in ({} = not met yet).
var peddler: Dictionary = {}
## Доля kept at the gate (redesign С-7, fates.json card id), "" = none.
var fate: String = ""
## Хозяева мест (design/gdd/mini-boss-rewards.md): trophies held this run
## [{id, zavet}] (TrophyRules) and the tiers where the dangerous door showed.
var trophies: Array = []
var mb_tiers: Array = []
## «Встреча» (redesign У-11): tiers where its door showed, event ids met this run.
var meet_tiers: Array = []
var met: Array = []

## Родовое древо (Legacy): the tree's effects snapshotted at run start (a
## purchase made while a run is saved acts from the next new run), and the
## rune-offer rerolls spent this run (Капище «Второй взгляд» + «Третий взгляд»).
var legacy: Dictionary = {}
var rerolls_used: int = 0

## «Тёмная тропа» (GD-05, RoutePaths): the path of the location in play ("" or
## "dark"), and the rarity bump its first rune offer still owes (steps).
var path: String = ""
var path_bump: int = 0
## Seconds played this run (Нить дня result, GD-09).
var time: float = 0.0
## Tier whose Навий витязь already stood this run (-1 = none yet; EP-02).
var knight_tier: int = -1
## Нить дня (GD-09): the date seed YYYYMMDD of a daily run, 0 = an ordinary run.
var daily: int = 0

const FIELDS: Array[String] = ["run_seed", "tier", "room_k", "stage", "hp", "max_hp", "charge", "amulet",
	"build", "embers", "res", "since_god", "gap_need", "reward", "rooms_cleared", "kills", "bosses",
	"killed_by", "killed_how", "killer_id", "rng_states", "arm", "sub", "spare", "arms_auto", "story_ev", "needle", "needle_stage", "revives_used", "forge_tiers",
	"forge_shown", "forge_paid", "patrons", "duo_dry", "curse", "gifts", "cross_tiers", "peddler", "fate", "death_sec", "grudge_ev", "trophies", "mb_tiers", "meet_tiers", "met", "legacy", "rerolls_used", "surica_shown", "route", "path", "path_bump", "time", "daily", "knight_tier"]

func to_dict() -> Dictionary:
	var d := {}
	for f in FIELDS:
		var v: Variant = get(f)
		d[f] = plain(v)
	return d

## JSON-shaped copy: untyped arrays, whole floats inside dictionaries become
## ints (JSON reads every number as float), so to_dict() == to_dict() after a
## trip through the file.
static func plain(v: Variant) -> Variant:
	if v is Dictionary:
		var o := {}
		for k: Variant in v:
			o[String(k)] = _num(plain(v[k]))
		return o
	if v is Array:
		var a: Array = []
		for x: Variant in v:
			a.append(_num(plain(x)))
		return a
	return v

static func _num(v: Variant) -> Variant:
	return int(v) if v is float and v == floorf(v) and absf(v) < 9.0e15 else v

## Missing fields keep their defaults (old saves load).
## `v` held to 0..`top`; NaN or inf gives `fallback`. Pure (tested).
static func clamp_hp(v: float, top: float, fallback: float) -> float:
	if is_nan(v) or is_inf(v):
		return fallback
	return clampf(v, 0.0, top)

static func from_dict(d: Dictionary) -> RunState:
	var r := RunState.new()
	for f in FIELDS:
		if not d.has(f):
			continue
		var cur: Variant = r.get(f)
		var v: Variant = d[f]
		if cur is int:
			r.set(f, int(v))
		elif cur is float:
			r.set(f, float(v))
		elif cur is String:
			r.set(f, String(v))
		elif cur is bool:
			r.set(f, bool(v))
		elif cur is Dictionary and v is Dictionary:
			r.set(f, plain(v))
		elif cur is Array and v is Array:
			r.set(f, plain(v))
	# A save written by a test driver (hp 1e6, review 2026-11-28) or a damaged
	# file never gives the hero more than the game's own maximum, nor NaN.
	var top := Tune.f("player_hp") + float(r.legacy.get("hero_hp", 0.0))  # + «Сок корня» of the snapshot
	r.max_hp = clamp_hp(r.max_hp, top, top)
	r.hp = clamp_hp(r.hp, r.max_hp, r.max_hp)
	var clean := {}
	for k: String in r.res:
		clean[k] = int(r.res[k])
	r.res = clean
	return r

## Adds `n` of resource `id` to the run's loot.
func add_res(id: String, n: int) -> void:
	res[id] = int(res.get(id, 0)) + n
	changed.emit(&"res")
