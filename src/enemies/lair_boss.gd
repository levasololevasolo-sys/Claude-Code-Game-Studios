## Boss of the lair (GDD enemies-and-elites §3.8-3.9): Кикимора Болотная.
## Cycle: rest (walks to keep distance) -> one of the attacks by weight -> rest.
## Attacks, every one with a glowing wind-up of at least min_windup s
## (references-and-feel §3 rule 5): throw of bouncing bog clods (3, phase 2: 5),
## pendulums dropping over the hero (±260, phase 2 also ±520, warn 0.95 s),
## lunge at 720 px/s, and in phase 2 a bog wave along the floor (deviation: not
## in §3.9, weight 0 in phase 1). Phase 2 below 50% hp: «в ярости», timers ×1.3,
## hitstop + shake + flash, the bog water rises to 80 px (hero ×0.6 speed, 4 dps;
## the arena platforms save him). Minions are summoned at 65% and 30%; the water
## drains for 3 s after each summon. Intro and death lines float over her
## (living-world §4.1). On death her minions, clods and hazards vanish.
## All numbers: assets/data/bosses.json row `boss_id`. RunDirector API: `title`.
class_name LairBoss
extends Enemy

## Attack ids, in the order of the bosses.json "weights" rows.
const ATTACKS: Array[String] = ["throw", "pend", "lunge", "wave"]
## Row used when the location's boss has no row of its own.
const FALLBACK_ID: String = "kikimora"

## The boss entered phase `p` (2, 3...): the music follows it (audio-director A-04).
signal phase_changed(p: int)

## Name shown on the summary «кто убил» and the lair door.
var title: String = "Хозяин"
## Row id in bosses.json (locations.json "boss" of the tier).
var boss_id: String = ""
## 1, or 2 after phase_marks (enemy hp fraction thresholds).
var phase: int = 1
## Summon marks already used (index into summon_marks).
var summons_done: int = 0
## Summons waiting for the boss to be free (a big hit can cross two marks).
var summon_queue: Array[int] = []
## Water level above the floor, px, and seconds the water stays drained.
var water: float = 0.0
var drain_t: float = 0.0
## Live hazards: {kind: "clod"|"pend"|"wave", ...} in world space.
var hazards: Array[Dictionary] = []
## Minions she summoned (they vanish with her).
var minions: Array[Enemy] = []
## Floating line over her and its seconds left.
var line: String = ""
var line_t: float = 0.0
## True once the intro line was said.
var introduced: bool = false
## Lunge direction (-1/1).
var ldir: int = 1
## Every attack started, in order (debug log and the boss check).
var attack_log: Array[String] = []
## Checks only: blows skip the bosses' own damage gates (heads down, the
## needle, the hut legs) so a driver can take the boss to a phase directly.
var gate_off: bool = false
## Indices of the last attacks (roll_attack), newest last.
var _hist: Array = []
## How many times this boss was beaten before this fight (picks the lines).
var beaten_before: int = -1
## Full clears of the game (artifacts-and-secrets NG+): -1 = read from the save.
var clears: int = -1
## Extra moves unlocked by the clears (boss_ng.json rows with clear <= clears).
var ng_moves: Array = []
## The NG+ move being played (its boss_ng.json row).
var ng_row: Dictionary = {}
var _water_tick: float = 0.0
var _death_done: bool = false
var _linger: float = 0.0
## The finisher scene while she kneels (BossFinisher), null when off or done.
var finisher: BossFinisher
## False skips the kneel and the finisher (she dies at once, the old way).
var finisher_on: bool = true
## True once the finisher scene ended: the body goes at once.
var finisher_over: bool = false
## БС-3: true shows the lubok poster when she wakes (RunDirector sets it for
## the real lair); she holds still for poster_t s while it shows.
var poster_on: bool = false
var poster_t: float = 0.0
## The cache in the arena with the finisher's folk weapon (FinisherCache), or null.
var cache: FinisherCache
## Mini-boss trophy (TrophyRules.arm_boss, design/gdd/mini-boss-rewards.md):
## the phase from which the weakness label shows (0 = the last phase), and the
## trophy shown on the bar ("" = none).
var weak_from: int = 0
var trophy_name: String = ""
var trophy_colour: Color = Color.WHITE
## БС-2: the phase arena behind the fight (BossArena), null without "phases".
var arena: BossArena
var _fx: Node2D
var _ui: Node2D
## The screen boss bar, banner and line bubble (UX-5, src/ui/boss_bar.gd).
var bar: BossBar

# ---------------- Навьи стадии (design/gdd/navi-turns.md §3.6, F4) ----------------

## Open stage rows of this fight (navi.json boss_stages, Navi.boss_stages), set
## once in _load_stats; empty on виток 0 and for a boss whose script does not
## plug stage moves (navi_plugged()).
var stage_rows: Array = []
## Ids of the navi_stage lines said in this fight (stage_line: one per stage, no repeats).
var stage_said: Array = []
## Number of the boss row's own phase marks (before the stages were added).
var base_marks: int = 0
## Current stage, 1.. (0 = still in the old phases), its row and the move being played.
var stage_i: int = 0
var stage_row: Dictionary = {}
var stage_move: Dictionary = {}
## Stage speed-up (row fast × Закон Нави) and rest (row rest × law), set on entry.
var stage_fast_k: float = 1.0
var stage_rest_s: float = 1.0
## Seconds left of the Навь entry ring (drawn on _ui) and the tint progress 0..1.
var stage_ring_t: float = 0.0
## Phase change (user request 2026-11-30): the boss takes no damage until anim
## reaches shift_end; the blow that crossed the mark stops at it (shift_hp).
var shift_end: float = -1.0
var shift_len: float = 0.0
var immune_ping: float = 0.0
var _ward: Node2D = null
## Close-range stomp (boss mash fix 2026-12-01; tuning boss_crowd_*): seconds
## the hero has stood close, the stomp wind-up left (> 0: winding), the cool-down
## after one, the x of the zone's centre, and the node that draws the zone.
var crowd_t: float = 0.0
var crowd_w: float = 0.0
var crowd_cd: float = 0.0
var crowd_x: float = 0.0
var crowd_n: int = 0
var _crowd_fx: Node2D = null
var _fx_row: Dictionary = {}
var navi_k: float = 0.0
## The stage look {tint, glow, k} (NaviStage.style) and the aura node behind the body.
var stage_look: Dictionary = {}
var _nfx: Node2D
## The story-layer line (navi_boss_lines.json, moment navi_stage) waiting to be
## said once the stage row's own entry line has been read ("" = none).
var stage_line_next: String = ""
## Id of the once line in stage_line_next, marked said only when it is shown
## (review3 logic N7: it was lost unseen when the fight ended first); "" = none.
var stage_line_next_id: String = ""
## Tests only: the save the story lines read instead of the Game node's.
var meta_override: MetaState

# ---------------- pure helpers (unit-tested) ----------------

## Phase for an hp fraction: 1 + the number of marks it is below.
static func phase_for(frac: float, marks: Array) -> int:
	var p := 1
	for m: Variant in marks:
		if frac < float(m):
			p += 1
	return p

## Index of the attack a roll in [0, 1) picks from `weights` (non-negative).
## A zero total falls back to 0.
static func pick_attack(roll: float, weights: Array) -> int:
	var total := 0.0
	for x: Variant in weights:
		total += maxf(float(x), 0.0)
	if total <= 0.0:
		return 0
	var acc := 0.0
	for i in weights.size():
		acc += maxf(float(weights[i]), 0.0)
		if roll * total < acc:
			return i
	return weights.size() - 1

## Weights with memory (review P0-13, a pattern instead of a lottery): the
## attack used last weighs `repeat_mult` as much, one used the last two times
## is not picked again (unless nothing else has weight). `hist` holds the
## indices of the attacks so far, newest last. Pure.
static func vary_weights(weights: Array, hist: Array, repeat_mult: float) -> Array:
	var out: Array = []
	for x: Variant in weights:
		out.append(maxf(float(x), 0.0))
	if hist.is_empty():
		return out
	var last := int(hist[-1])
	if last >= 0 and last < out.size():
		var twice := hist.size() >= 2 and int(hist[-2]) == last
		var rest := 0.0
		for i in out.size():
			if i != last:
				rest += float(out[i])
		if rest > 0.0:
			out[last] = 0.0 if twice else float(out[last]) * repeat_mult
	return out

## Index of the next attack from the phase's weight row, remembering the
## last ones (vary_weights, tuning boss_repeat_mult).
func roll_attack(row: Array) -> int:
	var i := pick_attack(rng.randf(), vary_weights(row, _hist, Tune.f("boss_repeat_mult")))
	_hist.append(i)
	if _hist.size() > 4:
		_hist.pop_front()
	return i

## Summon marks newly crossed when hp falls to `frac`, given `done` used ones.
## Marks are in falling order (0.65, 0.3).
static func summons_crossed(frac: float, marks: Array, done: int) -> Array[int]:
	var out: Array[int] = []
	for i in range(done, marks.size()):
		if frac < float(marks[i]):
			out.append(i)
	return out

## Wind-up time: the base time sped up by `fast`, never shorter than `min_t`.
static func windup(base: float, fast: float, min_t: float) -> float:
	return maxf(base / maxf(fast, 0.001), min_t)

## The line for `moment` ("intro"/"death") by how often the boss was beaten.
static func pick_line(lines: Dictionary, moment: String, beaten: int) -> String:
	var key := moment + ("_first" if beaten <= 0 else "_repeat")
	return String(lines.get(key, ""))

## The `needle` of the boss line context (when.needle): only Кощей has one
## (KoscheiBoss: the needle is out of the egg, or the hero brought the egg).
func story_needle() -> bool:
	return false

## The line for `moment` (intro, defeat, hero_death): dialogue.json boss_lines
## by StoryRules.boss_line (kills = beaten before this fight, deaths to it,
## flags; repeat-visit variants by count), else the bosses.json row text. Only
## bosses with a row of their own speak from the bank (the stand-ins stay mute).
## A `once` line is remembered in meta.story.said. The bank holds the story
## layers' lines too (StoryRules.boss_bank: moment navi_stage and the secrets).
func story_line(moment: String) -> String:
	var meta: MetaState = _meta()
	if meta != null and Tune.table("bosses").has(boss_id):
		var l := StoryRules.boss_line(StoryRules.boss_bank(), boss_id, moment, StoryRules.boss_ctx(meta, boss_id, maxi(beaten_before, 0), story_needle()))
		if not l.is_empty():
			if bool(l.get("once", false)):
				meta.story.said[String(l.id)] = true
			return _chorus_first(l)
	var lines: Dictionary = stats.get("lines", {})
	match moment:
		"defeat":
			return pick_line(lines, "death", beaten_before)
		"hero_death":
			return String(lines.get("hero_death", ""))
	return pick_line(lines, moment, beaten_before)

## The intro as dialogue-box parts [{name, text, colour}] (BossIntro): the
## bank line's chorus parts (Горыныч's heads, each its own name and colour) or
## one part under the boss's name. [] when she has no intro line.
func intro_parts() -> Array:
	var nm := Loc.t(title)
	var gold := Color("#FFC94A")
	var meta: MetaState = _meta()
	if meta != null and Tune.table("bosses").has(boss_id):
		var l := StoryRules.boss_line(StoryRules.boss_bank(), boss_id, "intro", StoryRules.boss_ctx(meta, boss_id, maxi(beaten_before, 0), story_needle()))
		if not l.is_empty():
			if bool(l.get("once", false)):
				meta.story.said[String(l.id)] = true
			return BossIntro.parts_of(String(l.get("ru", "")), StoryRules.chorus_parts(l, StoryRules.chorus_cfg()), nm, gold)
	return BossIntro.parts_of(pick_line(stats.get("lines", {}), "intro", beaten_before), [], nm, gold)

## Intro parts still to show once the poster is gone (intro_hold).
var _intro_parts: Array = []

## r4 ТЗ-WR-01: the rest of a multi-head line (Горыныч's chorus), shown one
## part after another, line_gap s each, by _tick_line_queue (think ticks it, so
## a pause stops it).
var line_queue: Array[String] = []
## Seconds one queued part stays up (dialogue.json chorus.part_gap_s).
var line_gap: float = 1.6

## The banner text of boss line row `l`: its `ru`, or for a chorus row its first
## part «<head>: <words>» with the other parts queued.
func _chorus_first(l: Dictionary) -> String:
	var cfg := StoryRules.chorus_cfg()
	var parts := StoryRules.chorus_parts(l, cfg)
	line_queue.clear()
	if parts.is_empty():
		return String(l.get("ru", ""))
	line_gap = StoryRules.chorus_gap(cfg)
	for i in range(1, parts.size()):
		line_queue.append(StoryRules.chorus_banner(parts[i]))
	return StoryRules.chorus_banner(parts[0])

## Shows the next queued chorus part once the current line has run out.
func _tick_line_queue() -> void:
	if line_t <= 0.0 and stage_line_next == "" and not line_queue.is_empty():
		line = line_queue.pop_front()
		line_t = line_gap

## The hero fell in the lair: the boss says its hero_death line over the body
## (an unfinished chorus queue is dropped first).
func on_hero_died() -> void:
	if not dead:
		line_queue.clear()
		say(story_line("hero_death"), stat("death_linger"))

## New boss node of location boss `id`: the row's "script" class (likho:
## LikhoBoss), else LairBoss with that row (Кикимора and the stand-ins).
static func make(id: String) -> LairBoss:
	var row: Dictionary = Tune.table("bosses").get(id, {})
	var path := String(row.get("script", ""))
	var b: LairBoss = (load(path) as GDScript).new() if path != "" else LairBoss.new()
	b.boss_id = id
	return b

## Lair room width of boss `id`: its row's "room_w" (Горыныч: one screen,
## so his heads come from the view edges), else tuning lair_room_w.
static func arena_w(id: String = FALLBACK_ID) -> float:
	var r: Dictionary = Tune.table("bosses").get(id, {})
	return float(r.get("room_w", Tune.f("lair_room_w")))

## The arena platforms of the lair (Vector3 x, y, width) from bosses.json.
static func arena_plats(id: String = FALLBACK_ID) -> Array:
	var t := Tune.table("bosses")
	var r: Dictionary = t.get(id, t.get(FALLBACK_ID, {}))
	var out: Array = []
	for p: Variant in r.get("arena_plats", []):
		out.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	return out

# ---------------- Enemy hooks ----------------

func _load_stats() -> void:
	if boss_id == "":
		boss_id = _location_boss()
	if stats.is_empty():
		var t := Tune.table("bosses")
		stats = (t.get(boss_id, t.get(FALLBACK_ID, {})) as Dictionary).duplicate(true)
		if not t.has(boss_id):
			stats["lines"] = {}
	# БС-2: a row's "phases" list owns the phase hp marks (later stages can be
	# appended to it); phase_marks stays the derived view the code reads.
	if stats.get("phases") is Array and not (stats.phases as Array).is_empty():
		stats["phase_marks"] = BossArena.marks_of(stats.phases)
	kind_id = boss_id
	w = stat("w")
	h = stat("h")
	max_hp = stat("hp")
	_route_scale()
	# БС-2: the drawn body is vis_scale × (2.5-4 hero heights); the box she is
	# hit in grows with it (hurt_rect), her touch keeps the old fair box.
	vis_scale = float(stats.get("vis_scale", 1.0))
	weight = stat("weight")
	drag = Tune.f("enemy_drag")
	boss = true
	stats["name"] = title
	if beaten_before < 0:
		beaten_before = _beaten()
	if clears < 0:
		var m := _meta()
		clears = Artifacts.clears(m) if m else 0
	apply_ng(Tune.table("boss_ng"))
	apply_stages(Navi.boss_stages(boss_id) if navi_plugged() else [])
	st = "idle"

func _ready() -> void:
	super()
	_fx = Node2D.new()
	_fx.top_level = true
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	_ui = Node2D.new()
	_ui.top_level = true
	_ui.z_index = Ward.Z + 2
	_ui.draw.connect(_draw_ui)
	add_child(_ui)
	_crowd_fx = Node2D.new()
	_crowd_fx.top_level = true
	_crowd_fx.draw.connect(_draw_crowd)
	add_child(_crowd_fx)
	bar = BossBar.attach(self)
	_place_cache.call_deferred()
	arena = BossArena.attach(self)

## Puts the finisher's cache into the arena (once, after the boss is placed).
func _place_cache() -> void:
	if cache == null and is_inside_tree():
		cache = FinisherCache.place_for(self)

func is_winding() -> bool:
	return not dead and (st.ends_with("_w") or st == "roar")

## БС-2: the box blows land in: the body's w/h grown by the drawn scale
## around her feet (what the player sees is what he hits). Pure on w, h, scale.
static func scaled_box(pos: Vector2, bw: float, bh: float, k: float) -> Rect2:
	var sw := bw * maxf(k, 1.0)
	var sh := bh * maxf(k, 1.0)
	return Rect2(pos.x - sw / 2.0, pos.y - sh, sw, sh)

func hurt_rect() -> Rect2:
	return scaled_box(position, w, h, vis_scale)

## The box her body touches the hero with: the unscaled w/h (fair to dodge).
func touch_rect() -> Rect2:
	return Rect2(position.x - w / 2.0, position.y - h, w, h)

func _touch_hero() -> void:
	# path to 9 F.7: while the stage-change ward holds the boss cannot be hurt, so
	# its body does not hurt either (bot9g: about 4 hp a Кикимора fight came from
	# touching her roar)
	if damage_immune():
		return
	var c := contact_damage()
	if passive_touch():
		# boss mash fix: a boss's standing body hurts too (boss_contact_idle_mult)
		c *= Tune.f("boss_contact_idle_mult")
	var p := hero()
	if c <= 0.0 or p == null or p.dead:
		return
	var pr := Rect2(p.position.x - Player.W / 2.0, p.position.y - Player.H, Player.W, Player.H)
	if pr.intersects(touch_rect()):
		hurt_hero(c, Hit.Kind.CONTACT)

## A boss_crowd_* tuning value, or this boss's crowd_<key> override.
func crowd_k(key: String) -> float:
	return float(stats.get("crowd_" + key, Tune.f("boss_crowd_" + key)))

## True when a hero at `hp_pos` (feet) stands within crowd_pad px of the box
## `r` (the boss's hurt box) at its height. A box far off the map (Горыныч with
## no head down) is never crowded. Pure.
static func crowded(r: Rect2, hp_pos: Vector2, pad: float) -> bool:
	if r.position.x < -50000.0 or r.size.x <= 0.0:
		return false
	var gap := maxf(r.position.x - hp_pos.x, hp_pos.x - r.end.x)
	return gap <= pad and hp_pos.y >= r.position.y - 40.0 and hp_pos.y <= r.end.y + 80.0

## Counts the time the hero has stood close (gone: it falls twice as fast);
## returns true when the stomp should start: the count reached `need` and the
## boss is between moves (idle or staggered), or 2.5 s past `need` whatever it
## is doing. Pure.
static func crowd_step(t: float, dt: float, close: bool, need: float, between: bool) -> Vector2:
	var nt := t + dt if close else maxf(0.0, t - 2.0 * dt)
	var go := nt >= need and (between or nt >= need + 2.5)
	return Vector2(nt, 1.0 if go else 0.0)

## Mash fix (2026-12-01): the close-range stomp. While it winds the boss holds
## still and no stagger stops it (super armour); the tick is taken. Otherwise
## counts the hero's time up close and starts the stomp. Not while dead, in the
## phase-change ward, in the intro or with no hero.
func _pre_behave(dt: float) -> bool:
	if dead or damage_immune() or poster_t > 0.0 or not introduced:
		crowd_w = 0.0
		return false
	if crowd_w > 0.0:
		stun = 0.0
		vel.x = 0.0
		crowd_w -= dt
		if crowd_w <= 0.0:
			_crowd_fire()
		if _crowd_fx:
			_crowd_fx.queue_redraw()
		return true
	if crowd_cd > 0.0:
		crowd_cd -= dt
		return false
	var p := hero()
	if p == null or p.dead:
		crowd_t = 0.0
		return false
	var r := hurt_rect()
	var step := crowd_step(crowd_t, dt, crowded(r, p.position, crowd_k("pad")), crowd_k("time"), st == "idle" or stun > 0.0)
	crowd_t = step.x
	if step.y > 0.0:
		crowd_t = 0.0
		crowd_w = crowd_k("wind")
		crowd_x = r.get_center().x
		stun = 0.0
		vel.x = 0.0
		crowd_n += 1
		if _crowd_fx:
			_crowd_fx.queue_redraw()
		return true
	return false

## The stomp lands: dmg x crowd_dmg_mult and a push away (plus a lift) on a
## hero on the ground within the zone; a dust impact either way.
func _crowd_fire() -> void:
	crowd_w = 0.0
	crowd_cd = crowd_k("cd")
	var g := position.y
	if is_inside_tree():
		BossFx.impact(_crowd_fx, Vector2(crowd_x, g), { "kind": "dust", "size": crowd_half() * 1.2 })
	var p := hero()
	if p == null or p.dead or not stomp_hits(p.position, p.is_on_floor(), crowd_x, crowd_half(), g):
		return
	var hit := Hit.make(Hit.Kind.STRIKE, float(stats.get("dmg", 18.0)) * crowd_k("dmg_mult") * dmg_mult(), crowd_x, 0.0)
	hit.source = self
	if p.hurt(hit) > 0.0:
		var dir := signf(p.position.x - crowd_x) if p.position.x != crowd_x else float(-face)
		p.velocity.x = dir * crowd_k("push")
		p.velocity.y = -crowd_k("lift")

## True when the stomp centred at `cx` on ground `g` with half-width `half`
## hits a hero with feet at `hp_pos`: on the ground (a jump clears it), inside
## the zone. Pure.
static func stomp_hits(hp_pos: Vector2, on_floor: bool, cx: float, half: float, g: float) -> bool:
	return on_floor and absf(hp_pos.x - cx) <= half and absf(hp_pos.y - g) <= 120.0

## Half the stomp zone's width: half the hurt box plus crowd_reach.
func crowd_half() -> float:
	var r := hurt_rect()
	var half := r.size.x / 2.0 if r.size.x > 2.0 and r.position.x > -50000.0 else w / 2.0
	return half + crowd_k("reach")

## The stomp's telegraph: a ground band in the threat colour that fills as the
## wind-up runs out, white in the last windup_blink s (design/art boss attack
## style: zone in the threat colour, white just before the blow).
func _draw_crowd() -> void:
	if crowd_w <= 0.0 or dead:
		return
	var wind := maxf(crowd_k("wind"), 0.01)
	var k := 1.0 - clampf(crowd_w / wind, 0.0, 1.0)
	var col := threat_col(crowd_w)
	var half := crowd_half()
	var g := position.y
	var band := Rect2(crowd_x - half, g - 10.0, half * 2.0, 14.0)
	_crowd_fx.draw_rect(band, Color(col, zone_fill(k)))
	_crowd_fx.draw_rect(band, Color(col, 0.9), false, 2.0)
	var inner := half * k
	_crowd_fx.draw_rect(Rect2(crowd_x - inner, g - 10.0, inner * 2.0, 14.0), Color(col, 0.35))

## dmg ×contact_mult, in the lunge ×lunge_contact_mult (§3.8).
func contact_damage() -> float:
	return stat("dmg") * (stat("lunge_contact_mult") if st == "lunge" else stat("contact_mult"))

func _behave(dt: float) -> void:
	if intro_hold(dt):
		return
	think(dt, hero_pos())
	_water_on_hero(dt)
	_redraw_fx()

## The wake: the intro line, and (poster_on) the lubok poster (БС-3). True while
## she holds still under the poster: the caller skips her thinking this tick.
func intro_hold(dt: float) -> bool:
	if not introduced:
		introduced = true
		# User request 2026-12-01: the intro is a dialogue box the player
		# closes (BossIntro), shown after the poster; no line over her.
		_intro_parts = intro_parts()
		if poster_on and BossPoster.show_for(self) != null:
			poster_t = Tune.f("boss_poster_time")
	if poster_t <= 0.0 and not _intro_parts.is_empty():
		var parts := _intro_parts
		_intro_parts = []
		if BossIntro.open_for(self, parts) == null:
			say(String(parts[0].get("text", "")))
	if poster_t <= 0.0:
		return false
	poster_t -= dt
	vel.x = 0.0
	_redraw_fx()
	return true

func _after_hurt(_hit: Hit) -> void:
	if hp <= 0.0:
		return
	var frac := hp / maxf(max_hp, 1.0)
	for i in summons_crossed(frac, stats.get("summon_marks", []), summons_done):
		summon_queue.append(i)
		summons_done = i + 1
	var p := phase_for(frac, stats.get("phase_marks", []))
	if p > phase:
		hp = shift_hp(hp, max_hp, stats.get("phase_marks", []), p)
		phase = p
		phase_changed.emit(p)
		_begin_shift()
		var k := NaviStage.stage_of(p, base_marks) if not stage_rows.is_empty() else 0
		if k > stage_i:
			_enter_stage(k)
		else:
			_enter_rage()

## hp after the blow that moved the boss into phase `p`: the overflow past that
## phase's mark is lost (hp stays one point under it), so a burst never skips a
## phase change (pure).
static func shift_hp(hp_now: float, hp_max: float, marks: Array, p: int) -> float:
	if p < 2 or p - 2 >= marks.size():
		return hp_now
	return maxf(hp_now, float(marks[p - 2]) * hp_max - 1.0)  # one point under: the phase is entered

## Frees this boss's shots among the children of `parent` (the world): at
## its death and at a phase change. Returns how many went.
func clear_shots_in(parent: Node) -> int:
	var n := 0
	for c in parent.get_children():
		if c is EnemyShot and (c as EnemyShot).source == self and not c.is_queued_for_deletion():
			c.queue_free()
			n += 1
	return n

## Starts the phase-change immunity: roar_time (+ phase_immune_extra, 0 by default)
## seconds, the length of the roar it covers.
func _begin_shift() -> void:
	shift_len = float(stats.get("roar_time", 1.2)) + float(stats.get("phase_immune_extra", 0.0))
	shift_end = anim + shift_len
	immune_ping = 0.0
	# path to 9 F.7: a boss that cannot be hurt does not hurt either; its shots
	# still in the air fizzle (bot10h/bot11h: 2 deaths each to a Кикимора
	# throw that landed during her phase-change roar)
	if world:
		clear_shots_in(world)
	if not is_inside_tree():
		return
	if _ward == null:
		_ward = Node2D.new()
		_ward.z_as_relative = false
		_ward.z_index = Ward.Z + 1
		add_child(_ward)
		_ward.draw.connect(_draw_ward)
	if not get_tree().process_frame.is_connected(_ward_tick):
		get_tree().process_frame.connect(_ward_tick)

func _ward_tick() -> void:
	immune_ping = maxf(0.0, immune_ping - get_process_delta_time())
	if _ward:
		_ward.queue_redraw()
	if dead or anim >= shift_end + 0.1 or not is_inside_tree():
		_ward_stop()

func _exit_tree() -> void:
	_ward_stop()

func _ward_stop() -> void:
	if is_inside_tree() and get_tree().process_frame.is_connected(_ward_tick):
		get_tree().process_frame.disconnect(_ward_tick)
	if _ward:
		_ward.queue_redraw()

func _draw_ward() -> void:
	var at := Vector2(0.0, -h * vis_scale / 2.0)
	_draw_shift(_ward, at)
	if shift_end < 0.0 or anim >= shift_end or dead:
		return
	var left := shift_end - anim
	var look := Vector2.ZERO
	if world and is_instance_valid(world.player):
		look = (world.player.position - (position + at)).normalized()
	PhaseFx.draw(_ward, phase_fx_row(), at, h * vis_scale / 2.0, maxf(w, h) * 0.72 * vis_scale, anim,
		shift_len - left, clampf(left / maxf(shift_len, 0.01), 0.0, 1.0), immune_ping, look)

## This boss's phase-change motif row (assets/data/phase_fx.json, PhaseFx).
func phase_fx_row() -> Dictionary:
	if _fx_row.is_empty():
		_fx_row = PhaseFx.row_for(Tune.table(PhaseFx.TABLE), boss_id)
	return _fx_row

func damage_immune() -> bool:
	return not dead and anim < shift_end

func on_immune_hit(_hit: Hit) -> void:
	immune_ping = 0.25

## The phase-change ward: a shock ring at the start, then a turning rune ring
## in the boss's eye colour that fades as the immunity runs out; a blow on it
## flashes the ring (immune_ping).
func _draw_shift(c: CanvasItem, at: Vector2) -> void:
	if shift_end < 0.0 or anim >= shift_end or dead:
		return
	var left := shift_end - anim
	var k := clampf(left / maxf(shift_len, 0.01), 0.0, 1.0)
	var since := shift_len - left
	var eye := PhaseFx.ring_colour(phase_fx_row(), Color(String(stats.get("rage_eye", stats.get("eye", "#ffd27a")))))
	var r := maxf(w, h) * 0.72 * vis_scale
	if since < 0.5:
		var q := since / 0.5
		c.draw_arc(at, r * (0.6 + 2.2 * q), 0.0, TAU, 64, Color(eye, 0.85 * (1.0 - q)), 14.0 * (1.0 - q) + 2.0)
	c.draw_circle(at, r, Color(eye, 0.10 * k + 0.25 * immune_ping))
	var segs := 8
	for i in segs:
		var a0 := anim * 1.8 + TAU * float(i) / segs
		c.draw_arc(at, r, a0, a0 + TAU / segs * 0.6, 12, Color(eye, 0.35 + 0.5 * k + immune_ping), 6.0)
	c.draw_arc(at, r * 0.82, -anim * 1.2, -anim * 1.2 + TAU * 0.75, 32, Color(1.0, 0.95, 0.8, 0.25 + 0.4 * k), 3.0)

func _dead_tick(dt: float) -> void:
	if not _death_done:
		_death_done = true
		remove_from_group("enemies")
		hazards.clear()
		water = 0.0
		for m in minions:
			if is_instance_valid(m):
				m.remove_from_group("enemies")
				m.queue_free()
		minions.clear()
		if world:
			clear_shots_in(world)
			world.request_hitstop(stat("death_hitstop"))
			world.add_shake(stat("death_shake"))
		if finisher_on:
			finisher = BossFinisher.start_for(self)
		if finisher:
			var fr := finisher.row
			say(String(fr.get("kneel_line", "")), float(fr.get("kneel_line_time", 3.0)))
			# Without the weapon yet: the hint again, and the cache calls.
			if not finisher.has_item():
				BossFinisher.show_hint(self)
				if cache and is_instance_valid(cache):
					cache.ping()
		else:
			say(story_line("defeat"), stat("death_linger"))
	if finisher and is_instance_valid(finisher) and not finisher.is_done():
		# Kneeling (BossFinisher): the body holds the finisher's death progress.
		line_t -= dt
		_linger = finisher.death_k * stat("death_linger")
		modulate.a = finisher.boss_alpha
		_redraw_fx()
		return
	if finisher_over:
		queue_free()
		return
	_linger += dt
	line_t -= dt
	_tick_line_queue()
	_redraw_fx()
	if _linger >= stat("death_linger"):
		queue_free()

# ---------------- behaviour ----------------

## Shows `text` over her for `time` s (line_time by default). Empty text = none.
func say(text: String, time: float = -1.0) -> void:
	if text == "":
		return
	line = text
	line_t = stat("line_time") if time < 0.0 else time

## Timer speed-up of the current phase (§3.8: ×1.3 in phase 2; phase 3, when
## the row has a third phase mark, uses "phase_fast_3").
func fast() -> float:
	if stage_i > 0:
		return stage_fast_k / maxf(ng_wind, 0.1)
	var k := 1.0
	if phase >= 3 and stats.has("phase_fast_3"):
		k = stat("phase_fast_3")
	elif phase >= 2:
		k = stat("phase_fast")
	return k / maxf(ng_wind, 0.1)

## One tick of the state machine and the hazards; reads no nodes except through
## hurt_hero() (a no-op without a hero), so tests drive it directly.
func think(dt: float, hp_pos: Vector2) -> void:
	if navi_think(dt, hp_pos):
		return
	t -= dt
	line_t -= dt
	_tick_line_queue()
	drain_t -= dt
	var dx := hp_pos.x - position.x
	if st != "lunge":
		face = int(signf(dx)) if dx != 0.0 else face
	var mw := stat("min_windup")
	match st:
		"idle":
			vel.x = face * stat("walk_speed") if absf(dx) > stat("walk_keep") else 0.0
			if t <= 0.0:
				vel.x = 0.0
				if not summon_queue.is_empty():
					st = "summon_w"
					t = windup(stat("summon_wind"), fast(), mw)
				elif ng_pick(hp_pos):
					pass
				else:
					var rows: Array = stats.get("weights", [])
					var a := ATTACKS[roll_attack(rows[mini(phase, rows.size()) - 1])]
					attack_log.append(a)
					st = a + "_w"
					t = windup(stat(a + "_wind"), fast(), mw)
		"throw_w":
			vel.x = 0.0
			if t <= 0.0:
				_throw(hp_pos)
				_rest(0.0)
		"pend_w":
			vel.x = 0.0
			if t <= 0.0:
				_pendulums(hp_pos)
				_rest(stat("pend_rest_add"))
		"lunge_w":
			vel.x = 0.0
			if t <= 0.0:
				st = "lunge"
				t = stat("lunge_time")
				ldir = face
		"lunge":
			vel.x = ldir * stat("lunge_speed")
			var wall := room_w > 0.0 and ((ldir < 0 and position.x < stat("lunge_wall")) or (ldir > 0 and position.x > room_w - stat("lunge_wall")))
			if t <= 0.0 or wall:
				vel.x = 0.0
				if world:
					world.add_shake(stat("lunge_shake"))
				_rest(0.0)
		"wave_w":
			vel.x = 0.0
			if t <= 0.0:
				for d: int in [-1, 1]:
					hazards.append({ "kind": "wave", "x": position.x + d * w * 0.5, "dir": d, "t": stat("wave_life"), "hit": false })
				_rest(0.0)
		"summon_w":
			vel.x = 0.0
			if t <= 0.0:
				_summon(summon_queue.pop_front())
				_rest(0.0)
		"roar":
			vel.x = 0.0
			if t <= 0.0:
				_rest(0.0)
	if st.begins_with("ng_"):
		_ng_tick(dt, hp_pos)
	_tick_water(dt)
	_tick_hazards(dt, hp_pos)

func _rest(extra: float) -> void:
	st = "idle"
	t = rest_time(stat("rest"), extra, fast(), stage_rest_s if stage_i > 0 else -1.0, Tune.data)

## The punish window after an attack (balance pass 3): (rest + extra) × pace / fast,
## or (stage_rest + extra) × pace in a Навья стадия (stage_rest >= 0), never
## under the tuning boss_rest_floor / boss_stage_rest_floor. pace is tuning
## boss_rest_mult (boss pace 2026-12-02, the player: bosses spam attacks). Pure.
## E.g. rest 0.9 x Ярость 0.55, fast 1.45 x NG 1/0.8 -> 0.27 s raw, held at the floor.
static func rest_time(rest: float, extra: float, fast_k: float, stage_rest: float, tune: Dictionary) -> float:
	var pace := float(tune.get("boss_rest_mult", 1.0))
	if stage_rest >= 0.0:
		return maxf((stage_rest + extra) * pace, float(tune.get("boss_stage_rest_floor", 0.0)))
	return maxf((rest + extra) * pace / maxf(fast_k, 0.01), float(tune.get("boss_rest_floor", 0.0)))

## Death sheet progress the skin shows (DrawnEnemyVisual): the finisher's
## while she kneels, -1 = the sheet plays on its own.
func death_k() -> float:
	if finisher and is_instance_valid(finisher) and not finisher.is_done():
		return finisher.death_k
	return -1.0

## Full Надлом on the boss (plan Б-1, БС-4; called by the break meter): in
## her last phase she falls to her knees at once through the normal death
## path (rewards, kill events) and the finisher opens; true then. Earlier
## phases return false and the meter gives its usual «надломлен».
func on_break() -> bool:
	if dead or not finisher_on or phase < last_phase():
		return false
	var h := Hit.make(Hit.Kind.STRIKE, hp + 1.0, position.x - float(face), 0.0)
	h.source = hero()
	hurt(h)
	return dead

## The last phase number: 1 + the phase marks of her row.
func last_phase() -> int:
	return 1 + (stats.get("phase_marks", []) as Array).size()

## The finisher scene ended (BossFinisher._finish()): the body goes.
func on_finisher_done() -> void:
	finisher_over = true
	finisher = null

func _enter_rage() -> void:
	if arena:
		arena.shift(phase)
	if phase >= 3 and finisher_on and stage_rows.is_empty():
		BossFinisher.show_hint(self)
	st = "roar"
	t = stat("roar_time")
	vel.x = 0.0
	var ls: Dictionary = stats.get("lines", {})
	say(String(ls.get("rage_%d" % phase, ls.get("rage", "%s в ярости" % title))))
	if world:
		world.request_hitstop(stat("phase_hitstop"))
		world.add_shake(stat("phase_shake"))
		world.add_flash(stat("phase_flash"))

func _throw(hp_pos: Vector2) -> void:
	var ns: Array = stats.get("throw_n", [3])
	var n := int(ns[mini(phase, ns.size()) - 1])
	var from := Vector2(position.x + face * w * 0.35, position.y - stat("throw_hand_y"))
	for i in n:
		var tx := hp_pos.x + (float(i) - float(n - 1) / 2.0) * stat("throw_gap")
		var ft := stat("throw_flight") + i * stat("throw_flight_step")
		hazards.append({ "kind": "clod", "p": from, "v": Vector2((tx - from.x) / ft, -stat("throw_up")),
			"t": stat("throw_life"), "b": int(stat("throw_bounces")), "spin": 0.0 })

func _pendulums(hp_pos: Vector2) -> void:
	var rows: Array = stats.get("pend_offsets", [[0]])
	var edge := stat("pend_edge")
	for o: Variant in rows[mini(phase, rows.size()) - 1]:
		var x := hp_pos.x + float(o)
		if room_w <= 0.0 or (x > edge and x < room_w - edge):
			hazards.append({ "kind": "pend", "x": x, "t": 0.0, "hit": false })

func _summon(i: int) -> void:
	drain_t = stat("water_drain")
	var rows: Array = stats.get("summons", [])
	if i < 0 or i >= rows.size():
		return
	var kinds: Array = rows[i]
	for j in kinds.size():
		var e := EnemyRoster.make(String(kinds[j]))
		if e == null:
			continue
		var side := -1.0 if j % 2 == 0 else 1.0
		var x := clampf(position.x + side * stat("summon_dx") * float(1 + (j >> 1)), 80.0, room_w - 80.0 if room_w > 0.0 else INF)
		var y := ground()
		if bool(Tune.row("enemies", String(kinds[j])).get("flies", false)):
			y = stat("summon_fly_y")
		minions.append(e)
		if world:
			world.spawn_enemy(e, Vector2(x, y), -1, false, rng.randi())
		else:
			e.position = Vector2(x, y)

## Target water level: water_h in phase 2 unless drained after a summon.
func water_target() -> float:
	if tide_t > 0.0:
		return ngv("water_h", stat("water_h")) if ng_row.get("id") == "kik_tide" else stat("water_h")
	return stat("water_h") if phase >= 2 and drain_t <= 0.0 else 0.0

## NG+ «Прилив»: seconds of the tide left (rise + hold), then it drains.
var tide_t: float = 0.0
var tide_drain: float = 0.0

func _tick_water(dt: float) -> void:
	var rate := stat("water_h") / maxf(stat("water_rise"), 0.01)
	if tide_t > 0.0:
		tide_t -= dt
		rate = ngv("water_h", 150.0) / maxf(ngv("rise", 1.0), 0.01)
	elif tide_drain > 0.0:
		tide_drain -= dt
		rate = ngv("water_h", 150.0) / maxf(ngv("drain", 1.5), 0.01)
	water = move_toward(water, water_target(), rate * dt)

## Bog water on the hero: ×water_slow of his own move (undone after his tick,
## Player runs first, priority -1) and water_dps as one hit per water_tick s.
func _water_on_hero(dt: float) -> void:
	var p := hero()
	if p == null or p.dead or water <= 1.0:
		_water_tick = 0.0
		return
	if p.position.y < ground() - water:
		_water_tick = 0.0
		return
	var nx := p.position.x - p.velocity.x * dt * (1.0 - stat("water_slow"))
	if room_w > 0.0:
		nx = clampf(nx, Player.W, room_w - Player.W)
	p.position.x = nx
	_water_tick += dt
	if _water_tick >= stat("water_tick"):
		_water_tick -= stat("water_tick")
		var keep := p.velocity
		# A tick of the water, not a blow: the hero keeps his motion.
		hurt_hero(stat("water_dps") * stat("water_tick"), Hit.Kind.TICK)
		p.velocity = keep

func _tick_hazards(dt: float, hp_pos: Vector2) -> void:
	var ground := ground()
	var hc := hp_pos - Vector2(0, Player.H / 2.0)
	var dmg := stat("dmg")
	for hz: Dictionary in hazards:
		match String(hz.kind):
			"clod":
				hz.t -= dt
				var v: Vector2 = hz.v
				v.y += stat("throw_g") * dt
				var p: Vector2 = hz.p + v * dt
				var r := stat("throw_r")
				if p.y > ground - r:
					p.y = ground - r
					if int(hz.b) > 0:
						v.y = -absf(v.y) * stat("throw_bounce_k")
						hz.b = int(hz.b) - 1
					else:
						hz.t = 0.0
				hz.v = v
				hz.p = p
				hz.spin = float(hz.spin) + dt * 10.0
				if room_w > 0.0 and (p.x < 0.0 or p.x > room_w):
					hz.t = 0.0
				if hz.t > 0.0 and p.distance_to(hc) < r + Tune.f("shot_hit_r") and _hero_open():
					hurt_hero(dmg * float(hz.get("dmgk", stat("throw_dmg_mult"))), Hit.Kind.PROJECTILE)
					hz.t = 0.0
				if hz.t <= 0.0:
					fx_burst("glob", p, "hit", BossFx.MID, r * 5.0)
			"pend":
				hz.t += dt
				var warn := float(hz.get("warn", stat("pend_warn")))
				if not hz.hit and hz.t > warn and hz.t < warn + float(hz.get("act", stat("pend_act"))) \
						and absf(hp_pos.x - float(hz.x)) < float(hz.get("w", stat("pend_w"))) / 2.0 + Player.W / 2.0 and _hero_open():
					hz.hit = true
					hurt_hero(dmg * float(hz.get("dmgk", stat("pend_dmg_mult"))), Hit.Kind.PROJECTILE)
				if absf(hz.t - warn) < dt and world:
					world.add_shake(6.0)
			"wave":
				if float(hz.get("wait", 0.0)) > 0.0:
					hz.wait = float(hz.wait) - dt
					continue
				hz.t -= dt
				hz.x = float(hz.x) + int(hz.dir) * float(hz.get("v", stat("wave_speed"))) * dt
				if room_w > 0.0 and (hz.x < 0.0 or hz.x > room_w):
					hz.t = 0.0
				if not hz.hit and absf(hp_pos.x - float(hz.x)) < float(hz.get("w", stat("wave_w"))) \
						and hp_pos.y > ground - float(hz.get("h", stat("wave_h"))) and _hero_open():
					hz.hit = true
					hurt_hero(dmg * float(hz.get("dmgk", stat("wave_dmg_mult"))), Hit.Kind.PROJECTILE)
	var pend_end := stat("pend_warn") + stat("pend_act") + 0.2
	hazards.assign(hazards.filter(func(hz: Dictionary) -> bool:
		if hz.kind == "pend":
			return float(hz.t) < float(hz.get("warn", stat("pend_warn"))) + float(hz.get("act", stat("pend_act"))) + 0.2
		return float(hz.t) > 0.0))

## True when the hero can be hit right now (no hero in tests counts as open).
func _hero_open() -> bool:
	var p := hero()
	return p == null or (not p.dead and p.inv <= 0.0 and p.dash_t <= 0.0)

# ---------------- light and drawing ----------------

func _redraw_fx() -> void:
	if _fx:
		_fx.queue_redraw()
	if _ui:
		_ui.queue_redraw()

func _draw() -> void:
	if _skin_draw():
		stats["eye"] = String(stats.rage_eye) if phase >= 2 else String(stats.eye)
		return
	if dead:
		var k := clampf(_linger / maxf(stat("death_linger"), 0.01), 0.0, 1.0)
		draw_set_transform(Vector2(0, h * 0.6 * k), 0.0, Vector2(face, 1.0 - 0.6 * k))
	else:
		_draw_windup_glow()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(face, 1))
	var wind := is_winding()
	var hunch := -10.0 if wind else (16.0 if st == "lunge" else 6.0 + sin(anim * 1.5) * 3.0)
	var c := Color.WHITE if flash > 0.0 else Color(String(stats.color))
	var body := PackedVector2Array([Vector2(-w * 0.45, 0), Vector2(-w * 0.5, -h * 0.45), Vector2(-w * 0.3 + hunch, -h * 0.85),
		Vector2(hunch, -h), Vector2(w * 0.3 + hunch, -h * 0.88), Vector2(w * 0.42, -h * 0.4), Vector2(w * 0.38, 0)])
	draw_colored_polygon(body, c)
	var hair := Color(String(stats.hair))
	for i in 7:
		var hx := -w * 0.3 + hunch + i * w * 0.1
		var sway := sin(anim * 2.0 + i) * 6.0
		draw_line(Vector2(hx, -h * 0.95), Vector2(hx - 10 + sway, -h * 0.35 + i * 6.0), hair, 5.0)
	# spindle staff: raised high in wind-ups, forward in the lunge
	var arm := Vector2(w * 0.3 + hunch, -h * 0.7)
	var tip := arm + (Vector2(10, -h * 0.6) if wind else (Vector2(w * 0.9, -10) if st == "lunge" else Vector2(20, h * 0.65)))
	draw_line(arm, tip, Color(String(stats.staff)), 6.0)
	draw_circle(tip, 9.0, Color(String(stats.eye), 0.9 if wind else 0.4))
	_draw_windup_outline(body)
	var eye := Color(String(stats.rage_eye)) if phase >= 2 else Color(String(stats.eye))
	stats["eye"] = eye.to_html(false)
	if not dead:
		_draw_eyes(Vector2(hunch + 8, -h * 0.86), Vector2(hunch + 26, -h * 0.84), 4.5, face)
	_draw_overlay()

## Hazards and water, world space, above the room and the hero.
func _draw_fx() -> void:
	var ground := ground()
	var room_x := room_w if room_w > 0.0 else 4000.0
	if water > 0.5:
		var top := ground - water
		_fx.draw_rect(Rect2(0, top, room_x, water), Color(0.16, 0.3, 0.22, 0.55))
		var pts := PackedVector2Array()
		var x := 0.0
		while x <= room_x:
			pts.append(Vector2(x, top + sin(x * 0.03 + anim * 3.0) * 3.0))
			x += 24.0
		_fx.draw_polyline(pts, Color(0.55, 0.8, 0.5, 0.8), 3.0)
	var eye := Color(String(stats.get("eye", "#c8f07a")))
	var warn := stat("pend_warn")
	for hz: Dictionary in hazards:
		match String(hz.kind):
			"clod":
				var p: Vector2 = hz.p
				var r := stat("throw_r")
				_fx.draw_circle(p, r * 2.2, Color(GameSettings.threat(), 0.3))
				_fx.draw_arc(p, r * 2.2, 0.0, TAU, 24, GameSettings.threat(), 3.0)
				var v: Vector2 = hz.v
				if not BossFx.draw_shot(_fx, fx_id(), "glob", BossFx.frame_loop(BossFx.row(fx_id(), "glob"), "fly", anim), p,
						r * 5.0, v.angle(), false, Vector2(0.62, 0.5), v, BossFx.shot_hue(fx_id(), "glob"), anim):
					_fx.draw_circle(p, r, Color("#4a3b26"))
					var s := float(hz.spin)
					_fx.draw_line(p + Vector2(cos(s), sin(s)) * r, p - Vector2(cos(s), sin(s)) * r, Color("#7d9a5f"), 3.0)
			"pend":
				var px := float(hz.x)
				var top := stat("pend_top")
				var hw := float(hz.get("w", stat("pend_w"))) / 2.0
				warn = float(hz.get("warn", stat("pend_warn")))
				if float(hz.t) < 0.0:
					continue
				if float(hz.t) < warn:
					# fix-plan P1-2 (2): the settings' threat colour, fill 0.15 -> 0.5
					# over the warning, an opaque 4 px edge, white in the last blink
					var k := float(hz.t) / warn
					var th := threat_col(warn - float(hz.t))
					# final review: no flat debug box — a light shaft that fades
					# upward, inked side edges and a mark on the ground
					var fa := zone_fill(k)
					var clear := Color(th, 0.0)
					_fx.draw_polygon(PackedVector2Array([Vector2(px - hw, top), Vector2(px + hw, top), Vector2(px + hw, ground), Vector2(px - hw, ground)]),
						PackedColorArray([clear, clear, Color(th, fa), Color(th, fa)]))
					for ex: float in [px - hw, px + hw]:
						_fx.draw_polygon(PackedVector2Array([Vector2(ex - 3.5, top), Vector2(ex + 3.5, top), Vector2(ex + 3.5, ground), Vector2(ex - 3.5, ground)]),
							PackedColorArray([Color(0.03, 0, 0, 0), Color(0.03, 0, 0, 0), Color(0.03, 0, 0, 0.9), Color(0.03, 0, 0, 0.9)]))
						_fx.draw_polygon(PackedVector2Array([Vector2(ex - 2.0, top), Vector2(ex + 2.0, top), Vector2(ex + 2.0, ground), Vector2(ex - 2.0, ground)]),
							PackedColorArray([clear, clear, th, th]))
					var mr := hw * (0.55 + 0.45 * k)
					_fx.draw_set_transform(Vector2(px, ground - 4.0), 0.0, Vector2(1.0, 0.28))
					_fx.draw_circle(Vector2.ZERO, mr + 4.0, Color(0.03, 0.0, 0.0, 0.7))
					_fx.draw_circle(Vector2.ZERO, mr, Color(th, 0.85))
					_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					var k2 := clampf((float(hz.t) - warn) / float(hz.get("act", stat("pend_act"))), 0.0, 1.0)
					var by := lerpf(top, ground - 30.0, minf(k2 * 2.0, 1.0))
					_fx.draw_line(Vector2(px, top), Vector2(px, by), Color("#0e0a08"), 6.0)
					_fx.draw_line(Vector2(px, top), Vector2(px, by), Color("#8a7448"), 3.0)
					# the painted kudel ball on its thread (the thread part overlaps the rope)
					if BossFx.draw(_fx, fx_id(), "tow_pendulum", 1, Vector2(px, by + 40.0), hw * 2.0 / 0.3 * 0.7):
						continue
					# a sharpened bog stake, inked like the master image
					var stake := PackedVector2Array([Vector2(px - hw, by), Vector2(px + hw, by), Vector2(px, by + 34.0)])
					var ink := PackedVector2Array([Vector2(px - hw - 4.0, by - 3.0), Vector2(px + hw + 4.0, by - 3.0), Vector2(px, by + 40.0)])
					_fx.draw_colored_polygon(ink, Color("#0e0a08"))
					_fx.draw_colored_polygon(stake, Color("#6b4a2a"))
					_fx.draw_colored_polygon(PackedVector2Array([Vector2(px - hw, by), Vector2(px - hw * 0.2, by), Vector2(px, by + 34.0)]), Color("#9a7448"))
			"wave":
				var wx := float(hz.x)
				var wh := float(hz.get("h", stat("wave_h")))
				if float(hz.get("wait", 0.0)) > 0.0:
					var th2 := threat_col(float(hz.wait))
					_fx.draw_circle(Vector2(wx, ground - 8.0), 12.0, Color(0.03, 0.0, 0.0, 0.9))
					_fx.draw_circle(Vector2(wx, ground - 8.0), 9.0, th2)
					continue
				var life := maxf(stat("wave_life"), 0.01)
				var wr := BossFx.row(fx_id(), "bog_wave")
				if BossFx.draw(_fx, fx_id(), "bog_wave", BossFx.frame_k(wr, "", 1.0 - float(hz.t) / life), Vector2(wx, ground + 6.0),
						wh * 2.0, 0.0, int(hz.dir) < 0):
					continue
				_fx.draw_colored_polygon(PackedVector2Array([Vector2(wx - stat("wave_w") * int(hz.dir), ground), Vector2(wx, ground - wh),
					Vector2(wx + stat("wave_w") * 0.6 * int(hz.dir), ground)]), Color(0.3, 0.5, 0.3, 0.9))
				_fx.draw_circle(Vector2(wx, ground - wh), 6.0, Color(eye, 0.8))

## The boss whose painted effects this one draws (assets/art/fx/bosses/boss_fx.json).
func fx_id() -> String:
	return boss_id

## A one-off painted burst (BossFx.spawn) on the hazard layer, world space.
func fx_burst(fx_name: String, at: Vector2, ph: String = "", anchor: Vector2 = BossFx.FOOT, height: float = -1.0,
		flip: bool = false, fps: float = 14.0) -> void:
	BossFx.spawn(_fx, fx_id(), fx_name, at, ph, fps, height, flip, anchor)

## Danger-zone fill alpha at warning progress k (0..1): 0.15 -> 0.5. Pure.
static func zone_fill(k: float) -> float:
	return lerpf(0.15, 0.5, clampf(k, 0.0, 1.0))

## The threat colour, white in the last windup_blink s before the blow (`left`).
static func threat_col(left: float) -> Color:
	return Color(1.0, 0.97, 0.92) if left <= Tune.f("windup_blink") else GameSettings.threat()

## A boss's health is the screen BossBar only: no bar over its head.
func shows_world_bar() -> bool:
	return false

## What the screen boss bar shows (UX-5, BossBar): {name, weak, colour,
## marks, hp_k, trophy, trophy_colour}. Display data only.
func bar_info() -> Dictionary:
	var bar_c := Color("#c8503e") if phase >= 2 else Color("#7fae5a")
	if stage_i > 0:
		bar_c = stage_look.glow
	var ttl := Loc.t(title) if stage_i <= 0 else "%s · %s" % [Loc.t(title), Loc.t(String(stage_row.get("name", "")))]
	# CD-5 / SD-02: the «Слабость:» line is gone (glyphs in light instead).
	var weak := ""
	return { "name": ttl, "weak": weak, "colour": bar_c, "marks": stats.get("phase_marks", []),
		"hp_k": maxf(hp, 0.0) / maxf(max_hp, 1.0), "trophy": trophy_name, "trophy_colour": trophy_colour, "art": "boss" }

## World point the line bubble points at: just over the head.
func bubble_anchor() -> Vector2:
	return position + Vector2(0, -h * maxf(vis_scale, 1.0) - 16.0)

## Over-the-room world layer: only the Навь entry ring now (the bar, the
## name and the line moved to the screen BossBar, UX-5).
func _draw_ui() -> void:
	# CD-5 / SD-02: no «Слабость:» line; the remedies' glyphs float over the
	# boss inside light (BossLore) from phase weak_from.
	_draw_stage_ring(_ui)

# ---------------- context ----------------

## Маршрут (TZ GD-01): a lair boss fought off its bosses.json home_tier gets
## hp × RunRoute.boss_k(home, tier, boss_route_k) and dmg × (…, boss_route_k_dmg),
## before tier_hp / tier_dmg of the tier. Only when the active route moved a
## location onto this tier (RunRoute.key(tier) != tier): rows without home_tier,
## linear runs, checks and tests that spawn a boss at another tier stay as they are.
func _route_scale() -> void:
	var home := int(stats.get("home_tier", 0))
	if home <= 0 or home == tier or RunRoute.key(tier) == str(tier):
		return
	max_hp *= RunRoute.boss_k(home, tier, Tune.f("boss_route_k"))
	if stats.has("dmg"):
		stats["dmg"] = float(stats.dmg) * RunRoute.boss_k(home, tier, Tune.f("boss_route_k_dmg"))

func _location_boss() -> String:
	var row: Dictionary = RunRoute.row(tier)
	return String(row.get("boss", FALLBACK_ID))

## NG+ (artifacts-and-secrets §3.7, F1-F3): the boss_ng.json moves of `id`
## with clear <= `n_clears`. A boss without rows uses the rows of `as_id` (its
## bosses.json "ng_as", e.g. Кощей fights like Морена), else none: balance pass
## 4, before it every such boss took Кикимора's water moves. Pure (tested).
static func ng_moves_for(tbl: Dictionary, id: String, n_clears: int, as_id: String = "") -> Array:
	var out: Array = []
	var rows: Array = tbl.get(id) if tbl.get(id) is Array else (tbl.get(as_id) if as_id != "" and tbl.get(as_id) is Array else [])
	for r: Dictionary in rows:
		if int(r.get("clear", 99)) <= n_clears:
			out.append(r)
	return out

## The step past the last new move: [hp multiplier, wind-up multiplier]. Pure (tested).
static func ng_step(tbl: Dictionary, n_clears: int) -> Vector2:
	var st_t: Dictionary = tbl.get("step", {})
	var n := maxi(n_clears - int(st_t.get("from_clear", 4)) + 1, 0)
	var hp_k := 1.0 + minf(float(st_t.get("hp_per_clear", 0.06)) * n, float(st_t.get("hp_cap", 0.3)))
	var wind_k := 1.0 - minf(float(st_t.get("wind_per_clear", 0.04)) * n, float(st_t.get("wind_cap", 0.2)))
	return Vector2(hp_k, wind_k)

## Wind-up multiplier from the NG+ step (1 = none).
var ng_wind: float = 1.0
## Hp multiplier from the NG+ step (1 = none), already in max_hp after apply_ng.
var ng_hp: float = 1.0
## NG+ moves already announced in this fight (the boss says its line once).
var ng_said: Dictionary = {}

func apply_ng(tbl: Dictionary) -> void:
	ng_moves = ng_moves_for(tbl, boss_id, clears, String(stats.get("ng_as", "")))
	var k := ng_step(tbl, clears)
	max_hp *= k.x
	ng_hp = k.x  # balance pass 3: Enemy.setup caps it inside level x Пепел x виток
	hp = max_hp
	ng_wind = k.y

## Regular attack weights of the current phase (sum), for ng_pick.
func _regular_weight() -> float:
	var rows: Array = stats.get("weights", [])
	if rows.is_empty():
		return 1.0
	var sum := 0.0
	for v: Variant in rows[mini(phase, rows.size()) - 1]:
		sum += float(v)
	return sum

## Picks an NG+ move by weight against the regular attacks of this phase
## (boss_ng.json weights [phase 1, phase 2]). True when one started.
func ng_pick(hp_pos: Vector2) -> bool:
	if ng_moves.is_empty():
		return false
	var ws: Array = []
	var total := 0.0
	for r: Dictionary in ng_moves:
		var w: Array = r.get("weights", [10, 10])
		var v := float(w[mini(phase, w.size()) - 1])
		ws.append(v)
		total += v
	if total <= 0.0:
		return false
	var roll := rng.randf() * (total + _regular_weight())
	if roll >= total:
		return false
	var pick: Dictionary = ng_moves[0]
	for i in ng_moves.size():
		roll -= float(ws[i])
		if roll < 0.0:
			pick = ng_moves[i]
			break
	ng_row = pick
	var id := String(pick.id)
	attack_log.append(id)
	if not ng_said.has(id):
		ng_said[id] = true
		say(String(pick.get("line", "")))
	st = "ng_w"
	t = windup(float(pick.get("wind", 0.8)), fast(), stat("min_windup"))
	_ng_begin(id, hp_pos)
	return true

## Subclass hooks for its NG+ moves: begin (at the wind-up start), fire (when the
## wind-up ends) and tick (states starting with "ng_" other than "ng_w").
func _ng_begin(_id: String, _hp_pos: Vector2) -> void:
	pass

func _ng_fire(id: String, hp_pos: Vector2) -> void:
	var dmg_wave := ngv("dmg", 0.7)
	match id:
		"kik_tide":
			tide_t = ngv("rise", 1.0) + ngv("hold", 4.0)
			tide_drain = ngv("drain", 1.5)
			ng_n = int(ngv("volleys", 2))
			st = "ng_tide"
			t = ngv("rise", 1.0)
		"kik_kudel":
			# From the wall far from the hero toward the near one.
			var n := int(ngv("n", 7))
			var gap := ngv("gap", 260.0)
			var dir := 1.0 if hp_pos.x > room_w * 0.5 or room_w <= 0.0 else -1.0
			var x0 := stat("pend_edge") if dir > 0.0 else room_w - stat("pend_edge")
			for i in n:
				var x := x0 + dir * gap * i
				if room_w > 0.0 and (x < stat("pend_edge") or x > room_w - stat("pend_edge")):
					continue
				hazards.append({ "kind": "pend", "x": x, "t": -ngv("step_t", 0.2) * i, "hit": false,
					"warn": ngv("warn", 0.7), "act": ngv("act", 0.5), "w": ngv("w", 90.0), "dmgk": ngv("dmg", 0.9) })
			_rest(0.0)
		"kik_otkat":
			var life := (room_w if room_w > 0.0 else 1600.0) / maxf(ngv("edge_speed", 380.0), 1.0)
			for d: int in [1, -1]:
				var x := 10.0 if d > 0 else (room_w - 10.0 if room_w > 0.0 else position.x + 800.0)
				hazards.append({ "kind": "wave", "x": x, "dir": d, "t": life * 0.55, "hit": false, "v": ngv("edge_speed", 380.0),
					"h": ngv("h", 46.0), "w": ngv("w", 30.0), "dmgk": dmg_wave })
			for d: int in [-1, 1]:
				hazards.append({ "kind": "wave", "x": position.x + d * w * 0.5, "dir": d, "t": stat("wave_life"), "hit": false,
					"v": ngv("back_speed", 460.0), "h": ngv("h", 46.0), "w": ngv("w", 30.0), "dmgk": dmg_wave, "wait": ngv("back_delay", 1.2) })
			_rest(ngv("back_delay", 1.2) * 0.5)
		_:
			_rest(0.0)

## Count left of the current NG+ move (volleys, leaps).
var ng_n: int = 0

func _ng_tick(dt: float, hp_pos: Vector2) -> void:
	match st:
		"ng_w":
			vel.x = 0.0
			if t <= 0.0:
				_ng_fire(String(ng_row.get("id", "")), hp_pos)
		"ng_tide":
			vel.x = 0.0
			if t <= 0.0:
				if ng_n > 0:
					ng_n -= 1
					var keep: Variant = stats.get("throw_n")
					stats["throw_n"] = [int(ngv("volley_n", 3))]
					var before := hazards.size()
					_throw(hp_pos)
					stats["throw_n"] = keep
					for i in range(before, hazards.size()):
						hazards[i]["dmgk"] = ngv("dmg_clod", 0.8)
					t = ngv("volley_gap", 1.2)
				elif tide_t <= 0.0:
					_rest(0.0)
				else:
					t = 0.1

## A number of the current NG+ move.
func ngv(key: String, def: float = 0.0) -> float:
	return float(ng_row.get(key, def))

func _meta() -> MetaState:
	if meta_override != null:
		return meta_override
	var tree := Engine.get_main_loop() as SceneTree
	var g: Node = tree.root.get_node_or_null("Game") if tree else null
	return g.get("meta") as MetaState if g else null

func _beaten() -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var g: Node = tree.root.get_node_or_null("Game") if tree else null
	if g == null or g.get("meta") == null:
		return 0
	return int((g.meta.bosses as Dictionary).get(boss_id, 0))

## The view in world space (the arena out of a world); edge telegraphs
## of the stage moves (and Яга's dives) sit on it.
func view_rect() -> Rect2:
	if world and is_inside_tree() and get_viewport():
		var r := get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
		if r.size.x > 10.0:
			return r
	return Rect2(0.0, ground() - 640.0, room_w if room_w > 0.0 else 1280.0, 720.0)

# ---------------- Навьи стадии: the framework ----------------
# A boss script plugs its stage in by:
#   1. navi_plugged() -> true;
#   2. `if navi_think(dt, hp_pos): return` as the first line of its think();
#   3. _stage_fire(id, hp_pos) (wind-up over: start the move, then _rest() at its
#      end), and as needed _stage_begin / _stage_windup / _stage_tick (states
#      "nv_*") / _stage_hazards / _on_stage_enter / _draw_stage_fx.
# Numbers of the move being played: nvv(key) (stage_move), damage: nv_dmg(key).

## True when this boss script plays its Навья стадия moves (the framework adds
## the stage only then). Override with true in a boss that implements them.
func navi_plugged() -> bool:
	return false

## Sets the open stages of this fight: max hp ×(1 + s), the old phase and summon
## marks remapped to (s + m)/(1 + s), the stage marks appended (NaviStage, F4).
## No rows = no change at all (виток 0). Call after apply_ng (once).
func apply_stages(rows: Array) -> void:
	stage_rows = rows.duplicate()
	var old: Array = stats.get("phase_marks", [])
	base_marks = old.size()
	if stage_rows.is_empty():
		return
	stats["phase_marks"] = NaviStage.marks(old, stage_rows)
	stats["summon_marks"] = NaviStage.remap_marks(stats.get("summon_marks", []), stage_rows)
	max_hp *= NaviStage.hp_mult(stage_rows)
	hp = max_hp

## True while the boss is in a Навья стадия.
func in_stage() -> bool:
	return stage_i > 0

## The hp fraction where stage `k` (1..) begins (its phase mark), 0 when none.
func stage_mark(k: int) -> float:
	var ms: Array = stats.get("phase_marks", [])
	var i := base_marks + k - 1
	return float(ms[i]) if k >= 1 and i < ms.size() else 0.0

## The navi_stage lines of `bank` that may play on stage `stage_id`: a line
## with "stage" must name it, and a line already said in this fight (`used`
## ids) never plays again — Кощей's two stages on виток 19 do not both say
## «Сломаешь иглу…» (review logic #6). Pure.
static func stage_bank(bank: Array, stage_id: String, used: Array) -> Array:
	return bank.filter(func(l: Dictionary) -> bool:
		return (not l.has("stage") or String(l.stage) == stage_id) and not String(l.get("id", "")) in used)

## The line the boss says on entering stage `k`: navi_boss_lines.json moment
## "navi_stage" (stage_lore), else the stage row's `line`.
func stage_line(k: int) -> String:
	var row: Dictionary = stage_rows[k - 1] if k >= 1 and k <= stage_rows.size() else {}
	var l := stage_lore(k)
	return l if l != "" else String(row.get("line", ""))

## The story-layer line of stage `k`: navi_boss_lines.json moment "navi_stage"
## (stage_bank: this stage's lines not yet said in this fight) by
## StoryRules.boss_line; "" without a save or a matching line. Marks a once
## line said, unless `mark` is false: then its id waits in stage_line_next_id.
func stage_lore(k: int, mark: bool = true) -> String:
	var row: Dictionary = stage_rows[k - 1] if k >= 1 and k <= stage_rows.size() else {}
	var meta: MetaState = _meta()
	if meta != null:
		var bank := stage_bank(NaviStory.boss_lines(), String(row.get("id", "")), stage_said)
		var l := StoryRules.boss_line(bank, boss_id, "navi_stage", StoryRules.boss_ctx(meta, boss_id, maxi(beaten_before, 0)))
		if not l.is_empty():
			stage_said.append(String(l.get("id", "")))
			if bool(l.get("once", false)):
				if mark:
					meta.story.said[String(l.id)] = true
				else:
					stage_line_next_id = String(l.id)
			return _chorus_first(l)
	return ""

## Enters Навья стадия `k`: the phase-change beat (roar, the stage line, hitstop,
## shake, flash, a Навь ring), the Навь tint, the stage's speed and rest; its
## moves replace the attack cycle (NG+ moves do not play in it).
func _enter_stage(k: int) -> void:
	stage_i = k
	stage_row = stage_rows[k - 1]
	stage_move = {}
	ng_row = {}
	tide_t = 0.0
	tide_drain = 0.0
	_hist.clear()
	hazards.clear()
	stage_fast_k = NaviStage.fast_at(stage_row, Navi.level, Navi.table())
	stage_rest_s = NaviStage.rest_at(stage_row, Navi.level, Navi.table())
	stage_look = NaviStage.style(stage_row, Navi.table())
	stage_ring_t = stat("roar_time")
	st = "roar"
	t = stat("roar_time")
	vel = Vector2.ZERO
	attack_log.append(String(stage_row.get("id", "stage")))
	# the stage row's entry line first, then the story layer's lore line
	# (navi_boss_lines.json _note: «after the stage entry line»)
	var own := String(stage_row.get("line", ""))
	var own_rest: Array[String] = []
	if stage_row.get("line_parts") is Array:  # r4 ТЗ-WR-01: a chorus stage line
		own = _chorus_first({ "parts": stage_row.line_parts })
		own_rest = line_queue.duplicate()
	line_queue.clear()
	stage_line_next_id = ""
	var story := stage_lore(k, own == "")
	say(own if own != "" else story)
	stage_line_next = story if own != "" else ""
	if not own_rest.is_empty():
		# the chorus entry line plays whole, then the story line joins the queue
		var rest: Array[String] = own_rest.duplicate()
		if story != "":
			rest.append(story)
			rest.append_array(line_queue)
		line_queue = rest
		stage_line_next = ""
		var sm: MetaState = _meta()
		if stage_line_next_id != "" and sm != null:
			sm.story.said[stage_line_next_id] = true
		stage_line_next_id = ""
	if finisher_on and k >= stage_rows.size():
		BossFinisher.show_hint(self)
	if world:
		world.request_hitstop(stat("phase_hitstop"))
		world.add_shake(stat("phase_shake"))
		world.add_flash(stat("phase_flash"))
	_ensure_navi_fx()
	_on_stage_enter(k)

## The stage tick: call first in think(); true when it handled the tick (the
## caller returns). Rest/walk, then a stage move by weight (NaviStage.weights,
## with LairBoss's memory), its wind-up "nv_w", and the move's own "nv_*" states.
func navi_think(dt: float, hp_pos: Vector2) -> bool:
	if stage_i <= 0:
		return false
	t -= dt
	line_t -= dt
	_tick_line_queue()
	drain_t -= dt
	stage_ring_t -= dt
	if line_t <= 0.0 and stage_line_next != "":
		say(stage_line_next)
		stage_line_next = ""
		var meta: MetaState = _meta()
		if stage_line_next_id != "" and meta != null:
			meta.story.said[stage_line_next_id] = true
		stage_line_next_id = ""
	navi_k = move_toward(navi_k, 1.0, dt / maxf(stat("roar_time"), 0.1))
	var look: Color = Color.WHITE.lerp(stage_look.tint, float(stage_look.k) * navi_k)
	modulate = Color(look.r, look.g, look.b, modulate.a)
	var dx := hp_pos.x - position.x
	if not _stage_face_locked():
		face = int(signf(dx)) if dx != 0.0 else face
	match st:
		"roar":
			vel.x = 0.0
			if t <= 0.0:
				_rest(0.0)
		"idle":
			_stage_walk(dx)
			if t <= 0.0 and _stage_ready():
				vel.x = 0.0
				if not summon_queue.is_empty():
					_summon(summon_queue.pop_front())
					_rest(0.0)
				else:
					var moves: Array = stage_row.get("moves", [])
					start_stage_move(String((moves[roll_attack(_stage_weights())] as Dictionary).id), hp_pos)
		"nv_w":
			vel.x = 0.0
			_stage_windup(dt, hp_pos)
			if t <= 0.0:
				_stage_fire(String(stage_move.get("id", "")), hp_pos)
		_:
			if st.begins_with("nv_"):
				_stage_tick(dt, hp_pos)
			else:
				# a state of the old phases (hanging, under water...) ends here
				_rest(0.0)
	_stage_hazards(dt, hp_pos)
	if _nfx:
		_nfx.queue_redraw()
	return true

## Starts stage move `id` (its wind-up) at once; checks and tests call it to show
## one move. False when the stage has no such move.
func start_stage_move(id: String, hp_pos: Vector2) -> bool:
	for m: Variant in stage_row.get("moves", []):
		if String((m as Dictionary).get("id", "")) == id:
			stage_move = m
			attack_log.append(id)
			st = "nv_w"
			t = windup(float(stage_move.get("wind", 0.8)), fast(), stat("min_windup"))
			vel.x = 0.0
			_stage_begin(id, hp_pos)
			return true
	return false

## A number of the stage move being played.
func nvv(key: String, def: float = 0.0) -> float:
	return float(stage_move.get(key, def))

## Boss damage × the stage move's multiplier `key` (dmg, dmg_clod, ...).
func nv_dmg(key: String = "dmg") -> float:
	return stat("dmg") * nvv(key, 1.0)

## Wind-up of `base` s at the stage speed (never under min_windup).
func nv_wind(base: float) -> float:
	return windup(base, fast(), stat("min_windup"))

## Stage hooks of a boss script (defaults: walk, LairBoss hazards).
func _on_stage_enter(_k: int) -> void:
	pass

func _stage_begin(_id: String, _hp_pos: Vector2) -> void:
	pass

func _stage_windup(_dt: float, _hp_pos: Vector2) -> void:
	pass

func _stage_fire(_id: String, _hp_pos: Vector2) -> void:
	_rest(0.0)

func _stage_tick(_dt: float, _hp_pos: Vector2) -> void:
	_rest(0.0)

func _stage_hazards(dt: float, hp_pos: Vector2) -> void:
	_tick_water(dt)
	_tick_hazards(dt, hp_pos)

## True when the boss may start its next stage move (Горыныч: all heads back).
func _stage_ready() -> bool:
	return true

## Weights of the stage's moves for the next pick (NaviStage.weights; Кощей
## zeroes a move that may not repeat yet).
func _stage_weights() -> Array:
	return NaviStage.weights(stage_row)

## True while the move keeps the boss's facing (a dash, a beam).
func _stage_face_locked() -> bool:
	return false

func _stage_walk(dx: float) -> void:
	vel.x = face * stat("walk_speed") if absf(dx) > stat("walk_keep") else 0.0

## Draws the stage move's telegraphs and hazards (on the aura node, world space).
func _draw_stage_fx(_c: CanvasItem) -> void:
	pass

## What the stage shows now for a check: "stage" (entry), "warn" (a wind-up),
## "attack" (a move running), "" otherwise.
func stage_moment() -> String:
	if stage_i <= 0:
		return ""
	if st == "roar":
		return "stage"
	if st == "nv_w":
		return "warn"
	if st.begins_with("nv_"):
		return "attack"
	return ""

func _ensure_navi_fx() -> void:
	if _nfx or not is_inside_tree():
		return
	_nfx = Node2D.new()
	_nfx.top_level = true
	_nfx.z_index = 1
	_nfx.draw.connect(_draw_navi_fx)
	add_child(_nfx)

## The Навь aura (cold wisps rising round the body) and the stage move's own fx.
func _draw_navi_fx() -> void:
	if stage_i <= 0:
		return
	if not dead:
		var glow: Color = stage_look.glow
		var c := center()
		var n := int((Navi.table().get("boss_stages", {}) as Dictionary).get("_style", {}).get("wisps", 7))
		for i in n:
			var ph := fmod(anim * 0.8 + float(i) / n, 1.0)
			var x := c.x + (float(i) / maxf(n - 1, 1) - 0.5) * w * 1.1 + sin(anim * 3.0 + i) * 6.0
			var y := position.y - ph * h * 1.1
			var r := (1.0 - ph) * 11.0 + 3.0
			_nfx.draw_circle(Vector2(x, y), r + 3.0, Color(0.02, 0.02, 0.05, 0.6 * (1.0 - ph)))
			_nfx.draw_circle(Vector2(x, y), r, Color(glow, 0.75 * (1.0 - ph) * navi_k))
	_draw_stage_fx(_nfx)

## The Навь ring of the stage entry: an inked ring that grows from the body.
func _draw_stage_ring(c: CanvasItem) -> void:
	if stage_ring_t <= 0.0 or stage_i <= 0:
		return
	var k := 1.0 - clampf(stage_ring_t / maxf(stat("roar_time"), 0.1), 0.0, 1.0)
	var r := float((Navi.table().get("boss_stages", {}) as Dictionary).get("_style", {}).get("entry_ring_r", 520.0)) * k
	var glow: Color = stage_look.glow
	c.draw_arc(center(), r, 0.0, TAU, 64, Color(0.02, 0.02, 0.05, 0.8 * (1.0 - k)), 16.0)
	c.draw_arc(center(), r, 0.0, TAU, 64, Color(glow, 0.9 * (1.0 - k)), 9.0)
	c.draw_arc(center(), r * 0.6, 0.0, TAU, 48, Color(stage_look.tint, 0.6 * (1.0 - k)), 5.0)
	# the stage name shows on the BossBar banner (UX-5: nothing over the head)
