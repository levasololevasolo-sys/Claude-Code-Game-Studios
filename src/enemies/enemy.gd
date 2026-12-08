## Base class of every enemy (ADR-0002). Node2D with its own simple kinematics,
## origin at the feet, hit box is a Rect2 (no Area2D, not a PhysicsBody2D).
## ALL damage to an enemy goes through hurt(hit); never write `hp` from outside.
## A subclass sets its stats in _load_stats(), writes _behave() and its drawing;
## do not override _ready() or _physics_process().
## Kinds with a state machine keep it in think(dt, hero_pos), which reads no
## nodes, so a unit test can drive it tick by tick (tests/unit/enemies/).
## GDD: movement-and-combat §3.7-3.9, enemies-and-elites §3.1, room-generation §3.5.
@abstract
class_name Enemy
extends Node2D

## Emitted after every hurt() that went through (amount may be 0 on a full block).
signal damaged(enemy: Enemy, amount: float, hit: Hit)
## Emitted once, when hp reaches 0.
signal died(enemy: Enemy, hit: Hit)
## Emitted when the enemy wakes up (its pack was woken).
signal woke(enemy: Enemy)
## Emitted once per part when a limb is cut (GDD limb-zones §3.4): "arm" or "head"
## (also when the part flies as part of the death, then `dead` is already true).
## The visual hook: the art pass swaps the placeholder LimbPart / LimbMark here.
signal limb_severed(enemy: Enemy, limb: String)

## Key of the kind in the enemy table.
var kind_id: String = ""
## Reskin id (EnemyRoster.make of an enemies.json row with "base"): the base
## script runs under this id, with this row's stats and look. "" = none.
var skin_id: String = ""
## The kind's row of enemies.json. Set before setup() to inject a test fixture;
## left empty, setup() reads Tune.row("enemies", kind_id).
var stats: Dictionary = {}
## Drawn size scale of the kind (А-2b, EnemyFeel.kind_scale); w and h already
## include it, the drawn skin multiplies its sprite by it.
var vis_scale: float = 1.0
## Hit box size, px. Origin at the feet.
var w: float = 0.0
var h: float = 0.0
var flies: bool = false
var dead: bool = false
var boss: bool = false
var hp: float = 0.0
var max_hp: float = 0.0
## Weight (F7, F8): knockback and launch are divided by it.
var weight: float = 1.0
## k_target of F8 for this kind (1 for ordinary enemies).
var kb_scale: float = 1.0
## Fraction of knockback speed kept per second (F9).
var drag: float = 0.002
## True for kinds with a front shield (shield-bearer, knight on guard).
var front_shield: bool = false
## Facing, -1 or 1. Front shields block hits from this side.
var face: int = 1
## Seconds of stun left. A stunned enemy does not _behave().
var stun: float = 0.0
## Own movement, px/s (set by the kind's behaviour).
var vel: Vector2 = Vector2.ZERO
## Horizontal knockback speed, px/s; added to vel.x and decays by `drag`.
var kb: float = 0.0
## Seconds of the white hit flash left.
var flash: float = 0.0
## Floating damage numbers: {v: int, t: float, x: float}.
var numbers: Array[Dictionary] = []
## The combat scene root (hitstop owner). Injected by whoever spawns the enemy.
var world: World
## The hero to act on. Injected in tests; otherwise world.player.
var target: Player
## Location tier 1..5 (GDD §3.5 multipliers). Set before setup().
var tier: int = 1
## Room width for the wall clamp; 0 = no walls (tests).
var room_w: float = 0.0
## Level mode (GDD level-structure §3.9): the height of this enemy's own floor
## (NAN = the room's ground_y), the floor span it walks inside ([x0, x1], zero =
## none: the room walls clamp) and whether each end of it is a wall (slams count)
## or a drop it must not walk off. Set by World.spawn_enemy from the LevelRoom.
var floor_y: float = NAN
var span: Vector2 = Vector2.ZERO
var span_wall: Vector2i = Vector2i(1, 1)
## Flyers in level mode keep inside their room's frame (edge case 6); empty = the flyer band.
var fly_box: Rect2 = Rect2()
## Sleeping enemies do nothing until their pack wakes (room-generation §3.5).
var asleep: bool = false
## Pack index in the room; -1 = no pack (wakes alone).
var pack: int = -1
## Name of the current state of the kind's state machine ("walk", "wind"...).
var st: String = "idle"
## State timer and attack cooldown, s (counted down by think()).
var t: float = 0.0
var cd: float = 0.0
## Seconds alive, drives bobbing and flapping.
var anim: float = 0.0
## Painted hp bar over the head (HpBarArt): the pale ghost of the part just
## lost, seconds it still holds, and the health fraction of the last step.
var bar_ghost: float = 1.0
var bar_hold: float = 0.0
var bar_last_k: float = 1.0
## Seconds left of the "!" shown on waking.
var alert: float = 0.0
## Draws the state name above the enemy (AI debugging).
var show_state: bool = false
## Random stream of this enemy (seeded by the spawner, or by a test).
var rng: RandomNumberGenerator
## Shots fired while not in a world (tests read and free them).
var orphan_shots: Array[EnemyShot] = []
## Eye points in local space recorded by the last _draw_eyes().
var eye_pts: Array[Vector2] = []
var eye_size: float = 0.0
## God statuses on this enemy (gods-and-runes §3.7). Created in setup().
var status: StatusSet = StatusSet.new()
## Seconds until the next wall / enemy slam may count (movement-and-combat §3.8).
var wall_cd: float = 0.0
## Seconds since this enemy last slammed into a wall (crit «wall», overhaul plan Б-3).
var since_wall: float = 99.0
## Ослоп (weapons-and-loot §3.3): {mult, r} while the hero's knockback carries
## this enemy; the next wall slam is ×mult and hits all within r. {} = none.
var slam_boost: Dictionary = {}
## Navi mark of an elite ("" = not an elite; enemies-and-elites §3.6). Set before
## the enemy enters the tree; setup() applies the elite numbers.
var mark: String = ""
## Second mark of an elite from виток 14 (Закон Сговора, NaviRunLaws.second_mark;
## "" = one mark). Never equal to `mark`; set with it before setup().
var mark2: String = ""
## Seconds until the next pulse of the elite's haste aura (law 14).
var aura_t: float = 0.0
## Not a foe (breakable wall): skipped by the room-clear count.
var prop: bool = false
## Слабость хозяина (redesign-plan С-14): the hero's build multiplier on this
## boss's damage taken (BossWeakRules.dmg_mult, set at spawn), 1 = none.
var weak_mult: float = 1.0
## Colour of the "!" sign (red for the knight).
var alert_colour: Color = Color("#ffd36a")
## Заслон ward left / its size / seconds without damage; Морок timer and fade;
## Пламя drop timer; Зов howl left, enemies called, half-hp call done; Взрыв time since death.
var ward: float = 0.0
var ward_max: float = 0.0
var ward_t: float = 0.0
var blink_t: float = 0.0
var blink_fade: float = 0.0
var trail_t: float = 0.0
var howl: float = 0.0
var called: int = 0
var called_half: bool = false
var called_wake: bool = false
var mark_blast_t: float = 0.0
## Limb zones (GDD limb-zones): the attacking arm / the head is cut off.
var arm_off: bool = false
var head_off: bool = false
## Cut parts spawned while not in a world (tests read them). Freed with the
## enemy when still alive: a kill out of a world (a unit test) left the cut part
## an orphan node (QA-03, lore_rule_test rc=101 on a random death cut).
var orphan_parts: Array[LimbPart] = []
var _limb_mark: LimbMark
## Precise hits landed per limb so far ({"arm": n, "head": n}; tough kinds, elites).
var limb_hits: Dictionary = {}
## Part thrown by the death (§3.5): "head", "arm" or "" (plain death).
var death_severed: String = ""
## Tina shield from Водяница's song (bestiary §3.2, B4): absorbs damage first,
## gone after tina_t s. 0 = none.
var tina: float = 0.0
var tina_t: float = 0.0
## Ice copy raised by Мара (bestiary §3.4): weaker blows (ice_copy_dmg), broken
## at once by a breaking blow, the Flare or a wall slam, plain death, no embers.
var ice_copy: bool = false
## Haste from Лесавка's whistle (bestiary §3.3): moves x haste_mult, cooldowns
## x haste_cd_mult, for haste_t s. 0 = none.
var haste_t: float = 0.0
var haste_mult: float = 1.0
var haste_cd_mult: float = 1.0
## True while a drawn skin (DrawnEnemyVisual) shows this enemy: the kind's own
## _draw() then paints only the wind-up glow and the overlay (_skin_draw()).
var art_skin: bool = false
## The last flying part thrown by _spawn_part (the skin gives it the real sprite).
var last_part: LimbPart
## «Закон нечисти» component (СВ-2 У-7, src/enemies/lore_rule.gd); null = no rule.
var lore: LoreRule
## The grudge guard's name tag (GrudgeKeeper.Tag), null on other enemies.
var grudge_tag: Node2D

## Bottom y (local, up = negative) of the world-space label `key` over this
## enemy: "mark", "grudge", "sign", "words" — one stack, one owner, so the
## labels never overlap (LabelStack).
func label_y(key: String) -> float:
	var sign_h := 0.0
	if lore and lore.sign_a > 0.01:
		sign_h = lore.stack_height()
	var tag_h := 0.0
	if grudge_tag and is_instance_valid(grudge_tag) and not dead:
		tag_h = float(grudge_tag.call("stack_height"))
	var st := LabelStack.layout(-h - 36.0, [["mark", 28.0 if mark != "" else 0.0], ["grudge", tag_h], ["sign", sign_h], ["words", 0.0]])
	return float(st.get(key, -h - 36.0))

func _ready() -> void:
	add_to_group("enemies")
	HpBarArt.warm(["mob"])  # the bar is drawn in _draw: load it before
	setup()
	lore = LoreRule.attach(self)
	_navi_hook()

## Loads the kind's stats, applies the tier multiplier and sets the first timers
## (GDD §3.1). Called by _ready(); tests call it directly on a node outside the tree.
func setup() -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var fixture := not stats.is_empty()
	_load_stats()
	# А-2b: the kind's drawn size scale (enemy_scale.json) grows the hit box with
	# the body, so both read at the hero's height band. Bosses keep their own;
	# an injected stats row (a test fixture) keeps its exact geometry.
	if not boss and not fixture:
		vis_scale = EnemyFeel.kind_scale(Tune.table("enemy_scale"), kind_id, EnemyRoster.base_of(kind_id, Tune.table("enemies")))
		w *= vis_scale
		h *= vis_scale
	# GDD difficulty F1/F2: hp and wind-ups of the level (identity at «Былина»).
	# Balance pass 3: an ordinary enemy's total wind-up factor has a floor
	# (Difficulty.mob_wind_k); bosses keep theirs in _navi_wind().
	var dtab := Difficulty.table()
	var wx := Ash.mult("windup") * _navi_wind()
	if not boss:
		wx = Difficulty.mob_wind_k(Difficulty.value(Difficulty.current, "windup", dtab), wx, dtab)
	stats = Difficulty.scale_windups(stats, Difficulty.current, dtab, wx)
	# Витки F1 / F4: bosses take step.boss_hp instead of step.enemy_hp (never both).
	hp_k = Difficulty.f("enemy_hp") if Navi.level <= 0 or not boss \
		else Difficulty.value(Difficulty.current, "enemy_hp", dtab) * Ash.mult("enemy_hp") * NaviRunLaws.hp_step(true, Navi.level, Navi.table())
	var lair := is_lair_boss()
	if lair:  # Пепел «Ярость хозяина» (БЛ-2): lair bosses only, not the хозяева мест
		hp_k *= Ash.mult("boss_hp")
		# Balance pass 4: the first lair boss is softer in a novice's first runs.
		var runs := int(Game.meta.runs) if Game.meta != null else -1
		hp_k *= ThreatBudget.novice_boss(runs, tier, ThreatBudget.config())
		if stats.has("rest"):
			stats["rest"] = float(stats.rest) * Ash.mult("boss_rest")
	# Balance pass 3: level x Пепел x виток is held at its cap (difficulty.json).
	# A lair boss's NG+ hp (LairBoss.ng_hp, already in max_hp) joins the capped product.
	var ng: Variant = get("ng_hp") if lair else null
	var ngk := float(ng) if ng != null and float(ng) > 0.0 else 1.0
	hp_base = max_hp * tier_mult(tier, Tune.f("tier_hp")) / ngk
	hp_k *= ngk
	max_hp = hp_base * Difficulty.cap_for(hp_k, "boss_hp_cap" if lair else "enemy_hp_cap", dtab)
	if mark != "":
		max_hp *= Tune.f("elite_hp")
		w *= Tune.f("elite_size")
		h *= Tune.f("elite_size")
		if has_mark("ward"):
			ward_max = max_hp * Tune.f("shield_frac")
			ward = ward_max
	hp = max_hp
	t = _range("enemy_first_t")
	cd = _range("enemy_first_cd")

## Max hp at spawn before level x Пепел x виток (the stat x tier, with a lair
## boss's Навьи стадии), and that product (with NG+) before its cap.
var hp_base: float = 0.0
var hp_k: float = 1.0

## True for a lair boss (a хозяин логова), false for a хозяин места (MiniBoss)
## and every ordinary enemy.
func is_lair_boss() -> bool:
	return boss and not (self is MiniBoss)

## The виток's wind-up factor; a boss's total (difficulty × Пепел × NG+ × виток)
## is held at step.boss_wind_total_floor (F5, NaviRunLaws.boss_wind_k).
func _navi_wind() -> float:
	var nw := Navi.mult("windup")
	if not boss or Navi.level <= 0:
		return nw
	var ng: Variant = get("ng_wind")
	var base := Difficulty.value(Difficulty.current, "windup", Difficulty.table()) * Ash.mult("windup") * (float(ng) if ng != null else 1.0)
	return NaviRunLaws.boss_wind_k(base, nw, Navi.table())

## True when this elite carries mark `m` (first or second mark).
func has_mark(m: String) -> bool:
	return m != "" and (mark == m or mark2 == m)

## Sets w, h, max_hp, weight, flies... of the kind. Called once from setup().
@abstract func _load_stats() -> void

## The kind's behaviour for one tick; the base class does the rest.
@abstract func _behave(dt: float) -> void

## Hook after damage is applied and before the death check (dummy refill).
func _after_hurt(_hit: Hit) -> void:
	pass

## 0 = shown in full, 1 = the dim silhouette of an unrevealed Навь.
var nav_k: float = 0.0
## Seconds the wind-up glow still counts (CD-3 unseen hits; tuning unseen_grace).
var glow_t: float = 0.0

## A Навья creature (enemies.json "nav"), outside the first run (overhaul plan Б-4).
## The scripted first-run Навий (CD-4, meta first_nav) is one in the first run too.
func is_nav() -> bool:
	if world == null or world.nav_light == null:
		return false
	if has_meta(&"first_nav"):
		return true
	return bool(stats.get("nav", false)) and not world.first_run

## CD-4: the first-run Навий has been lit by a Flare or a parry spark (not the
## hero's own circle), so it may fall.
var first_lit: bool = false

## CD-4: damage the first-run Навий may take now: it holds at 1 hp until lit once. Pure.
static func first_nav_dmg(dmg: float, hp_now: float, lit_once: bool) -> float:
	return dmg if lit_once else minf(dmg, maxf(0.0, hp_now - 1.0))

## True for what can hide outside the amulet's ward: a Навья creature, or an
## enemy that caps the ward right now (Лихо «уходит в Навь», the snow veil).
func veiled_kind() -> bool:
	if world == null or world.nav_light == null:
		return false
	return is_nav() or light_cap() > 0.0

## True unless this enemy is veiled and outside every light (NavLight.revealed).
func revealed() -> bool:
	return not veiled_kind() or world.nav_light.revealed(center())

## Fades the body toward the ghost silhouette outside the ward (telegraph and
## eyes are drawn on their own layers, so they stay readable).
func _nav_look(dt: float) -> void:
	var c: Dictionary = world.nav_light.cfg
	nav_k = move_toward(nav_k, 0.0 if revealed() else 1.0, float(c.fade) * dt)
	var sil := Color(String(c.silhouette))
	var a := float(c.silhouette_a) if is_nav() else float(c.get("veil_a", 0.45))
	modulate = Color.WHITE.lerp(Color(sil, a), nav_k)

## CD-4: notes the first Flare / spark light on the first-run Навий and says Сова's line once it wakes.
func _first_nav_tick() -> void:
	if not first_lit and world.nav_light.lit_by_flare_or_spark(center()):
		first_lit = true
	if not asleep and not has_meta(&"first_nav_said"):
		set_meta(&"first_nav_said", true)
		var cfg: Dictionary = Tune.table("encounters").get("first_nav", {})
		if world.director:
			world.director.say(String(cfg.get("hint", "")), float(cfg.get("hint_time", 5.0)))

var _brk: BreakMeter
var _brk_checked: bool = false

## The Надлом meter (overhaul plan Б-1), or null when this enemy has none
## (BreakMeter.carries: bosses, elites, listed kinds). Made on first use, after
## setup() gave the elite mark.
func break_meter() -> BreakMeter:
	if not _brk_checked:
		_brk_checked = true
		if BreakMeter.carries(boss, mark, kind_id, Tune.data):
			_brk = BreakMeter.make(Tune.data)
	return _brk

## Adds Надлом fill; a full meter goes to on_break() when this enemy has one
## (a boss's fairy-tale finisher takes over), else breaks it: stagger and
## «Надлом!». Returns true when the meter filled.
func add_break(x: float) -> bool:
	var bm := break_meter()
	if bm == null or dead or not bm.add(x):
		return false
	if has_method("on_break") and bool(call("on_break")):
		return true
	bm.open()
	stun = maxf(stun, float(bm.cfg.stagger) * (Tune.f("boss_stun_mult") if boss else 1.0))
	_mark().say("Надлом!", Tune.f("limb_word_time"))
	Audio.play_at(&"ward_break", position)
	queue_redraw()
	return true

## Hook called every tick while dead. Default: the body burns away in
## `death_dissolve` s (fix-plan P2-6), then is removed. It leaves the
## "enemies" group at once, so rooms count as cleared on the killing blow.
func _dead_tick(dt: float) -> void:
	remove_from_group("enemies")
	var dur := Tune.f("death_dissolve") if Tune.data.has("death_dissolve") else 0.0
	if dissolve_t < 0.0:
		if dur <= 0.0 or not ResourceLoader.exists(DISSOLVE_SHADER):
			queue_free()
			return
		_start_dissolve()
	dissolve_t += dt
	if _numbers_layer:
		_numbers_layer.queue_redraw()
	(material as ShaderMaterial).set_shader_parameter("progress", dissolve_k(dissolve_t, dur))
	if dissolve_t >= dur:
		queue_free()

## Seconds since death (the dead branch of _physics_process).
var dead_t: float = 0.0
## No dead body lingers longer than this, whatever its timers (bug 14).
const DEAD_MAX_S: float = 8.0

const DISSOLVE_SHADER: String = "res://assets/shaders/death_dissolve.gdshader"
## Seconds since the death dissolve began; < 0 = not started.
var dissolve_t: float = -1.0
var _numbers_layer: Node2D

## Dissolve progress 0..1 after `t` of `dur` s (eased in: the body holds a
## moment, then burns fast). Pure.
static func dissolve_k(t: float, dur: float) -> float:
	if dur <= 0.0:
		return 1.0
	var k := clampf(t / dur, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)

## Puts the dissolve material on this node; every drawing child without its own
## material uses it (the rim copy and shader looks keep theirs and are hidden).
func _start_dissolve() -> void:
	dissolve_t = 0.0
	var m := ShaderMaterial.new()
	m.shader = load(DISSOLVE_SHADER) as Shader
	m.set_shader_parameter("edge_col", Color(String(Tune.data.get("death_dissolve_edge", "#ffb35a"))))
	material = m
	for n in find_children("*", "CanvasItem", true, false):
		var ci := n as CanvasItem
		if ci.material == null:
			ci.use_parent_material = true
		else:
			ci.visible = false
	# The damage numbers move to a layer of their own the dissolve leaves alone.
	var nl := Node2D.new()
	nl.name = "Numbers"
	# Over the fog, the hit splashes and the foreground reeds (visual audit
	# LY-05: numbers low in the frame vanished behind them).
	nl.z_as_relative = false
	nl.z_index = ForegroundBand.Z + 1
	nl.material = CanvasItemMaterial.new()
	nl.draw.connect(func() -> void: draw_numbers(nl))
	add_child(nl)
	_numbers_layer = nl

## True while the kind is telegraphing an attack (wind-up glow, GDD amulet-and-flare).
## State the drawn skin shows (DrawnEnemyVisual): `st`, unless a beat that
## does not change `st` has its own drawing (Кощей's bone teleport).
func skin_st() -> String:
	return st

func is_winding() -> bool:
	return false

## Touch damage to the hero right now, before tier multipliers (0 = harmless).
func contact_damage() -> float:
	return float(stats.get("contact", 0.0))

# ---------------- pure helpers ----------------

## GDD §3.5 / F (enemy hp and damage): 1 + (tier - 1) * per_tier.
static func tier_mult(p_tier: int, per_tier: float) -> float:
	return 1.0 + float(maxi(p_tier, 1) - 1) * per_tier

## room-generation §3.5: wake when the hero is near on both axes, or when hurt.
static func should_wake(delta: Vector2, p_hp: float, p_max_hp: float, range_x: float, range_y: float) -> bool:
	return (absf(delta.x) < range_x and absf(delta.y) < range_y) or p_hp < p_max_hp

## Wakes every sleeping enemy of `pack_id` in `list`; only that pack (§3.5).
static func wake_pack(list: Array, pack_id: int) -> void:
	for n in list:
		var e := n as Enemy
		if e and e.asleep and not e.dead and e.pack == pack_id:
			e.wake()

## Reads a number of the kind's row; missing keys are reported once per call.
func stat(key: String) -> float:
	if not stats.has(key):
		push_error("Enemy %s: missing stat '%s'" % [kind_id, key])
		return 0.0
	return float(stats[key])

## Copies the common fields of the row (w, h, hp, weight, flies, shield).
func _apply_row() -> void:
	if skin_id != "" and kind_id != skin_id:
		kind_id = skin_id
		stats = {}
	if stats.is_empty():
		stats = Tune.row("enemies", kind_id)
	w = stat("w")
	h = stat("h")
	max_hp = stat("hp")
	weight = stat("weight")
	flies = bool(stats.get("flies", false))
	front_shield = bool(stats.get("front_shield", false))
	drag = Tune.f("enemy_drag")

## Random float from a [min, max] pair in tuning.json.
func _range(key: String) -> float:
	var r: Array = Tune.get_value(key)
	return rng.randf_range(float(r[0]), float(r[1]))

## Random float between two stats of the row.
func _stat_range(lo: String, hi: String) -> float:
	return rng.randf_range(stat(lo), stat(hi))

## Damage multiplier to the hero from the tier and the difficulty (GDD F 4.2,
## difficulty F1; ash and armour later).
func dmg_mult() -> float:
	var m := tier_mult(tier, Tune.f("tier_dmg")) * Difficulty.enemy_dmg()  # capped, balance pass 3
	if ice_copy:
		m *= Tune.f("ice_copy_dmg")
	if status.blinded():
		# Dazhbog (gods-expansion §3.5): a blind enemy hits weaker.
		m *= Tune.f("blind_boss_dmg") if boss else Tune.f("blind_dmg")
	return m * Tune.f("elite_dmg") if mark != "" else m

## Centre of the hit box.
func center() -> Vector2:
	return position - Vector2(0, h / 2.0)

## Height of this enemy's floor: its own floor in a level, else ground_y.
func ground() -> float:
	return Tune.f("ground_y") if is_nan(floor_y) else floor_y

## True when standing on the floor.
func on_ground() -> bool:
	return position.y >= ground() - 0.5

## Wakes this enemy: short first decision timer and the "!" sign.
func wake() -> void:
	if not asleep:
		return
	asleep = false
	t = _range("wake_t") * Difficulty.f("windup")
	alert = Tune.f("alert_time")
	woke.emit(self)

## The hero this enemy acts on (null in a bare test).
func hero() -> Player:
	if target:
		return target
	return world.player if world else null

## Position of the hero's feet; own position when there is no hero.
func hero_pos() -> Vector2:
	var p := hero()
	if p and head_off:
		# Headless (limb-zones §3.3, F5): it swings at where it guesses the hero is.
		return LimbRules.headless_aim(p.position, anim, Tune.f("limb_headless_err"), Tune.f("limb_headless_freq"))
	return p.position if p else position

## Hits the hero through Player.hurt (ADR-0002). `dmg` is before tier multipliers.
func hurt_hero(dmg: float, kind: Hit.Kind) -> float:
	var p := hero()
	if p == null:
		return 0.0
	var hit := Hit.make(kind, dmg * dmg_mult(), position.x, 0.0)
	hit.source = self
	return p.hurt(hit)

## Fires a shot from `from` with velocity `v`. In a world it is added to it.
func fire(from: Vector2, v: Vector2, radius: float, dmg: float, life: float) -> EnemyShot:
	return fire_shot(EnemyShot.new(), from, v, radius, dmg, life)

## fire() with a given shot node (a subclass: the spit that leaves a puddle,
## the homing ember, the ricochet arrow). Returns `s`.
func fire_shot(s: EnemyShot, from: Vector2, v: Vector2, radius: float, dmg: float, life: float) -> EnemyShot:
	s.position = from
	s.vel = v
	s.r = radius
	s.dmg = dmg * dmg_mult()
	s.life = life
	s.color = Color(String(stats.get("eye", "#ffffff")))
	s.art = EnemyShot.art_for(kind_id)
	s.source = self
	s.source_id = kind_id
	s.source_name = String(stats.get("name", kind_id))
	s.world = world
	if world:
		world.add_child(s)
	else:
		orphan_shots.append(s)
	return s

# ---------------- damage ----------------

## Hit box in world space.
func hurt_rect() -> Rect2:
	if navi_hidden:
		return Rect2(position.x - w / 2.0, position.y - h * 0.15, w, h * 0.15)  # law 20: the earth over it
	return Rect2(position.x - w / 2.0, position.y - h, w, h)

## What DamageRules needs to know about this enemy right now.
func hit_view() -> Dictionary:
	return {
		"x": position.x, "face": face, "flies": flies, "boss": boss,
		"airborne": DamageRules.is_airborne(position.y, ground(), Tune.f("air_target_margin")),
		"shield": front_shield, "stunned": stun > 0.0, "weight": weight, "kb_scale": kb_scale,
		"burning": status.burning(), "cursed": status.cursed(), "rooted": status.rooted(),
		"clean": not status.has_god_status(),
		"block": float(stats.get("shield_block", Tune.f("sentry_block"))),
		"exposed": status.expose > StatusSet.EPS, "gloomed": status.gloom > StatusSet.EPS, "blind": status.blinded(),
	}

## True while the enemy takes no damage at all (LairBoss: its phase change).
func damage_immune() -> bool:
	return false

## A blow that landed while damage_immune(): feedback only, no damage.
func on_immune_hit(_hit: Hit) -> void:
	pass

## The ONLY way to damage an enemy (GDD §3.7 order). Returns the damage taken.
## A hit on a sleeping enemy wakes its pack (room-generation §3.5).
func hurt(hit: Hit) -> float:
	if dead:
		return 0.0
	if damage_immune():
		on_immune_hit(hit)
		return 0.0
	if navi_hidden:
		# Law 20: a hidden one is not hurt — the blow only wakes it.
		ambush_rise()
		return 0.0
	if navi_down >= 0.0:
		# Law 13: a blow on the glowing body finishes it for good (hp is 0).
		if not NaviLateLaws.body_breaks(hit.kind, Navi.behaviour("rise_again")):
			return 0.0
		navi_down = -1.0
		rotation = 0.0
		# Law 13 reward: breaking the body feeds the hero's Вспышка.
		var hr := hero()
		if hr and hr.amulet:
			hr.amulet.add_flat(NaviLateLaws.break_charge(Navi.behaviour("rise_again")))
	var view := hit_view()
	var ctx := status_ctx()
	var dmg := DamageRules.final(hit, view, Tune.data)
	var lm := lore.on_hit(hit) if lore else 1.0
	dmg *= maxf(lm, 0.0) * weak_mult
	if navi_open > 0.0:
		dmg *= NaviHabits.open_mult(navi_open, Navi.behaviour("dodge"))
	var bm := break_meter()
	if bm:
		dmg *= bm.mult()
	var shown := revealed()
	if not shown:
		dmg *= float(world.nav_light.cfg.dark_mult)
	if ice_copy and FrostRules.copy_breaks(hit.kind, hit.finisher):
		dmg = maxf(dmg, hp + tina + ward)
	if lm < 0.0:
		dmg = (hp + tina + ward) * 2.0 + 1.0  # finished «по закону» (LoreRule)
	# Limb zones (limb-zones §3.2-3.3, F2): the cutting hit is re-checked here, so a
	# part is never cut twice; a plain hit keeps its damage.
	# Only the head is cut by a strike (§3.3); the arm only by a parry (parried()).
	var limb := hit.limb if shown and hit.kind == Hit.Kind.STRIKE and hit.limb == LimbRules.HEAD and limbs_on() and LimbRules.can_cut(hit.limb, limb_row(), arm_off, head_off) else ""
	var nick := 0
	if limb != "" and not _count_limb_hit(limb):
		nick = int(limb_hits[limb])
		limb = ""
	dmg *= LimbRules.bonus_mult(limb, Tune.data)
	if has_mark("ward"):
		var wa := EliteMarks.ward_absorb(ward, dmg, hit.kind == Hit.Kind.SLAM or hit.kind == Hit.Kind.WALL, Tune.f("shield_break_mult"))
		ward -= wa.x
		ward_t = 0.0
		dmg = wa.y
	if tina > 0.0:
		var ta := SwampRules.tina_absorb(tina, dmg)
		tina -= ta.x
		dmg = ta.y
		if tina <= 0.0:
			tina = 0.0
			tina_t = 0.0
			Audio.play_at(&"ward_break", position)
	if has_meta(&"first_nav"):
		dmg = first_nav_dmg(dmg, hp, first_lit)  # CD-4: holds at 1 hp until lit once
	hp -= dmg
	flash = Tune.f("enemy_flash_time")
	if hit.kind != Hit.Kind.TICK:
		# Roots hold against knockback, except with Рвущий ветер (gods-and-runes §5).
		if not status.rooted() or (ctx.duos as Dictionary).has("duo_spring"):
			var k := DamageRules.knockback(hit, view, Tune.data)
			if hit.kind != Hit.Kind.STATUS or k != 0.0:
				kb = k
		merge_number(numbers, roundi(dmg), Tune.f("damage_number_time"), Tune.f("damage_number_merge"), rng.randf_range(-10.0, 10.0) if rng else 0.0)
		if bool(hit.mods.get("crit", false)) and not numbers.is_empty():
			numbers[-1]["crit"] = true
	# boss mash fix (2026-12-01): an ordinary blow no longer staggers a boss
	# (boss_hit_stun_mult 0, was boss_stun_mult 0.3), so standing at it and
	# mashing attack does not freeze its moves; Надлом and parry still do
	if hit.stun > 0.0:
		stun = maxf(stun, hit.stun * (Tune.f("boss_hit_stun_mult") if boss else 1.0))
	# GD-07: a combo finisher cancels a light enemy's wind-up (same path as the arm cut).
	if hp > 0.0 and DamageRules.fin_interrupts(hit, weight, is_winding(), boss or mark != "", Tune.data):
		_cancel_attack()
	damaged.emit(self, dmg, hit)
	if dmg > 0.0 and status.thread > StatusSet.EPS and hit.kind != Hit.Kind.TICK and hit.kind != Hit.Kind.SHARE:
		_share_thread(dmg, ctx)
	if limb != "":
		_cut(limb, hit.from_x)
	elif nick > 0:
		_nick(nick)
	if hit.has_status() or hit.boss_burst_min > 0:
		_apply_statuses(hit, ctx)
	_after_hurt(hit)
	if asleep:
		_wake_my_pack()
	if bm and hp > 0.0 and dmg > 0.0:
		add_break(bm.fill_for(hit.kind, float(hit.mods.get("flare_power", 1.0)), bool(hit.mods.get("limb_part", false))))
	if hp <= 0.0 and not dead and _navi_lay_down(hit):
		return dmg
	if hp <= 0.0 and not dead:
		hp = 0.0
		dead = true
		if bm and bm.broken():
			EnvExecution.try_execute(self)
			Events.break_finished.emit(self)
		if limb == "":
			_death_variant(hit)
		_status_death(status_ctx())
		_navi_on_death(hit)
		died.emit(self, hit)
		Events.enemy_killed.emit(self, hit)
	return dmg

## Throws the enemy upward (up strike, F7). Flyers and bosses are not launched.
func launch(speed: float) -> void:
	if flies or boss or dead:
		return
	vel.y = -DamageRules.launch_speed(speed, weight)

## Puts a tina shield of `amount` on for `time` s (the larger shield wins, the
## timer restarts). Водяница's song calls it.
func give_tina(amount: float, time: float) -> void:
	tina = maxf(tina, amount)
	tina_t = time

## Hastes this enemy for `time` s (the timer restarts). Лесавка's whistle calls it.
func give_haste(mult: float, cd_mult: float, time: float) -> void:
	haste_mult = mult
	haste_cd_mult = cd_mult
	haste_t = time

func _wake_my_pack() -> void:
	if world and pack >= 0:
		world.wake_pack(pack)
	else:
		wake()

# ---------------- limb zones (GDD limb-zones) ----------------

## The kind's row of limb_zones.json ({} = no zones).
func limb_row() -> Dictionary:
	return Tune.table("limb_zones").get(kind_id, {})

## True when this enemy has limb zones now (never bosses; elites by the knob).
func limbs_on() -> bool:
	return LimbRules.eligible(limb_row(), boss, mark != "", prop, Tune.data)

## The live zones in world space ({"arm": Rect2, "head": Rect2}).
func limb_zones() -> Dictionary:
	if not limbs_on():
		return {}
	return LimbRules.zones(limb_row(), position, w, h, face, arm_off, head_off)

## Which part a hero strike rect cuts: "arm", "head" or "" (limb-zones F1, §3.2-3.3).
func limb_at(strike: Rect2, dir: String, hero_x: float, hero_airborne: bool) -> String:
	if not limbs_on() or dead:
		return ""
	return LimbRules.pick(strike, hurt_rect(), limb_row(), position, w, h, face, dir, hero_x, hero_airborne, st, arm_off, head_off, Tune.data)

## Cuts `limb` (already checked by hurt()): sets the flag, changes the attack,
## throws the part, shows the word, hit-stop and shake, emits limb_severed.
func _cut(limb: String, from_x: float) -> void:
	var row := limb_row()
	var away := 1 if position.x >= from_x else -1
	if limb == LimbRules.ARM:
		arm_off = true
		stats = LimbRules.one_arm_stats(stats, row.get("one_arm", {}))
		if bool(row.get("drops_shield", false)):
			front_shield = false
		# The attack is cancelled: a stagger, then a fresh decision (§3.2).
		_cancel_attack()
	else:
		head_off = true
		eye_pts.clear()
	_spawn_part(limb, row, away)
	status.add_fx("burst", Tune.f("status_fx_time") * 1.5)
	_mark().say("Без руки!" if limb == LimbRules.ARM else "Голова с плеч!", Tune.f("limb_word_time"))
	Audio.play_at(&"limb_sever" if limb == LimbRules.ARM else &"limb_head_pop", position)
	if world:
		world.request_hitstop(Tune.f("limb_hitstop"))
		world.add_shake(Tune.f("limb_shake"))
		if limb == LimbRules.HEAD:  # the signature moment: a beat of slow time and a flash
			world.request_slow(Tune.f("limb_head_slow"), Tune.f("limb_head_slow_t"))
			world.add_flash(Tune.f("limb_head_flash"))
	limb_severed.emit(self, limb)
	Events.limb_cut.emit(self, limb)

## Cancels the attack in progress: a limb_arm_stagger stagger, then a fresh
## decision after limb_arm_recover (the arm cut §3.2; GD-07 finisher interrupt).
func _cancel_attack() -> void:
	st = "idle"
	t = 0.0
	vel.x = 0.0
	stun = maxf(stun, Tune.f("limb_arm_stagger"))
	cd = maxf(cd, Tune.f("limb_arm_recover"))

## Counts one precise hit on `limb` (§3.6); true when this one cuts it.
func _count_limb_hit(limb: String) -> bool:
	limb_hits[limb] = int(limb_hits.get(limb, 0)) + 1
	return LimbRules.cuts_now(int(limb_hits[limb]), LimbRules.hits_needed(limb_row(), mark != "", Tune.data))

## A precise hit that did not cut yet (tough kinds, elites): blood and «Надруб n/N».
func _nick(n: int) -> void:
	status.add_fx("burst", Tune.f("status_fx_time"))
	var bm := break_meter()
	if bm:
		# Надлом takes over the «Надруб n/N» count (overhaul plan Б-1).
		add_break(float(bm.cfg.nick))
	else:
		_mark().say("Надруб %d/%d" % [n, LimbRules.hits_needed(limb_row(), mark != "", Tune.data)], Tune.f("limb_word_time") * 0.6)
	Audio.play_at(&"limb_sever", position, -1, 1.3)

## The hero parried this enemy's melee blow (GDD parry §3.3). Ordinary enemies
## lose the attack and are stunned for parry_stun; the arm flies when the row
## has a cuttable arm and it was attacking (on a tough kind or an elite only on
## the N-th parry). Bosses get parry_boss_stun only. Returns "arm", "nick",
## "stun" or "" (dead).
func parried(from_x: float) -> String:
	if dead:
		return ""
	# Unrevealed Навь slips through a parry outside the ward (overhaul plan Б-4).
	if not revealed():
		return "dark"
	var s := ParryRules.stun_for(boss, Tune.data)
	if navi_feinted:
		# Law 1 reward: the hero read the feint and parried the real blow.
		s = NaviHabits.feint_parry_stun(s, true, Navi.behaviour("feint"))
		navi_feinted = false
	var bm := break_meter()
	if bm:
		add_break(bm.parry_fill(boss))
	if boss:
		stun = maxf(stun, s)
		return "stun"
	var was := st
	var row := limb_row()
	var takes := limbs_on() and LimbRules.parry_takes_arm(row, was, arm_off)
	st = "idle"
	t = 0.0
	vel.x = 0.0
	stun = maxf(stun, s)
	cd = maxf(cd, Tune.f("limb_arm_recover"))
	if not takes:
		return "stun"
	if _count_limb_hit(LimbRules.ARM):
		_cut(LimbRules.ARM, from_x)
		stun = maxf(stun, s)
		return "arm"
	_nick(int(limb_hits[LimbRules.ARM]))
	return "nick"

## The death of an ordinary enemy, one of two (§3.5): plain, or with the head
## or the arm flying (harmless) when the killing blow met that zone or by
## death_sever_chance. Bosses and kinds without a row always die plainly.
func _death_variant(hit: Hit) -> void:
	# TD-04 (visual-audit 2026-12-02): limb severing is removed (owner); the
	# only cut left is the knight's arm on the Nth parry, so a death never
	# throws a part, whatever zone the killing blow lands in.
	if not Tune.data.get("death_severs", false) or not limbs_on() or ice_copy:
		return
	var roll := rng.randf() if rng else 1.0
	var part := LimbRules.death_part(hit.zone, roll, limb_row(), arm_off, head_off, Tune.data)
	if part == "":
		return
	if part == LimbRules.HEAD:
		head_off = true
		eye_pts.clear()
	else:
		arm_off = true
	var p := _spawn_part(part, limb_row(), 1 if position.x >= hit.from_x else -1)
	p.dmg = 0.0
	status.add_fx("burst", Tune.f("status_fx_time") * 1.5)
	Audio.play_at(&"limb_head_pop" if part == LimbRules.HEAD else &"limb_sever", position)
	death_severed = part
	limb_severed.emit(self, part)

## Geometric zone a hero strike rect meets ("head", "arm", "body"; "" = no zones).
func limb_zone_at(strike: Rect2, dir: String, hero_x: float) -> String:
	if not limbs_on() or dead:
		return ""
	return LimbRules.zone_of(strike, hurt_rect(), limb_row(), position, w, h, face, dir, hero_x, arm_off, head_off, Tune.data)

func _mark() -> LimbMark:
	if _limb_mark == null:
		_limb_mark = LimbMark.new()
		_limb_mark.name = "LimbMark"
		_limb_mark.enemy = self
		add_child(_limb_mark)
	return _limb_mark

## The flying piece (placeholder shape in the kind's colours, LimbPart).
func _spawn_part(limb: String, row: Dictionary, away: int) -> LimbPart:
	var part := LimbPart.new()
	part.limb = limb
	part.source = self
	part.world = world
	part.life = Tune.f("limb_part_life")
	var body := Color(String(stats.get("color", "#666666")))
	part.eye = Color(String(stats.get("eye", "#ffffff")))
	if limb == LimbRules.ARM:
		var key := String(row.get("arm_colour", ""))
		part.colour = Color(String(stats[key])) if stats.has(key) else (Color(key) if key.begins_with("#") else body.darkened(0.2))
		var ln := float(row.get("arm_len", 30.0))
		part.poly = PackedVector2Array([Vector2(0, -3), Vector2(ln, -4), Vector2(ln + 4, 0), Vector2(ln, 4), Vector2(0, 3)])
		var rt: Array = row.get("arm_root", [0.3, 0.6])
		part.position = position + Vector2(float(rt[0]) * w * face, -float(rt[1]) * h)
		part.vel = LimbRules.part_velocity(away, Tune.f("limb_arm_speed"), Tune.f("limb_arm_up"))
		part.spin = 9.0 * away
	else:
		var hs: Array = row.head
		var rr := Tune.f("limb_head_r")
		part.r = rr
		part.colour = body.lightened(0.05)
		var pts := PackedVector2Array()
		for i in 10:
			var a := TAU * float(i) / 10.0
			pts.append(Vector2(cos(a) * rr, sin(a) * rr * 0.9 - rr * 0.6))
		part.poly = pts
		part.position = position + Vector2((float(hs[0]) + float(hs[1])) * 0.5 * w * face, -float(hs[3]) * h + rr)
		part.vel = LimbRules.part_velocity(away, Tune.f("limb_head_speed"), Tune.f("limb_head_up"))
		part.spin = 7.0 * away
		# The head is the hero's weapon now: its damage scales with the location
		# tier, not with the difficulty's enemy_dmg (that one is for blows on the
		# hero; review P0-11 / BUG-A).
		part.dmg = Tune.f("limb_head_dmg") * tier_mult(tier, Tune.f("tier_dmg"))
		part.stun = Tune.f("limb_head_stun")
		part.kb = Tune.f("limb_part_kb")
	if world:
		world.add_child(part)
	else:
		orphan_parts.append(part)
	last_part = part
	return part

# ---------------- tick ----------------

## Seconds between wake checks of a dormant enemy.
const DOZE_STEP: float = 0.2
## True while the enemy sleeps off screen with nothing going on: its tick only
## checks for waking every DOZE_STEP s and it is not redrawn (perf, p95 spikes
## on the developer's PC: a whole level's packs ticked every frame).
var dormant: bool = false
var _doze_t: float = 0.0

## Whether the enemy is inside the visible screen plus a margin.
func _on_screen() -> bool:
	if not is_inside_tree():
		return true
	var r := get_viewport().get_visible_rect().grow(Tune.f("doze_margin") if Tune.data.has("doze_margin") else 260.0)
	return r.has_point(get_global_transform_with_canvas().origin)

## Advances the dormant state; true = skip this tick.
func _doze(dt: float) -> bool:
	if not asleep or dead or flash > 0.0 or stun > 0.0 or not numbers.is_empty() \
			or not (flies or on_ground()) or _on_screen():
		dormant = false
		return false
	dormant = true
	_doze_t += dt
	if _doze_t < DOZE_STEP:
		return true
	_doze_t = 0.0
	if should_wake(hero_pos() - position, hp, max_hp, Tune.f("aggro_range"), Tune.f("aggro_range_y")) and hero():
		dormant = false
		return false
	return true

func _physics_process(dt: float) -> void:
	if world and world.hitstop > 0.0:
		return
	if _doze(dt):
		return
	if world:
		dt *= world.time_mult()
	if _brk and not dead:
		_brk.tick(dt)
	if nav_k > 0.0 or veiled_kind():
		_nav_look(dt)
	if is_nav() and has_meta(&"first_nav"):
		_first_nav_tick()
	anim += dt
	flash -= dt
	var lag := HpBarArt.lag_step(bar_ghost, bar_hold, bar_last_k, hp_frac(), dt, Tune.f("hp_ghost_hold"), Tune.f("hp_ghost_rate"))
	bar_ghost = lag.x
	bar_hold = lag.y
	bar_last_k = lag.z
	# CD-3: the wind-up glow counts as «seen» for unseen_grace s after it ends.
	glow_t = Tune.f("unseen_grace") if is_winding() else maxf(0.0, glow_t - dt)
	alert = maxf(0.0, alert - dt)
	for n: Dictionary in numbers:
		n.t -= dt
	numbers.assign(numbers.filter(func(n: Dictionary) -> bool: return n.t > 0.0))
	if dead:
		# Bug 14: the short status effects (the discharge's bolt lines) fade on
		# a dead body too (they were ticked only while alive), and a body no
		# timer frees is freed after DEAD_MAX_S anyway.
		for f: Dictionary in status.fx:
			f.t = float(f.t) - dt
		status.fx.assign(status.fx.filter(func(f: Dictionary) -> bool: return float(f.t) > 0.0))
		dead_t += dt
		if dead_t > DEAD_MAX_S and not boss and not prop:
			queue_free()
			return
		if has_mark("blast") and mark_blast_t >= 0.0:
			mark_blast_t += dt
			if mark_blast_t < Tune.f("death_blast_delay"):
				queue_redraw()
				return
			_death_blast()
			mark_blast_t = -1.0
		if _navi_echo_tick(dt):
			queue_redraw()
			return
		_dead_tick(dt)
		queue_redraw()
		return
	if (navi_hidden or navi_emerge > 0.0 or navi_down >= 0.0 or navi_rise > 0.0) and _navi_late_tick(dt):
		queue_redraw()
		return
	wall_cd -= dt
	since_wall += dt
	if tina_t > 0.0:
		tina_t -= dt
		if tina_t <= 0.0:
			tina = 0.0
	if haste_t > 0.0:
		cd -= ForestRules.haste_cd_extra(dt, haste_t, haste_cd_mult)
		haste_t -= dt
	_tick_status(dt)
	if dead:
		queue_redraw()
		return
	if asleep:
		vel.x = 0.0
		if should_wake(hero_pos() - position, hp, max_hp, Tune.f("aggro_range"), Tune.f("aggro_range_y")) and hero():
			_wake_my_pack()
	elif hop != null and hop.airborne():
		_hop_tick(dt)  # a hop in the air is committed: the arc lands it (no mid-air snap to the old floor)
	elif _pre_behave(dt):
		pass
	elif stun > 0.0:
		_hop_drop()
		stun = maxf(0.0, stun - dt)
		var k := pow(Tune.f("stun_damp"), dt * 60.0)
		vel.x *= k
		if flies:
			vel.y *= k
	elif _navi_busy(dt):
		_hop_drop()
	elif mark != "" and _mark_tick(dt):
		_hop_drop()
	elif _hop_tick(dt):
		pass
	elif status.blinded():
		# Blind (gods-expansion §3.5): wind-ups and steps run slower.
		_behave(dt * (Tune.f("blind_boss_slow") if boss else Tune.f("blind_slow")))
	else:
		_behave(dt)
	if status.rooted():
		# Roots (§3.7): no walking, no jumping; flyers hang; attacks still allowed.
		vel.x = 0.0
		vel.y = 0.0 if flies else maxf(vel.y, 0.0)
	if not asleep:
		_navi_tick(dt)
	_move(dt)
	if not asleep and not dead and stun <= 0.0:
		_touch_hero()
	queue_redraw()

## Gravity, movement, floor, flyer band and walls; knockback decay.
func _move(dt: float) -> void:
	if hop != null and hop.airborne():
		return  # PlatformHop places the body on its arc
	var ground := ground()
	if not flies:
		vel.y = minf(vel.y + Tune.f("gravity") * dt, Tune.f("max_fall"))
	position += (vel * ForestRules.haste_speed(haste_t, haste_mult) * _navi_speed() + Vector2(kb, 0.0)) * dt
	if flies and fly_box.has_area():
		position = position.clamp(fly_box.position + Vector2(w / 2.0, h), fly_box.end - Vector2(w / 2.0, 0.0))
	elif flies:
		position.y = clampf(position.y, Tune.f("flyer_ceiling") + h, ground - Tune.f("flyer_floor"))
	elif position.y >= ground:
		position.y = ground
		vel.y = 0.0
	var at_wall := 0
	if span.y > span.x and not flies:
		# Level mode: never walk off the own floor span; only a real wall end slams.
		var hw := w / 2.0
		if position.x <= span.x + hw:
			at_wall = -1 if span_wall.x == 1 else 0
		elif position.x >= span.y - hw:
			at_wall = 1 if span_wall.y == 1 else 0
		position.x = clampf(position.x, span.x + hw, maxf(span.x + hw, span.y - hw))
	elif room_w > 0.0:
		var m := w / 2.0 + Tune.f("wall_margin")
		if position.x <= m:
			at_wall = -1
		elif position.x >= room_w - m:
			at_wall = 1
		position.x = clampf(position.x, m, room_w - m)
	_check_slams(at_wall)
	kb *= pow(drag, dt)

## States in which the body only moves, waits or winds up: touching the
## hero there costs contact × tuning contact_idle_mult (fair deaths, review
## P0-2: a body is not an attack; charges, bites, dives and lunges still hurt).
const PASSIVE_TOUCH: Array[String] = ["walk", "idle", "run", "hover", "stand", "recover", "approach",
	"guard", "hide", "gone", "under", "hang", "appear", "land", "stuck", "crouch"]

## True when the enemy's centre is on screen, at least shoot_view_margin px
## inside the edge (review P0-2: nobody fires from beyond the frame). Out of a
## world (unit tests) it is always true.
func in_view() -> bool:
	if world == null or not is_inside_tree():
		return true
	var r := get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	return r.grow(-Tune.f("shoot_view_margin")).has_point(center())

## True when touching this enemy now is not an attack (pure on `st`).
func passive_touch() -> bool:
	return st in PASSIVE_TOUCH or is_winding()

## Touch damage (GDD §3.1): only awake, not stunned enemies with contact > 0;
## a passive body (passive_touch) deals contact × contact_idle_mult.
func _touch_hero() -> void:
	var c := contact_damage()
	if passive_touch():
		c *= Tune.f("contact_idle_mult")
	var p := hero()
	if c <= 0.0 or p == null or p.dead:
		return
	var pr := Rect2(p.position.x - Player.W / 2.0, p.position.y - Player.H, Player.W, Player.H)
	if pr.intersects(hurt_rect()):
		hurt_hero(c, Hit.Kind.CONTACT)

# ---------------- drawing helpers (placeholder art) ----------------

## Soft light spot (wind-ups and shots glow, amulet-and-flare §3).
func _draw_glow(at: Vector2, radius: float, c: Color, alpha: float) -> void:
	for i in 6:
		var k := 1.0 - float(i) / 6.0
		PaintFx.circle(self, at, radius * k, Color(c, alpha * 0.18))

## Cap of the hero's light radius this enemy imposes, px (0 = none; Лихо's
## «уходит в Навь», enemies-and-elites §3.10). The Ward takes the smallest cap;
## while it is > 0 the enemy is veiled outside the ward like a Навья creature.
func light_cap() -> float:
	return 0.0

## True when this enemy stands in the light: always, unless it can hide
## outside the ward (veiled_kind) and is not revealed now. Read by the rim
## (CD-3), the weakness rule (CD-5) and the unseen-hit count (CD-3).
func in_light() -> bool:
	if world == null or world.player == null or not is_instance_valid(world.player):
		return true
	return revealed()

## Two glowing eyes of the kind's colour; closed slits while asleep. `flip` is the
## x scale of the current draw transform (kinds that mirror with face pass it),
## so the recorded eye points are in plain local space.
## False hides the glowing rage eyes (a blinded boss has none to show).
func _rage_eyes_shown() -> bool:
	return true

func _draw_eyes(a: Vector2, b: Vector2, size: float, flip: float = 1.0) -> void:
	if head_off:
		eye_pts.clear()
		return
	eye_pts.assign([Vector2(a.x * flip, a.y), Vector2(b.x * flip, b.y)])
	eye_size = size
	var c := Color(String(stats.get("eye", "#ffffff")))
	for p: Vector2 in [a, b]:
		if asleep:
			PaintFx.line(self, p - Vector2(size, 0), p + Vector2(size, 0), c, 2.0)
		else:
			PaintFx.circle(self, p, size * 2.2, Color(c, 0.25))
			PaintFx.circle(self, p, size, c)

## Light outline of the body while winding up.
func _draw_windup_outline(points: PackedVector2Array) -> void:
	if not is_winding():
		return
	var closed := points.duplicate()
	closed.append(points[0])
	# «Контрастные замахи» (И-10, accessibility.json hc_windup) thicken both lines.
	var hc: Dictionary = (GameSettings.access_table().get("hc_windup", {}) as Dictionary) if GameSettings.hc_windups_on else {}
	PaintFx.polyline(self, closed, Color(0.05, 0.0, 0.0, 0.9), float(hc.get("edge", 7.0)))  # dark edge first: reads on any ground
	PaintFx.polyline(self, closed, Color(1.0, 0.95, 0.9) if t <= Tune.f("windup_blink") else GameSettings.threat(), float(hc.get("line", 5.0)))

## Health 0..1 (the bar's lit part).
func hp_frac() -> float:
	return clampf(maxf(hp, 0.0) / maxf(max_hp, 1.0), 0.0, 1.0)

## False for the kinds whose health is the screen BossBar (bosses, mini
## bosses): no bar over their head.
func shows_world_bar() -> bool:
	return true

## The painted hp bar (HpBarArt "mob"), fill `fill_w` wide centred over the
## head at y `cy`; the plain bar when the art is missing. Call with the
## transform reset.
func draw_hp_bar(fill_w: float, cy: float, colour: Color = Color("#d8402e")) -> Rect2:
	var fill := HpBarArt.natural_fill(HpBarArt.row("mob"), fill_w, Vector2(0, cy))
	if not HpBarArt.draw(self, "mob", fill, hp_frac(), bar_ghost, colour):
		PaintFx.rect(self, fill.grow(1.5), Color(0, 0, 0, 0.6))
		PaintFx.rect(self, Rect2(fill.position, Vector2(fill.size.x * bar_ghost, fill.size.y)), Color(HpBarArt.GHOST, 0.8))
		PaintFx.rect(self, Rect2(fill.position, Vector2(fill.size.x * hp_frac(), fill.size.y)), colour)
	return fill

## True when the world hp bar shows: a living, visible enemy that lost health
## (or whose ghost bar still trails). Location bugs 2026-12-08, bug 14: after a
## Perun discharge the empty bars of the killed stayed over the room. Pure (tested).
static func bar_shown(hp_now: float, hp_max: float, ghost: float, is_dead: bool, hidden: bool) -> bool:
	return not is_dead and not hidden and (hp_now < hp_max or ghost < 0.999)

## Draws the hp bar, the "!" sign, the state name and the damage numbers.
## Call from _draw() with the transform reset.
func _draw_overlay() -> void:
	draw_set_transform(Vector2.ZERO)
	var font: Font = UiFont.get_font()
	if _navi_sign:
		_navi_sign.queue_redraw()
	if bar_shown(hp, max_hp, bar_ghost, dead, navi_hidden) and mark == "" and shows_world_bar():
		draw_hp_bar(Tune.f("hp_bar_w"), -h - 20.0)
	if _brk and not dead and (_brk.fill > 0.0 or _brk.broken()):
		_draw_break_bar()
	if mark != "":
		_draw_mark(font)
	if tina > 0.0:
		# Tina shield: a green contour round the body (bestiary §3.2 Водяница).
		var tc := Color(String(Tune.get_value("tina_colour")))
		var r := Rect2(-w / 2.0 - 5.0, -h - 5.0, w + 10.0, h + 8.0)
		PaintFx.rect(self, r, Color(tc, 0.18), true)
		PaintFx.rect(self, r, Color(tc, 0.75 + 0.25 * sin(anim * 6.0)), false, 3.0)
	if ice_copy and not art_skin:
		# Ice copy (bestiary §3.4 Мара): a pale ice contour with glints (a drawn
		# skin shows the copy through ice_copy.gdshader instead).
		var ic := Color(String(Tune.get_value("ice_tint")))
		var ir := Rect2(-w / 2.0 - 4.0, -h - 4.0, w + 8.0, h + 6.0)
		PaintFx.rect(self, ir, Color(ic, 0.5), true)
		PaintFx.rect(self, ir, Color(Color.WHITE, 0.7 + 0.3 * sin(anim * 5.0)), false, 3.0)
		for gi in 3:
			var gp := Vector2(-w * 0.3 + gi * w * 0.3, -h * (0.3 + 0.25 * gi))
			PaintFx.line(self, gp + Vector2(-5, 0), gp + Vector2(5, 0), Color.WHITE, 2.0)
			PaintFx.line(self, gp + Vector2(0, -5), gp + Vector2(0, 5), Color.WHITE, 2.0)
	if haste_t > 0.0:
		# Haste: rust sparks at the feet (bestiary §3.3 Лесавка).
		var hc := Color(String(Tune.get_value("haste_colour")))
		for i in 5:
			var ph := fmod(anim * 2.5 + i * 0.2, 1.0)
			PaintFx.circle(self, Vector2((i - 2) * w * 0.22 + sin(anim * 7.0 + i) * 3.0, -ph * 18.0), 2.5 * (1.0 - ph) + 1.0, Color(hc, 1.0 - ph))
	if hop != null and hop.phase == "tell":
		_draw_hop_tell()
	if alert > 0.0:
		WorldText.glow(self, Vector2(-6, -h - 26), Loc.t("!"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(30), alert_colour)
	if show_state:
		draw_string(font, Vector2(-30, -h - 52), Loc.t("%s %.2f" % ["zz" if asleep else st, t]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(16), Color(0.8, 1, 0.9))
	_draw_status(font)
	if dissolve_t < 0.0:
		draw_numbers(self)

## The Надлом bar under the hp bar: gold fill, white and pulsing while broken.
func _draw_break_bar() -> void:
	var r := Rect2(-30, -h - 11, 60, 5)
	if _brk.broken():
		var k := _brk.broken_t / maxf(float(_brk.cfg.broken_time), 0.01)
		# the same painted log bar as the health, the fill white and blinking
		var fb := HpBarArt.natural_fill(HpBarArt.row("mob"), 48.0, r.get_center())
		if not HpBarArt.draw(self, "mob", fb, k, k, Color(0.78, 0.78, 0.78), [], 0.75 + 0.25 * sin(anim * 18.0)):
			PaintFx.rect(self, r.grow(1.5), Color(0, 0, 0, 0.8))
			PaintFx.rect(self, Rect2(r.position, Vector2(r.size.x * k, r.size.y)), Color(1, 1, 1, 0.75 + 0.25 * sin(anim * 18.0)))
		var font: Font = UiFont.get_font()
		draw_string_outline(font, Vector2(-40, -h + 8), Loc.t("НАДЛОМ"), HORIZONTAL_ALIGNMENT_CENTER, 80, UiFont.px(16), 4, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(-40, -h + 8), Loc.t("НАДЛОМ"), HORIZONTAL_ALIGNMENT_CENTER, 80, UiFont.px(16), Color("#fff3c4"))
	else:
		# the stagger meter: the painted log bar, shorter, filling in gold
		var fg := HpBarArt.natural_fill(HpBarArt.row("mob"), 48.0, r.get_center())
		if not HpBarArt.draw(self, "mob", fg, _brk.fill, _brk.fill, Color("#f0c24a")):
			PaintFx.rect(self, r.grow(1.5), Color(0, 0, 0, 0.8))
			PaintFx.rect(self, Rect2(r.position, Vector2(r.size.x * _brk.fill, r.size.y)), Color("#f0c24a"))

## Draws the floating damage numbers on `ci` (this enemy, or the number layer
## that outlives the death dissolve, so the killing blow's number stays whole).
func draw_numbers(ci: CanvasItem) -> void:
	var font: Font = UiFont.get_font()
	var life := Tune.f("damage_number_time")
	for i in numbers.size():
		var n: Dictionary = numbers[i]
		var stack := float(numbers.size() - 1 - i) * 18.0  # older numbers sit higher
		# a crit is a big gold number with «!» (overhaul plan Б-3, И-14)
		var crit := bool(n.get("crit", false))
		# И-14: small numbers are an option (off by default); crits always show.
		if not crit and not GameSettings.numbers_on:
			continue
		var fs := 30 if crit else 22
		var txt := (str(n.v) + "!") if crit else str(n.v)
		# UX review 2026-11-29: numbers faded into the bright Flare ring; a thick
		# ink outline now, and the number stays solid until its last third.
		var a := clampf(3.0 * n.t / life, 0.0, 1.0)
		var col := Color(1.0, 0.78, 0.2, a) if crit else Color(1, 0.9, 0.5, a)
		var at := Vector2(n.x - 8, -h - 26 - stack - (life - n.t) * 60.0)
		ci.draw_string_outline(font, at, Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs), 9 if crit else 8, Color(0.055, 0.04, 0.03, a))
		ci.draw_string(font, at, Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs), col)
		if crit:
			# «Крит!» over the number in its own colour (Б-3; tuning.json "crit_popup")
			var cp: Dictionary = Tune.data.get("crit_popup", {})
			var cc := Color(String(cp.get("colour", "#7fe3ff")))
			cc.a = n.t / life
			var cfs := int(cp.get("size", 20))
			var wat := at - Vector2(0, fs - 2)
			ci.draw_string_outline(font, wat, Loc.t(String(cp.get("word", "Крит!"))), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(cfs), 5, Color(0.055, 0.04, 0.03, n.t / life))
			ci.draw_string(font, wat, Loc.t(String(cp.get("word", "Крит!"))), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(cfs), cc)

## Adds `v` to the floating numbers: within `window` s of the newest one it is
## summed into it (fast hits read as one number, review P1-2), else a new one.
## Older numbers are spread apart vertically when drawn. Pure on `nums`.
static func merge_number(nums: Array[Dictionary], v: int, life: float, window: float, x: float) -> void:
	if not nums.is_empty() and float(nums[-1].t) > life - window:
		nums[-1].v = int(nums[-1].v) + v
		nums[-1].t = life
		return
	nums.append({ "v": v, "t": life, "x": x })

## Call first in _draw(): with a drawn skin attached (art_skin) paints the
## wind-up glow and the overlay and returns true, so the code body is skipped.
func _skin_draw() -> bool:
	if not art_skin:
		return false
	_draw_windup_glow()
	_draw_overlay()
	return true

## Wind-up glow behind the body; call first in _draw().
func _draw_windup_glow() -> void:
	if is_winding():
		_draw_glow(center() - position, Tune.f("windup_glow_r"), Color(1.0, 0.85, 0.6), Tune.f("windup_glow_a"))

# ---------------- god statuses (gods-and-runes §3.7-3.9, §3.11, §3.14) ----------------

## Build context of the hero (RunBuild.ctx) or the base one without a hero.
func status_ctx() -> Dictionary:
	var p := hero()
	if p and p.build:
		return p.build.ctx(Tune.data)
	return StatusSet.default_ctx(Tune.data)

## Colour of a god (gods.json), white for an unknown id.
static func god_colour(god: String) -> Color:
	var r: Dictionary = Tune.table("gods").get(god, {})
	return Color(String(r.get("colour", "#ffffff")))

func _say(text: String, god: String, always: bool = false) -> void:
	status.say(text, god, Tune.f("status_word_time"), Tune.f("status_word_cd"), always)

## A status-made hit on this enemy (discharge, burst, burn tick, duo effects).
## _status_hit with Hit.tag set, so damage can be told apart by source (balance pass 7).
func _status_hit_t(tag: String, kind: Hit.Kind, dmg: float, ctx: Dictionary) -> Hit:
	var h := _status_hit(kind, dmg, ctx)
	h.tag = tag
	return h

func _status_hit(kind: Hit.Kind, dmg: float, ctx: Dictionary) -> Hit:
	var h := Hit.make(kind, dmg, position.x, 0.0)
	h.nested = true
	h.mods = (ctx.get("mods", {}) as Dictionary).duplicate()
	h.source = hero()
	return h

## Puts the statuses carried by `hit` on this enemy (§3.7 "Повторное наложение").
func _apply_statuses(hit: Hit, ctx: Dictionary) -> void:
	var duos: Dictionary = ctx.get("duos", {})
	if status.add_burn(hit.burn) or hit.burn > 0.0:
		_say("ГОРИТ", "kupala")
	if hit.curse > 0.0:
		status.add_curse(hit.curse)
		_say("ПРОКЛЯТ", "veles")
	if hit.root > 0.0:
		var dur := hit.root * float(ctx.get("root_mult", 1.0)) * (Tune.f("boss_root_mult") if boss else 1.0)
		if status.add_root(dur, Tune.f("root_immune")):
			_say("ОПЛЕТЁН", "zhiva")
		else:
			status.add_fx("dry", Tune.f("status_fx_time"))
	if hit.cuts > 0:
		var added := status.add_cuts(hit.cuts, int(Tune.f("cut_max")), Tune.f("cut_time"))
		_say("ПОРЕЗ %d" % status.cuts, "stribog", true)
		if added > 0 and duos.has("duo_naviwind"):
			status.add_curse(Tune.f("curse_time") * float((duos["duo_naviwind"] as Dictionary).get("curse", 0.5)))
			_say("ПРОКЛЯТ", "veles")
		if boss and hit.boss_burst_min > 0 and status.cuts >= hit.boss_burst_min:
			cut_burst(1.0)
	if hit.shock > 0:
		var need := int(ctx.get("shock_need", 3))
		var fire := status.add_shock(hit.shock, need)
		if not fire:
			_say("ЗАРЯД %d/%d" % [status.shock, need], "perun", true)
		elif not dead:
			discharge(false, hit.extra_jumps)
	if hit.discharge and not dead:
		discharge(false, hit.extra_jumps)
	_apply_timers(hit, ctx)

## The timer statuses of gods-expansion §3.2 (wet, thread, blind, halo, yar,
## gloom, prey, expose), then Kupala's steam and the thread duos.
func _apply_timers(hit: Hit, ctx: Dictionary) -> void:
	var duos: Dictionary = ctx.get("duos", {})
	for st: String in hit.timers:
		var dur := float(hit.timers[st])
		if st == "thread" and status.thread <= StatusSet.EPS:
			_make_thread_room(int(Tune.f("thread_cap")) if hit.ignore_cap else int(ctx.get("thread_max", Tune.f("thread_max"))))
		if status.add_timer(st, dur):
			var g := TIMER_GOD.get(st, "") as String
			_say(String((Tune.table("gods").get(g, {}) as Dictionary).get("word", st.to_upper())), g)
	if status.wet > StatusSet.EPS and status.burning() and status.steam_cd <= StatusSet.EPS and not dead:
		steam(ctx)
	if hit.kind != Hit.Kind.SHARE and status.thread > StatusSet.EPS and not hit.nested:
		var others := _linked()
		if duos.has("duo_fate_fire") and hit.burn > 0.0:
			for o in others:
				o.status.add_burn(Tune.f("burn_time") * float((duos["duo_fate_fire"] as Dictionary).get("burn", 0.5)))
		if duos.has("duo_fate_navi") and hit.curse > 0.0:
			for o in others:
				o.status.add_curse(Tune.f("curse_time") * float((duos["duo_fate_navi"] as Dictionary).get("curse", 0.5)))

## God of each timer status (the word and its colour).
const TIMER_GOD: Dictionary = { "wet": "kupala", "thread": "mokosh", "blind": "dazhbog", "halo": "khors",
	"yar": "yarilo", "gloom": "chernobog", "prey": "semargl", "expose": "svyatovit" }

## Kupala's steam (gods-expansion §3.3): wet comes off, every enemy within
## steam_r (this one too) takes steam_dmg × k_steam, no knockback, no chains.
func steam(ctx: Dictionary) -> void:
	status.wet = 0.0
	status.steam_cd = Tune.f("steam_cd")
	var k := float(ctx.get("steam_k", 1.0))
	status.add_fx("steam", Tune.f("status_fx_time") * 1.4)
	_say("ПАР", "kupala", true)
	_night_fire(ctx)
	var targets: Array[Enemy] = [self]
	targets.append_array(_around(Tune.f("steam_r")))
	for o in targets:
		var h := _status_hit_t("steam", Hit.Kind.STATUS, Tune.f("steam_dmg") * k, ctx)
		o.hurt(h)

## Купальская ночь (duo_kupala_night, ТЗ SD-01): while the hero is below
## `below` of max hp, every steam leaves a Kupala bonfire (KupalaFire) here.
func _night_fire(ctx: Dictionary) -> void:
	var duos: Dictionary = ctx.get("duos", {})
	var p := hero()
	if p == null or world == null or not DuoRules.night_fire(duos, p.hp, Legacy.max_hp()):
		return
	world.add_child(KupalaFire.make(p, Vector2(position.x, ground()), duos["duo_kupala_night"]))

## Other living enemies on a thread (Mokosh).
func _linked() -> Array[Enemy]:
	var out: Array[Enemy] = []
	if not is_inside_tree():
		return out
	for n in get_tree().get_nodes_in_group("enemies"):
		var o := n as Enemy
		if o and o != self and not o.dead and o.status.thread > StatusSet.EPS:
			out.append(o)
	return out

## Keeps at most `cap` - 1 other threads so this one fits: the thread that ends
## soonest goes first (gods-expansion §3.4).
func _make_thread_room(cap: int) -> void:
	var others := _linked()
	others.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.status.thread < b.status.thread)
	while others.size() >= maxi(cap, 1):
		others[0].status.thread = 0.0
		others.remove_at(0)

## Shared damage along the threads: every other linked enemy takes dmg × share.
func _share_thread(dmg: float, ctx: Dictionary) -> void:
	var share := float(ctx.get("thread_share", Tune.f("thread_share")))
	for o in _linked():
		var h := _status_hit(Hit.Kind.SHARE, dmg * share, ctx)
		h.mods = {}
		o.status.add_fx("thread", Tune.f("status_fx_time"), center())
		o.hurt(h)

## Perun's discharge (§3.8, F3). `fed` = the last charge came from the
## Огненная гроза feed: no jumps, only this enemy is set on fire (loop cap).
func discharge(fed: bool, extra: int = 0) -> void:
	var ctx := status_ctx()
	status.shock = 0
	var jumps := StatusSet.discharge_jumps(ctx, fed, status.rooted(), extra, int(Tune.f("shock_jumps")))
	_bolt(self, center(), jumps, ctx, fed, 1.0, 0, [])

## One bolt: `first` (null for a Чёрная молния corpse bolt) and then `jumps`
## jumps from `from` over enemies not in `skip`, damage × `k`. A cursed enemy it
## kills lets out a corpse bolt (DuoRules.corpse_bolt_jumps), `depth` deep.
func _bolt(first: Enemy, from: Vector2, jumps: int, ctx: Dictionary, fed: bool, k: float, depth: int, skip: Array[Enemy]) -> void:
	var duos: Dictionary = ctx.get("duos", {})
	var chain: Array[Enemy] = []
	if first:
		chain.append(first)
	if jumps > 0 and is_inside_tree():
		var others: Array[Enemy] = []
		var pts: Array[Vector2] = []
		for n in get_tree().get_nodes_in_group("enemies"):
			var o := n as Enemy
			if o and o != first and not o.dead and not o.navi_hidden and not o in skip:
				others.append(o)
				pts.append(o.center())
		for i in StatusSet.chain(from, pts, jumps, Tune.f("shock_jump_r")):
			chain.append(others[i])
	var prev := from
	for i in chain.size():
		var e := chain[i]
		var idx := i if first else i + 1  # a corpse bolt has no origin: every target is a jump
		var h := _status_hit_t("shock", Hit.Kind.STATUS, StatusSet.discharge_dmg(Tune.f("shock_dmg"), idx,
			e.status.cursed(), 0.0, Tune.f("shock_jump_mult")) * k, ctx)
		if duos.has("duo_firestorm") and (idx == 0 or not fed):
			h.burn = Tune.f("burn_time")
		if duos.has("duo_black"):
			h.curse = Tune.f("curse_time") * float((duos["duo_black"] as Dictionary).get("curse", 0.6))
		if duos.has("duo_lifebolt"):
			h.root = Tune.f("root_time") * float((duos["duo_lifebolt"] as Dictionary).get("root", 0.5))
		if duos.has("duo_blindbolt"):
			h.timers["blind"] = Tune.f("blind_time") * float((duos["duo_blindbolt"] as Dictionary).get("blind", 0.5))
		e.status.add_fx("bolt", Tune.f("status_fx_time"), prev)
		e._say("РАЗРЯД", "perun", true)
		prev = e.center()
		var was_cursed := e.status.cursed()
		e.hurt(h)
		var cj := DuoRules.corpse_bolt_jumps(duos, was_cursed, e.dead, depth, chain.size() - 1 - i)
		if cj > 0:
			var struck: Array[Enemy] = chain.duplicate()
			struck.append_array(skip)
			_bolt(null, e.center(), cj, ctx, false, k * DuoRules.corpse_k(duos), depth + 1, struck)

## Stribog's burst (§3.9, F2): all cuts open at once. `k` = Рвущий ветер ×2.
func cut_burst(k: float) -> float:
	var n := status.take_cuts()
	if n <= 0:
		return 0.0
	status.add_fx("burst", Tune.f("status_fx_time") * 1.5)
	_say("ВСКРЫТ", "stribog", true)
	return hurt(_status_hit_t("cuts", Hit.Kind.STATUS, StatusSet.burst_dmg(Tune.f("cut_burst"), n, k), status_ctx()))

## One status tick: burn damage, firestorm feed, firewind spread.
func _tick_status(dt: float) -> void:
	var ctx := status_ctx()
	var r := status.tick(dt, Tune.data, ctx)
	if float(r.burn) > 0.0:
		hurt(_status_hit(Hit.Kind.TICK, float(r.burn), ctx))
	if dead:
		return
	if bool(r.feed) and status.add_shock(1, int(ctx.get("shock_need", 3))):
		discharge(true)
	elif bool(r.feed):
		_say("ЗАРЯД %d/%d" % [status.shock, int(ctx.get("shock_need", 3))], "perun", true)
	if bool(r.firewind):
		var fw: Dictionary = (ctx.duos as Dictionary)["duo_firewind"]
		_burn_around(float(fw.get("r", 180.0)), Tune.f("burn_time") * float(fw.get("burn", 0.7)), ctx)

## Enemies around this one (alive, not self) within `r` of its centre.
func _around(r: float) -> Array[Enemy]:
	var out: Array[Enemy] = []
	if not is_inside_tree():
		return out
	for n in get_tree().get_nodes_in_group("enemies"):
		var o := n as Enemy
		if o and o != self and not o.dead and o.center().distance_to(center()) <= r:
			out.append(o)
	return out

func _burn_around(r: float, dur: float, ctx: Dictionary) -> void:
	for o in _around(r):
		var h := _status_hit(Hit.Kind.TICK, 0.0, ctx)
		h.burn = dur
		o.hurt(h)

## statusDeath (§3.11 death duos). Boss deaths of the room skip this (caller).
func _status_death(ctx: Dictionary) -> void:
	var duos: Dictionary = ctx.get("duos", {})
	if duos.has("duo_pyre") and status.cursed() and status.burning():
		var brow: Dictionary = Tune.table("enemies").get("bloat", {})
		var dmg := float(brow.get("dmg", 22.0)) * float((duos["duo_pyre"] as Dictionary).get("dmg_mult", 2.0))
		status.add_fx("burst", Tune.f("status_fx_time") * 1.5)
		for o in _around(float(brow.get("radius", 125.0))):
			o.hurt(_status_hit_t("death_spread", Hit.Kind.STATUS, dmg, ctx))
	if duos.has("duo_cleanse") and status.rooted() and status.burning():
		_burn_around(float((duos["duo_cleanse"] as Dictionary).get("r", 150.0)), Tune.f("burn_time"), ctx)
	var gd := int(get_meta(&"gloom_depth", 0))
	if DuoRules.death_bursts(duos, status.gloom > StatusSet.EPS, status.blinded(), boss, gd, int(Tune.f("gloom_depth"))):
		_gloom_burst(ctx, gd)
	if status.thread > StatusSet.EPS and float(ctx.get("thread_pass", 0.0)) > 0.0:
		for o in _around(float(ctx.thread_pass)):
			if o.status.thread <= StatusSet.EPS:
				o.status.thread = status.thread
				o._say("НИТЬ", "mokosh")
				break
	if duos.has("duo_cycle") and status.cursed():
		for o in _around(float((duos["duo_cycle"] as Dictionary).get("r", 200.0))):
			var h := _status_hit(Hit.Kind.TICK, 0.0, ctx)
			h.root = Tune.f("root_time")
			o.hurt(h)

## Chernobog's burst (gods-expansion §3.8): every enemy within gloom_r takes
## gloom_frac × this one's max hp (≤ gloom_cap); a gloomed enemy it kills bursts
## too, `depth` deep at most gloom_depth. Bosses take it but never burst.
## ТЗ SD-01: Белбог и Чернобог blinds everyone it hits; Тьма и Навь pulls them
## to the centre, curses them, and gloom falls on those already cursed.
func _gloom_burst(ctx: Dictionary, depth: int) -> void:
	var duos: Dictionary = ctx.get("duos", {})
	var dn: Dictionary = duos.get("duo_dark_navi", {})
	var r := Tune.f("gloom_r")
	var dmg := minf(Tune.f("gloom_cap"), Tune.f("gloom_frac") * max_hp) * float(ctx.get("gloom_mult", 1.0))
	var blind := DuoRules.burst_blind(duos, Tune.f("blind_time"))
	status.add_fx("gloom", Tune.f("status_fx_time") * 1.6)
	if world:
		world.add_ring(center(), r)
	var hits := _around(r)
	for o in hits:
		var h := _status_hit_t("gloom", Hit.Kind.STATUS, dmg, ctx)
		if not dn.is_empty():
			h.curse = Tune.f("curse_time") * float(dn.get("curse", 0.6))
		var g := DuoRules.gloom_on_cursed(duos, o.status.cursed(), Tune.f("gloom_time"))
		if g > 0.0:
			h.timers["gloom"] = g
		if blind > 0.0:
			h.timers["blind"] = blind
		o.set_meta(&"gloom_depth", depth + 1)
		o.hurt(h)
		var pull := DuoRules.pull_kb(duos, position.x, o.position.x)
		if pull != 0.0 and not o.dead and not o.boss:
			o.kb = pull
	var p := hero()
	if p and p.powers and not hits.is_empty():
		p.powers.gloom_heal(hits.size())  # С-13 «Чёрная чаша»

## Буря (duo_storm, ТЗ SD-01): an enemy knocked into a wall or another enemy
## with min_shock+ charges discharges at once, the knockback aims the bolt.
## True when it discharged.
func storm_slam(ctx: Dictionary) -> bool:
	if dead:
		return false
	var j := DuoRules.storm_slam_jumps(ctx.get("duos", {}), status.shock)
	if j < 0:
		return false
	discharge(false, j)
	return true

## movement-and-combat §3.8 F10/F11: wall slam and enemy-into-enemy ("кегли").
## Both open Stribog cuts (gods-and-runes §3.9). Bosses and the dummy take no part.
func _check_slams(at_wall: int) -> void:
	if absf(kb) <= Tune.f("wall_slam_speed"):
		slam_boost = {}
	if boss or kind_id == "dummy" or wall_cd > 0.0 or absf(kb) <= Tune.f("wall_slam_speed"):
		return
	var spring := (status_ctx().duos as Dictionary).has("duo_spring") and status.rooted()
	if at_wall != 0 and signi(int(signf(kb))) == at_wall:
		var speed := absf(kb)
		wall_cd = Tune.f("wall_slam_cd")
		since_wall = 0.0
		if spring:
			status.break_roots()
		cut_burst(2.0 if spring else 1.0)
		storm_slam(status_ctx())
		var boost := slam_boost
		slam_boost = {}
		var h := Hit.make(Hit.Kind.WALL, Tune.f("wall_slam_dmg") * speed / Tune.f("wall_slam_speed") * float(boost.get("mult", 1.0)), position.x, 0.0)
		h.stun = Tune.f("wall_slam_stun")
		var wave_dmg := h.dmg
		hurt(h)
		if not boost.is_empty():
			# The Ослоп wave hits without knockback: it never starts new slams (edge case 15).
			for o: Enemy in _around(float(boost.get("r", 140))):
				o.hurt(Hit.make(Hit.Kind.WALL, wave_dmg, position.x, 0.0))
			if world:
				world.add_ring(position, float(boost.get("r", 140)))
		kb = -signf(at_wall) * speed * Tune.f("wall_bounce")
		if world:
			world.request_hitstop(Tune.f("wall_slam_hitstop"))
			world.add_shake(Tune.f("wall_slam_shake"))
		return
	if not is_inside_tree():
		return
	for n in get_tree().get_nodes_in_group("enemies"):
		var o := n as Enemy
		if o == null or o == self or o.dead or o.boss or o.kind_id == "dummy" or o.wall_cd > 0.0:
			continue
		if not o.hurt_rect().intersects(hurt_rect()):
			continue
		var speed := absf(kb)
		var dir := signf(kb)
		wall_cd = Tune.f("wall_slam_cd")
		o.wall_cd = Tune.f("wall_slam_cd")
		var o_spring := spring or ((status_ctx().duos as Dictionary).has("duo_spring") and o.status.rooted())
		if o_spring:
			o.status.break_roots()
		o.cut_burst(2.0 if o_spring else 1.0)
		cut_burst(2.0 if spring else 1.0)
		storm_slam(status_ctx())
		var ho := Hit.make(Hit.Kind.WALL, Tune.f("kegli_mult") * Tune.f("wall_slam_dmg"), o.position.x - dir, speed * Tune.f("kegli_kb") * weight)
		ho.stun = Tune.f("kegli_stun")
		o.hurt(ho)
		hurt(Hit.make(Hit.Kind.WALL, Tune.f("kegli_mult") * Tune.f("wall_slam_dmg"), position.x, 0.0))
		kb = dir * speed * Tune.f("kegli_keep")
		return

## Status visuals (§3.14) and the words, drawn by _draw_overlay().
func _draw_status(font: Font) -> void:
	var c := center() - position
	var top := -h
	if status.cursed():
		var vc := god_colour("veles")
		PaintFx.circle(self, c, maxf(w, h) * 0.7, Color(vc, 0.18))
		for i in 3:
			PaintFx.arc(self, c, maxf(w, h) * 0.55 + i * 6.0, -PI * 0.9 + anim * 1.5 + i, -PI * 0.3 + anim * 1.5 + i, 10, Color(vc, 0.8), 2.0)
	if status.burning():
		var fc := god_colour("kupala")
		for i in 4:
			var x := -w * 0.4 + w * 0.8 * float(i) / 3.0
			var fh := 14.0 + 6.0 * sin(anim * 14.0 + i * 1.7)
			PaintFx.colored_polygon(self, PackedVector2Array([Vector2(x - 6, top * 0.35), Vector2(x, top * 0.35 - fh - 10), Vector2(x + 6, top * 0.35)]), Color(fc, 0.85))
	if status.shock > 0:
		var pc := god_colour("perun")
		for i in 2 + status.shock:
			var a := anim * 7.0 + i * TAU / float(2 + status.shock)
			var p0 := c + Vector2(cos(a), sin(a)) * maxf(w, h) * 0.45
			var p1 := p0 + Vector2(cos(a + 1.2), sin(a + 1.2)) * 9.0
			var p2 := p1 + Vector2(cos(a - 0.6), sin(a - 0.6)) * 9.0
			PaintFx.polyline(self, PackedVector2Array([p0, p1, p2]), pc, 2.0)
	for i in status.cuts:
		var y := top * 0.8 + i * (h * 0.6 / 5.0)
		PaintFx.line(self, Vector2(-w * 0.35, y), Vector2(w * 0.35, y + 10), Color("#e0303a"), 3.0)
	if status.cuts > 0:
		PaintFx.circle(self, Vector2(w * 0.25, top * 0.2 + fmod(anim * 40.0, 20.0)), 2.5, Color("#c01a24"))
	var stems := status.rooted() or status.immune > 0.0
	if stems:
		var gc := god_colour("zhiva") if status.rooted() else Color("#7a5a30")
		for i in 5:
			var x := -w * 0.45 + w * 0.9 * float(i) / 4.0
			PaintFx.polyline(self, PackedVector2Array([Vector2(x, 0), Vector2(x + 5 * sin(i + anim), top * 0.25), Vector2(x - 3, top * 0.5)]), gc, 3.0)
	_draw_new_status(c, top)
	for f: Dictionary in status.fx:
		match String(f.kind):
			"steam":
				var k3 := 1.0 - float(f.t) / (Tune.f("status_fx_time") * 1.4)
				for j in 7:
					var a3 := j * TAU / 7.0 + k3 * 1.5
					PaintFx.circle(self, c + Vector2(cos(a3), sin(a3) * 0.6) * (16.0 + 60.0 * k3) + Vector2(0, -30.0 * k3), 12.0 + 14.0 * k3, Color(0.95, 0.97, 1.0, 0.55 * (1.0 - k3)))
			"thread":
				var from2: Vector2 = (f.to as Vector2) - position
				PaintFx.line(self, from2, c, Color(god_colour("mokosh"), clampf(float(f.t) * 5.0, 0.0, 1.0)), 3.0)
			"gloom":
				var k4 := 1.0 - float(f.t) / (Tune.f("status_fx_time") * 1.6)
				PaintFx.circle(self, c, 14.0 + 110.0 * k4, Color(0.05, 0.04, 0.08, 0.7 * (1.0 - k4)))
				PaintFx.arc(self, c, 14.0 + 110.0 * k4, 0.0, TAU, 32, Color(god_colour("chernobog"), 1.0 - k4), 3.0)
			"bolt":
				var from: Vector2 = (f.to as Vector2) - position
				var pts := PackedVector2Array([from])
				for k in range(1, 6):
					var q := from.lerp(c, float(k) / 6.0)
					pts.append(q + Vector2(sin(k * 7.3 + anim * 30.0) * 10.0, cos(k * 5.1) * 8.0))
				pts.append(c)
				PaintFx.polyline(self, pts, Color(god_colour("perun"), clampf(f.t * 5.0, 0.0, 1.0)), 4.0)
				PaintFx.polyline(self, pts, Color(1, 1, 1, clampf(f.t * 5.0, 0.0, 1.0)), 1.5)
			"burst":
				var k2 := 1.0 - float(f.t) / (Tune.f("status_fx_time") * 1.5)
				PaintFx.circle(self, c, 10.0 + 40.0 * k2, Color(0.9, 0.1, 0.15, 0.6 * (1.0 - k2)))
				for j in 8:
					var a2 := j * TAU / 8.0
					PaintFx.circle(self, c + Vector2(cos(a2), sin(a2)) * (20.0 + 50.0 * k2), 3.0, Color(0.8, 0.05, 0.1, 1.0 - k2))
			"dry":
				PaintFx.rect(self, Rect2(-w * 0.5, top * 0.5, w, -top * 0.5), Color(0.5, 0.35, 0.2, 0.4), false, 2.0)
	# Words sit above the damage numbers (which rise from -h - 26 for ~42 px).
	# A beaten boss kneeling for its finisher shows no gift words: «ЗАРЯД 1/3»
	# over a beaten boss reads as a mechanic of the fight (playtest 2026-12-01).
	if dead:
		return
	var y0 := minf(-h - 78.0, label_y("words") - 4.0)
	for wd: Dictionary in status.words:
		var col := Color(god_colour(String(wd.god)), clampf(float(wd.t) * 3.0, 0.0, 1.0))
		draw_string_outline(font, Vector2(-110, y0), Loc.t(String(wd.text)), HORIZONTAL_ALIGNMENT_CENTER, 220, UiFont.px(22), 5, Color(0, 0, 0, col.a))
		draw_string(font, Vector2(-110, y0), Loc.t(String(wd.text)), HORIZONTAL_ALIGNMENT_CENTER, 220, UiFont.px(22), col)
		y0 -= 24.0

## Looks of the gods-expansion statuses (§3.3-3.10): wet drops, Mokosh's
## spindle mark, a blind halo over the eyes, Khors's ring, Yarilo's sparks,
## gloom smoke, Semargl's prey flame, Svyatovit's four-point cross.
func _draw_new_status(c: Vector2, top: float) -> void:
	var st := status
	var rr := maxf(w, h)
	if st.wet > StatusSet.EPS:
		for i in 3:
			var x := -w * 0.3 + w * 0.3 * i
			var y := top * 0.6 + fmod(anim * 50.0 + i * 13.0, 26.0)
			PaintFx.circle(self, Vector2(x, y), 3.5, Color("#6fc8ff"))
	if st.thread > StatusSet.EPS:
		var mc := god_colour("mokosh")
		var p := Vector2(0, top - 18)
		PaintFx.circle(self, p, 7.0, Color(mc, 0.35))
		PaintFx.line(self, p + Vector2(0, -8), p + Vector2(0, 8), mc, 2.0)
		PaintFx.arc(self, p, 5.0, anim * 3.0, anim * 3.0 + PI * 1.3, 8, mc, 2.0)
	if st.blinded():
		var dc := god_colour("dazhbog")
		PaintFx.arc(self, Vector2(0, top * 0.82), w * 0.45, PI * 1.1, PI * 1.9, 14, Color(dc, 0.9), 4.0)
		for i in 5:
			var a := PI * 1.1 + i * PI * 0.2
			PaintFx.line(self, Vector2(0, top * 0.82) + Vector2(cos(a), sin(a)) * w * 0.5, Vector2(0, top * 0.82) + Vector2(cos(a), sin(a)) * (w * 0.5 + 8.0), Color(dc, 0.8), 2.0)
	elif st.blind_immune > StatusSet.EPS:
		PaintFx.arc(self, Vector2(0, top * 0.82), w * 0.45, PI * 1.1, PI * 1.9, 14, Color(0.6, 0.6, 0.6, 0.5), 2.0)
	if st.halo > StatusSet.EPS:
		var hc := god_colour("khors")
		PaintFx.arc(self, Vector2(0, top - 8), w * 0.38, 0.0, TAU, 20, hc, 3.0)
		PaintFx.arc(self, Vector2(0, top - 8), w * 0.38 + 5.0, anim * 4.0, anim * 4.0 + 1.0, 6, Color(1, 1, 1, 0.8), 2.0)
	if st.yar > StatusSet.EPS:
		var yc := god_colour("yarilo")
		for i in 4:
			var a := anim * 5.0 + i * TAU / 4.0
			PaintFx.circle(self, c + Vector2(cos(a), sin(a)) * rr * 0.5, 3.0, yc)
	if st.gloom > StatusSet.EPS:
		for i in 5:
			var a := anim * 1.3 + i * TAU / 5.0
			PaintFx.circle(self, c + Vector2(cos(a) * w * 0.4, sin(a) * h * 0.3 - h * 0.1), 9.0, Color(0.06, 0.05, 0.1, 0.45))
	if st.prey > StatusSet.EPS:
		var pc := god_colour("semargl")
		var q := Vector2(w * 0.35, top - 6)
		PaintFx.colored_polygon(self, PackedVector2Array([q + Vector2(-6, 6), q + Vector2(0, -12 - 3.0 * sin(anim * 12.0)), q + Vector2(6, 6)]), Color(pc, 0.9))
	if st.expose > StatusSet.EPS:
		var ec := god_colour("svyatovit")
		for i in 4:
			var a := i * TAU / 4.0 + anim
			PaintFx.circle(self, c + Vector2(cos(a), sin(a)) * rr * 0.62, 3.5, ec)

# ---------------- elite marks (enemies-and-elites §3.6) ----------------

## One tick of the mark. Returns true when the mark takes the whole tick (howl,
## blink fade): the kind's behaviour is skipped.
func _mark_tick(dt: float) -> bool:
	if mark2 != "" or Navi.level > 0:
		_aura_tick(dt)
	if _mark_tick_one(mark, dt):
		return true
	return mark2 != "" and _mark_tick_one(mark2, dt)

## Law 14 (Закон Сговора): every aura pulse s the elite hastes its allies within
## aura_r (aura_haste, cooldowns × aura_cd_mult) for a little over one pulse,
## the same haste as Лесавка's whistle; a longer haste already on stays.
func _aura_tick(dt: float) -> void:
	var a := NaviRunLaws.aura(Navi.level, Navi.table())
	if a.is_empty() or world == null or not is_inside_tree():
		return
	aura_t -= dt
	if aura_t > 0.0:
		return
	var pulse := float(a.pulse)
	aura_t = pulse
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e == self or e.dead or e.boss or e.prop or e.haste_t > pulse * 2.0:
			continue
		if ForestRules.in_aura(center(), e.center(), float(a.r)):
			e.give_haste(float(a.haste), float(a.cd_mult), pulse * 2.0)

## One mark's tick (see _mark_tick).
func _mark_tick_one(which: String, dt: float) -> bool:
	match which:
		"ward":
			ward_t += dt
			if ward < ward_max and ward_t >= Tune.f("shield_regrow"):
				ward = ward_max
		"fire":
			trail_t -= dt
			if trail_t <= 0.0 and absf(vel.x) > 10.0 and world:
				trail_t = Tune.f("fire_trail_every")
				var f := FireTrail.new()
				f.world = world
				f.dmg_mult = dmg_mult() / Tune.f("elite_dmg")
				f.position = Vector2(position.x, ground())
				world.add_child(f)
		"blink":
			if blink_fade > 0.0:
				blink_fade -= dt
				vel = Vector2.ZERO
				if blink_fade <= 0.0:
					var m := w / 2.0 + Tune.f("wall_margin")
					position.x = EliteMarks.blink_x(position.x, hero_pos().x, Tune.f("blink_dist"), m, room_w - m if room_w > 0.0 else 1.0e9)
					face = 1 if hero_pos().x > position.x else -1
				return true
			blink_t += dt
			if blink_t >= Tune.f("blink_cd"):
				blink_t = 0.0
				blink_fade = Tune.f("blink_fade")
				return true
		"call":
			if howl > 0.0:
				howl -= dt
				vel.x = 0.0
				if howl <= 0.0:
					_call_kin()
				return true
			var half := hp <= max_hp * 0.5
			if called < int(Tune.f("call_max")) and (not called_wake or (half and not called_half)):
				called_wake = true
				if half:
					called_half = true
				howl = Tune.f("call_howl")
				return true
	return false

## Зов: call_count ordinary enemies of the location's roster, at most call_max in all.
func _call_kin() -> void:
	if world == null:
		return
	var roster: Array = EnemyRoster.for_tier(tier, Tune.table("locations"), Tune.data).roster
	for i in mini(int(Tune.f("call_count")), int(Tune.f("call_max")) - called):
		var kind := String(roster[rng.randi_range(0, roster.size() - 1)])
		var e := EnemyRoster.make(kind)
		var y := ground()
		if bool(Tune.row("enemies", kind).get("flies", false)):
			var fy: Array = Tune.get_value("flyer_spawn_y")
			y = ground() - (Tune.f("ground_y") - float(fy[0]))
		world.spawn_enemy(e, Vector2(clampf(position.x + (i * 2 - 1) * 90.0, 60.0, maxf(60.0, room_w - 60.0)), y), pack, false, rng.randi())
		called += 1

## Взрыв: death_blast_dmg to the hero within death_blast_r; enemies are not hurt.
func _death_blast() -> void:
	var p := hero()
	if world:
		world.add_ring(center(), Tune.f("death_blast_r"))
		world.add_shake(Tune.f("shake_slam"))
	if p and not p.dead:
		var d := EliteMarks.blast_damage((p.position - Vector2(0, Player.H / 2.0)).distance_to(center()), Tune.data)
		if d > 0.0:
			hurt_hero(d / dmg_mult(), Hit.Kind.CONTACT)

## The mark shown three ways (§3.6): aura colour, the word over the enemy, the hp bar pattern.
func _draw_mark(font: Font) -> void:
	var inf := EliteMarks.info(mark, Tune.data)
	var c := Color(String(inf.colour))
	var a := 0.25 + 0.1 * sin(anim * 4.0)
	if blink_fade > 0.0:
		a *= 2.0
	PaintFx.circle(self, Vector2(0, -h / 2.0), maxf(w, h) * 0.85, Color(c, a * 0.6))
	PaintFx.arc(self, Vector2(0, -h / 2.0), maxf(w, h) * 0.85, 0.0, TAU, 40, Color(c, 0.8), 3.0)
	if mark2 != "":
		# Second mark (law 14): an outer ring in its colour.
		var c2 := Color(String(EliteMarks.info(mark2, Tune.data).colour))
		PaintFx.arc(self, Vector2(0, -h / 2.0), maxf(w, h) * 0.85 + 7.0, 0.0, TAU, 40, Color(c2, 0.9), 3.0)
	var au := NaviRunLaws.aura(Navi.level, Navi.table()) if Navi.level > 0 else {}
	if not au.is_empty() and not dead:
		# Haste aura (law 14): a thin dashed ring of aura_r in the mark colour.
		for i in 24:
			var a0 := i * TAU / 24.0 + anim * 0.4
			PaintFx.arc(self, Vector2(0, -h / 2.0), float(au.r), a0, a0 + TAU / 48.0, 4, Color(c, 0.6), 3.0)
	if has_mark("ward") and ward > 0.0:
		PaintFx.arc(self, Vector2(0, -h / 2.0), maxf(w, h) * 0.7, 0.0, TAU * ward / maxf(ward_max, 1.0), 40, Color(c, 0.95), 5.0)
	if has_mark("blast") and dead:
		PaintFx.circle(self, Vector2(0, -h / 2.0), Tune.f("death_blast_r") * mark_blast_t / maxf(Tune.f("death_blast_delay"), 0.01), Color(c, 0.25 if int(mark_blast_t * 12.0) % 2 == 0 else 0.45))
	var word := String(inf.name)
	if mark2 != "":
		word += " · " + String(EliteMarks.info(mark2, Tune.data).name)
	var wy := label_y("mark") - 4.0
	draw_string_outline(font, Vector2(-80, wy), Loc.t(word), HORIZONTAL_ALIGNMENT_CENTER, 160, UiFont.px(24), 6, Color(0, 0, 0, 0.85))
	draw_string(font, Vector2(-80, wy), Loc.t(word), HORIZONTAL_ALIGNMENT_CENTER, 160, UiFont.px(24), c)
	# The painted bar, longer, always shown for elites, with slanted strokes
	# in the mark colour over the lit part.
	if not shows_world_bar():
		return
	var fill := draw_hp_bar(Tune.f("hp_bar_w_elite"), -h - 21.0)
	var lit := fill.size.x * hp_frac()
	var step := 9.0
	var x := fill.position.x + 4.0
	while x + 4.0 < fill.position.x + lit:
		PaintFx.line(self, Vector2(x, fill.end.y), Vector2(x + 4.0, fill.position.y), Color(c, 0.75), 1.6)
		x += step

# ---------------- Витки Нави habits (design/gdd/navi-turns.md §3.3) ----------------
# Generic part of the виток habits of the existing kinds: feint flashes, dodge,
# last rage, death echo, the hold of a queued chain / pair member and their
# telegraphs. Pure maths in NaviHabits; numbers in navi.json "behaviours".
# Every branch is gated by navi_on(): at виток 0 nothing here runs or draws.

## Seconds left of the habit flash on the weapon (feint: flash 1 and 2).
var navi_flash: float = 0.0
## Wind t left at each coming feint flash (empty = no feint in this wind-up).
var _feint_marks: Array = []
var _feint_cd: float = 0.0
## The wind-up running now is a feint (balance pass 4: its real blow, parried,
## stuns longer); set by navi_wind() on every wind-up.
var navi_feinted: bool = false
## Seconds of the opening left after a dodge hop (balance pass 4, open_time).
var navi_open: float = 0.0
## Seconds a queued chain / pair member holds still before `_navi_then` runs.
var navi_wait: float = 0.0
var _navi_then: Callable
## Dodge: head-up reaction s left (>= 0 while it shows), hop s left.
var dodge_react: float = -1.0
var dodge_hop: float = 0.0
var _dodge_dir: int = 1
var _dodge_cd: float = 0.0
## Last rage (law 13): on, roar s left, largest own group seen alive.
var raging_last: bool = false
var rage_roar: float = 0.0
var _rage_peak: int = 0
var _rage_p: Dictionary = {}
## Death echo (law 8): s of the death glow left before the echo (< 0 = none).
var echo_t: float = -1.0
## The last NaviBog this enemy left (tests and checks read it).
var navi_left: Node2D

## True when habit `id` is on for this enemy now (never for bosses). At
## виток 0 always false.
func navi_on(id: String) -> bool:
	return Navi.level > 0 and not boss and Navi.has(kind_id, id)

func _navi_hook() -> void:
	if Navi.level <= 0 or boss or prop:
		return
	if _navi_sign == null:
		_navi_sign_make()
	if navi_on("dodge") and not Events.hero_acted.is_connected(_navi_hero_acted):
		Events.hero_acted.connect(_navi_hero_acted)
	if navi_on("last_rage") and not Events.enemy_killed.is_connected(_navi_kin_killed):
		_rage_p = Navi.behaviour("last_rage")
		Events.enemy_killed.connect(_navi_kin_killed)
		_navi_count.call_deferred()

## Wind-up time for an attack about to wind up `wind` s: a feint (law 1) when
## the habit is on and rolls; else `wind` unchanged. Kinds call it on entering
## their wind-up state.
func navi_wind(wind: float) -> float:
	navi_feinted = false
	if not navi_on("feint"):
		return wind
	var p := Navi.behaviour("feint")
	if not NaviHabits.feint_rolls(rng.randf(), float(p.chance), _feint_cd):
		return wind
	navi_feinted = true
	var plan := NaviHabits.feint_plan(wind, p)
	_feint_marks = (plan.flash_at as Array).duplicate()
	_feint_cd = float(p.cd) + float(plan.total)
	return float(plan.total)

## True when this shot leads the hero (law 4: `mix` of the shots); false when
## the habit is off. Roll once per aimed shot.
func navi_lead_roll() -> bool:
	return navi_on("lead_aim") and rng.randf() < float(Navi.behaviour("lead_aim").mix)

## F6: point `p` led by the hero's velocity when `lead` (navi_lead_roll()).
func navi_aim(p: Vector2, lead: bool) -> Vector2:
	var hr := hero()
	if not lead or hr == null:
		return p
	var b := Navi.behaviour("lead_aim")
	return NaviHabits.lead_point(p, hr.velocity, float(b.lead), float(b.lead_max_px), true)

## Holds this enemy still `delay` s, then runs `then` (a chain / pair member
## winding up after its leader). No delay runs it at once.
func navi_queue(delay: float, then: Callable) -> void:
	if delay <= 0.0:
		then.call()
		return
	navi_wait = delay
	_navi_then = then
	vel.x = 0.0

## Habit states that replace _behave this tick (hold, roar, dodge). True = busy.
## Hook before the stun check and _behave() each awake tick: true = this tick
## is taken (no stun decay, no _behave). Default: nothing. LairBoss uses it for
## the close-range stomp, which a stagger does not stop.
func _pre_behave(_dt: float) -> bool:
	return false

func _navi_busy(dt: float) -> bool:
	if navi_wait > 0.0:
		navi_wait -= dt
		vel.x = 0.0
		if navi_wait <= 0.0 and _navi_then.is_valid():
			var f := _navi_then
			_navi_then = Callable()
			f.call()
		return true
	if rage_roar > 0.0:
		rage_roar -= dt
		vel.x = 0.0
		return true
	if dodge_react >= 0.0:
		dodge_react -= dt
		vel.x = 0.0
		if dodge_react < 0.0:
			var b := Navi.behaviour("dodge")
			dodge_hop = float(b.hop_time)
			vel.y = -float(b.hop_up)
		return true
	if dodge_hop > 0.0:
		var b := Navi.behaviour("dodge")
		dodge_hop -= dt
		vel.x = _dodge_dir * float(b.hop_dx) / maxf(float(b.hop_time), 0.01)
		if dodge_hop <= 0.0:
			vel.x = 0.0
			# Law 10 reward: it lands open for open_time s.
			navi_open = float(b.get("open_time", 0.0))
		return true
	return false

## Per-tick habit clocks: feint flashes, cooldowns, the rage's faster cooldown.
func _navi_tick(dt: float) -> void:
	if Navi.level <= 0:
		return
	navi_flash = maxf(0.0, navi_flash - dt)
	navi_open = maxf(0.0, navi_open - dt)
	_feint_cd -= dt
	_dodge_cd -= dt
	if not _feint_marks.is_empty():
		if not is_winding() or stun > 0.0:
			_feint_marks.clear()
		elif t <= float(_feint_marks[0]):
			_feint_marks.pop_front()
			navi_flash = float(Navi.behaviour("feint").flash_time)
	if raging_last and rage_roar <= 0.0:
		cd -= dt * (1.0 / maxf(float(_rage_p.cd_mult), 0.01) - 1.0)

## Speed multiplier of the habits (the last rage after its roar).
func _navi_speed() -> float:
	return float(_rage_p.speed_mult) if raging_last and rage_roar <= 0.0 else 1.0

## Floor span this enemy may stand on (lo, hi of its centre x).
func _navi_floor() -> Vector2:
	if span.y > span.x:
		return Vector2(span.x + w / 2.0, span.y - w / 2.0)
	if room_w > 0.0:
		var m := w / 2.0 + Tune.f("wall_margin")
		return Vector2(m, room_w - m)
	return Vector2(-INF, INF)

## Law 10: a hero swing at it may be answered by a hop back (after `react` s
## with the head up), never in a wind-up or attack, never into a wall.
func _navi_hero_acted(action: StringName, _power: float) -> void:
	if action != &"swing" or dead or asleep or stun > 0.0 or dodge_react >= 0.0 or dodge_hop > 0.0 or navi_wait > 0.0 or rage_roar > 0.0:
		return
	var p := hero()
	if p == null or absf(p.position.y - position.y) > h:
		return
	var b := Navi.behaviour("dodge")
	var busy := is_winding() or not (st in PASSIVE_TOUCH)
	if not NaviHabits.dodge_wants(position.x, p.position.x, p.face, float(b.reach) + w / 2.0, busy and bool(b.no_while_winding), _dodge_cd, rng.randf(), float(b.chance)):
		return
	var dir := 1 if position.x >= p.position.x else -1
	var fl := _navi_floor()
	if bool(b.no_when_cornered) and not NaviHabits.dodge_room(position.x, dir, float(b.hop_dx), fl.x, fl.y):
		return
	_dodge_dir = dir
	face = -dir
	dodge_react = float(b.react)
	_dodge_cd = float(b.cd)

## Live enemies of this one's group (its pack, or the room without packs),
## counting itself; bosses and props are not counted.
func _kin_alive() -> int:
	if not is_inside_tree():
		return 0 if dead else 1
	var n := 0
	for o in get_tree().get_nodes_in_group("enemies"):
		var e := o as Enemy
		if e and not e.dead and not e.boss and not e.prop and (pack < 0 or e.pack == pack):
			n += 1
	return n

func _navi_count() -> void:
	_rage_peak = maxi(_rage_peak, _kin_alive())

func _navi_kin_killed(other: Node2D, _hit: RefCounted) -> void:
	if dead or raging_last or other == self or not is_inside_tree():
		return
	var alive := _kin_alive()
	_rage_peak = maxi(_rage_peak, alive + 1)
	if NaviHabits.rage_due(alive, _rage_peak, int(_rage_p.min_room_enemies)):
		start_rage()

## Law 13: the last of its group roars `roar` s (red eyes, rings), then winds
## up ×wind_mult (never under min_windup), cools down ×cd_mult, moves ×speed_mult.
func start_rage() -> void:
	if raging_last:
		return
	if _rage_p.is_empty():
		_rage_p = Navi.behaviour("last_rage")
	raging_last = true
	rage_roar = float(_rage_p.roar)
	vel.x = 0.0
	var dtab := Difficulty.table()
	var out := stats.duplicate(true)
	for k: String in out:
		if Difficulty.is_windup_key(k, dtab) and (out[k] is float or out[k] is int):
			out[k] = NaviHabits.floored_wind(float(out[k]), float(_rage_p.wind_mult), float(_rage_p.min_windup))
	out["eye"] = String(_rage_p.eye)
	stats = out
	alert = rage_roar
	alert_colour = Color(String(_rage_p.eye))
	if is_inside_tree():
		_mark().say(String(_rage_p.word), rage_roar)
		Audio.play_at(&"wolf_growl", position)

## Law 8: a death not by a finisher (Надлом) starts the glow; the echo itself
## comes `warn` s later (_death_echo of the kind).
func _navi_on_death(hit: Hit) -> void:
	if not navi_on("death_echo"):
		return
	var b := Navi.behaviour("death_echo")
	if bool(b.not_on_finisher) and (hit.finisher or (_brk != null and _brk.broken())):
		return
	echo_t = float(b.warn)

## Death glow clock; true while the body still glows (the dissolve waits).
func _navi_echo_tick(dt: float) -> bool:
	if echo_t < 0.0:
		return false
	remove_from_group("enemies")
	echo_t -= dt
	if echo_t > 0.0:
		return true
	echo_t = -1.0
	_death_echo()
	return false

## The kind's death echo (bog / ice wave / last throw). Default: none.
func _death_echo() -> void:
	pass

## Leaves a bog puddle at the feet (death echo of the swamp kinds).
func navi_bog() -> NaviBog:
	var b := Navi.behaviour("death_echo")
	var bog := NaviBog.new()
	bog.position = Vector2(position.x, ground())
	bog.half = float(b.puddle_w) / 2.0
	bog.life = float(b.puddle_time)
	bog.slow = float(b.puddle_slow)
	bog.ring = Color(String(Tune.row("enemies", "vodyanitsa").get("ring", b.glow)))
	bog.mud = Color(String(b.bog))
	bog.world = world
	bog.target = target
	if world:
		world.add_child(bog)
	navi_left = bog
	return bog

## Telegraphs of the habits on `ci` (the NaviSign child, drawn above a drawn
## skin; local space). Nothing at виток 0.
func _draw_navi(ci: CanvasItem) -> void:
	if Navi.level <= 0:
		return
	var ink := Color(0.05, 0.0, 0.0, 0.9)
	if navi_flash > 0.0:
		# Feint: the weapon flashes (twice per feint).
		var p := Navi.behaviour("feint")
		var k := navi_flash / maxf(float(p.flash_time), 0.01)
		var at := Vector2(face * w * 0.45, -h * 1.05)
		var fc := Color(String(p.flash))
		_navi_glow(ci, at, 46.0 * k + 14.0, fc, 1.0)
		for i in 4:
			var d := Vector2.from_angle(PI / 4.0 + i * PI / 2.0) * (30.0 * k + 10.0)
			PaintFx.line(ci, at - d, at + d, ink, 6.0)
			PaintFx.line(ci, at - d, at + d, fc, 3.0)
	if dodge_react >= 0.0 or dodge_hop > 0.0:
		# Dodge: the head goes up — two chevrons over it.
		var sc := Color(String(Navi.behaviour("dodge").sign))
		for i in 2:
			var y := -h - 12.0 - i * 10.0
			var pts := PackedVector2Array([Vector2(-9, y + 7), Vector2(0, y), Vector2(9, y + 7)])
			PaintFx.polyline(ci, pts, ink, 6.0)
			PaintFx.polyline(ci, pts, sc, 3.0)
	if navi_open > 0.0:
		# Dodge reward: open after the hop — a white ring at its feet.
		var oc := Color(String(Navi.behaviour("dodge").sign))
		PaintFx.arc(ci, Vector2(0, -2), w * 0.8, PI, TAU, 20, ink, 6.0)
		PaintFx.arc(ci, Vector2(0, -2), w * 0.8, PI, TAU, 20, oc, 3.0)
	if navi_wait > 0.0:
		# A queued chain / pair member: a gold ring at its feet.
		PaintFx.arc(ci, Vector2(0, -2), w * 0.7, PI, TAU, 20, ink, 5.0)
		PaintFx.arc(ci, Vector2(0, -2), w * 0.7, PI, TAU, 20, Color(String(Navi.behaviour("chain_leap").sign)), 2.5)
	if raging_last:
		var rc := Color(String(_rage_p.eye))
		var eyes: Array[Vector2] = eye_pts.duplicate()
		if eyes.is_empty():
			eyes = [Vector2(face * w * 0.1, -h * 0.85), Vector2(face * w * 0.28, -h * 0.85)]
		if not _rage_eyes_shown():
			eyes.clear()
		for e: Vector2 in eyes:
			PaintFx.circle(ci, e, maxf(eye_size, 2.5) * 2.6, Color(rc, 0.35))
			PaintFx.circle(ci, e, maxf(eye_size, 2.5) * 1.3, rc)
		if rage_roar > 0.0:
			var k := 1.0 - rage_roar / maxf(float(_rage_p.roar), 0.01)
			for i in 2:
				var kk := fmod(k + i * 0.5, 1.0)
				PaintFx.arc(ci, Vector2(0, -h * 0.6), maxf(w, h) * (0.5 + kk), 0.0, TAU, 32, Color(rc, 0.9 * (1.0 - kk)), 4.0)
	_draw_navi_late(ci, ink)
	if echo_t >= 0.0:
		# Death echo: the body glows before the revenge.
		var gc := Color(String(Navi.behaviour("death_echo").glow))
		var pulse := 0.6 + 0.4 * sin(anim * 24.0)
		_navi_glow(ci, Vector2(0, -h / 2.0), maxf(w, h) * 0.9, gc, pulse)
		var r := Rect2(-w / 2.0 - 4.0, -h - 4.0, w + 8.0, h + 6.0)
		PaintFx.rect(ci, r, ink, false, 5.0)
		PaintFx.rect(ci, r, Color(gc, pulse), false, 3.0)

func _navi_glow(ci: CanvasItem, at: Vector2, radius: float, c: Color, alpha: float) -> void:
	for i in 6:
		PaintFx.circle(ci, at, radius * (1.0 - float(i) / 6.0), Color(c, alpha * 0.18))

## The node the habit signs are drawn on (above the body and a drawn skin).
var _navi_sign: Node2D

func _navi_sign_make() -> void:
	_navi_sign = Node2D.new()
	_navi_sign.name = "NaviSign"
	_navi_sign.z_index = 1
	_navi_sign.draw.connect(func() -> void: _draw_navi(_navi_sign))
	add_child(_navi_sign)

# ---------------- Витки Нави late laws (navi-turns.md laws 13 and 20) ----------------
# Law 13 «Восстание» (rise_again): a listed kind killed not by a finisher lies
# glowing down_time s (alive for the room); any blow on the body finishes it,
# else it rises once with rise_hp of its hp over rise_wind s.
# Law 20 «Засада» (ambush): NaviRun lays up to per_room enemies under the floor
# (ambush_hide); two eye glints show the spot; they rise when the hero comes
# within trigger_r, after max_hide s, or when hit (rise_warn s, then the first
# attack no sooner than first_attack_delay). Rules in NaviLateLaws. Off at виток 0.

## Law 13: seconds the body still lies glowing (< 0 = not lying).
var navi_down: float = -1.0
## Law 13: seconds of the getting up left (0 = none); the rise is used once.
var navi_rise: float = 0.0
var navi_rise_used: bool = false
## Law 20: true while it waits under the floor; seconds hidden; s of the emerging left.
var navi_hidden: bool = false
var navi_hide_t: float = 0.0
var navi_emerge: float = 0.0
## Children hidden with the body while it waits under the floor.
var _hid_kids: Array[CanvasItem] = []

## Law 13: lays the body down instead of dying when the habit is on, unused,
## and the blow was no finisher (Надлом or the combo finisher). True = lying.
func _navi_lay_down(hit: Hit) -> bool:
	if navi_rise_used or not navi_on("rise_again"):
		return false
	var p := Navi.behaviour("rise_again")
	if not NaviLateLaws.rise_due(true, navi_rise_used, hit.finisher or (_brk != null and _brk.broken()), p):
		return false
	navi_rise_used = true
	hp = 0.0
	navi_down = float(p.get("down_time", 2.0))
	stun = 0.0
	vel.x = 0.0
	kb = 0.0
	alert = 0.0
	return true

## Law 20: puts this enemy under the floor (NaviRun calls it at room start).
func ambush_hide() -> void:
	if dead or navi_hidden:
		return
	navi_hidden = true
	navi_hide_t = 0.0
	self_modulate.a = 0.0
	_hid_kids.clear()
	for c in get_children():
		var ci := c as CanvasItem
		if ci and ci != _navi_sign and ci.visible:
			ci.visible = false
			_hid_kids.append(ci)
	if _navi_sign == null:
		_navi_sign_make()

## Law 20: starts the rise from under the floor (the hero came near, the time
## ran out, or a blow woke it).
func ambush_rise() -> void:
	if not navi_hidden:
		return
	navi_hidden = false
	navi_emerge = float(Navi.behaviour("ambush").get("rise_warn", 0.5))
	self_modulate.a = 1.0
	for ci in _hid_kids:
		if is_instance_valid(ci):
			ci.visible = true
	_hid_kids.clear()
	scale = Vector2(1.0, 0.1)
	asleep = false
	_wake_my_pack()
	if is_inside_tree():
		Audio.play_at(&"wolf_growl", position)

## The room key of point `p` (the level room, else 0).
func _navi_room_of(p: Vector2) -> int:
	if world and world.level_room:
		return world.level_room.room_at(p - Vector2(0, 20))
	return 0

## One tick of the late-law states (hidden, emerging, lying, getting up).
## True = this tick is spent on them (no behaviour, no touch).
func _navi_late_tick(dt: float) -> bool:
	if navi_hidden:
		vel = Vector2.ZERO
		kb = 0.0
		for c in get_children():
			var ci := c as CanvasItem
			if ci and ci != _navi_sign and ci.visible:
				ci.visible = false  # a skin added after the hiding (ArtSlice) hides too
				_hid_kids.append(ci)
		var p := Navi.behaviour("ambush")
		var hr := hero()
		var dist := INF
		if hr:
			dist = hr.position.distance_to(position)
			if _navi_room_of(hr.position) == _navi_room_of(position):
				navi_hide_t += dt
		if NaviLateLaws.ambush_rises(dist, navi_hide_t, false, p):
			ambush_rise()
		return true
	if navi_emerge > 0.0:
		var p2 := Navi.behaviour("ambush")
		navi_emerge -= dt
		vel.x = 0.0
		var k := 1.0 - navi_emerge / maxf(float(p2.get("rise_warn", 0.5)), 0.01)
		scale = Vector2(1.0, clampf(0.1 + 0.9 * k, 0.1, 1.0))
		if navi_emerge <= 0.0:
			navi_emerge = 0.0
			scale = Vector2.ONE
			cd = maxf(cd, float(p2.get("first_attack_delay", 0.4)))
			t = maxf(t, float(p2.get("first_attack_delay", 0.4)))
		return true
	var r := Navi.behaviour("rise_again")
	var lie := -float(face) * PI * 0.5
	if navi_down >= 0.0:
		navi_down -= dt
		vel.x = 0.0
		kb = 0.0
		rotation = move_toward(rotation, lie, dt * TAU * 2.0)
		_move(dt)
		if navi_down < 0.0:
			navi_down = -1.0
			navi_rise = float(r.get("rise_wind", 0.5))
			hp = NaviLateLaws.rise_hp(max_hp, r, Legacy.add("rise_hp_cut"))  # − «Запасливый род»
			if is_inside_tree():
				Audio.play_at(&"wolf_growl", position)
		return true
	if navi_rise > 0.0:
		navi_rise -= dt
		vel.x = 0.0
		rotation = lie * clampf(navi_rise / maxf(float(r.get("rise_wind", 0.5)), 0.01), 0.0, 1.0)
		if navi_rise <= 0.0:
			navi_rise = 0.0
			rotation = 0.0
			cd = maxf(cd, float(r.get("rise_wind", 0.5)))
		return true
	return false

## Signs of the late laws on `ci` (NaviSign): the eye glints over a hidden one
## and its trembling earth; the green glow of a lying body.
func _draw_navi_late(ci: CanvasItem, ink: Color) -> void:
	if navi_hidden:
		var p := Navi.behaviour("ambush")
		var gc := Color(String(p.get("glint", "#ffd36a")))
		var tr := float(p.get("tremble", 3.0))
		# trembling clods of earth over it
		for i in 5:
			var x := (float(i) - 2.0) * w * 0.22 + sin(anim * 31.0 + i * 1.9) * tr
			var y := -4.0 - absf(sin(anim * 23.0 + i)) * tr
			PaintFx.circle(ci, Vector2(x, y), 7.0, ink)
			PaintFx.circle(ci, Vector2(x, y), 4.5, Color(0.36, 0.28, 0.2))
		PaintFx.line(ci, Vector2(-w * 0.55, -1.0), Vector2(w * 0.55, -1.0), ink, 5.0)
		# two eye glints, always visible
		var blink := 1.0 if fmod(anim, 2.6) > 0.15 else 0.2
		for s in [-1.0, 1.0]:
			var e := Vector2(s * w * 0.14, -12.0)
			_navi_glow(ci, e, 16.0, gc, 0.9 * blink)
			PaintFx.circle(ci, e, 5.0, ink)
			PaintFx.circle(ci, e, 3.2 * blink, gc)
	if navi_down >= 0.0:
		var rc := Color(String(Navi.behaviour("rise_again").get("glow", "#7dff6a")))
		var pulse := 0.55 + 0.45 * sin(anim * 14.0)
		_navi_glow(ci, Vector2(0, -h / 2.0), maxf(w, h) * 0.85, rc, pulse)
		var r := Rect2(-w / 2.0 - 4.0, -h - 4.0, w + 8.0, h + 6.0)
		PaintFx.rect(ci, r, Color(rc, 0.18 * pulse), true)
		PaintFx.rect(ci, r, ink, false, 5.0)
		PaintFx.rect(ci, r, Color(rc, pulse), false, 3.0)
		# souls rising off the body, straight up in the world (the node lies rotated)
		var c := Vector2(0, -h / 2.0)
		ci.draw_set_transform(c, -rotation, Vector2.ONE)
		var left := clampf(navi_down / maxf(float(Navi.behaviour("rise_again").get("down_time", 2.0)), 0.01), 0.0, 1.0)
		for i in 5:
			var ph := fmod(anim * 0.9 + i * 0.2, 1.0)
			var at := Vector2((float(i) - 2.0) * h * 0.18 + sin(anim * 4.0 + i) * 5.0, -ph * h * 1.1)
			PaintFx.circle(ci, at, 7.0 * (1.0 - ph) + 2.0, Color(ink, 0.7 * (1.0 - ph)))
			PaintFx.circle(ci, at, 5.0 * (1.0 - ph) + 1.0, Color(rc, 0.9 * (1.0 - ph)))
		# the window to finish it: a shrinking ring over the body
		PaintFx.arc(ci, Vector2(0, -h * 0.45), 18.0, -PI / 2.0, -PI / 2.0 + TAU * left, 24, ink, 7.0)
		PaintFx.arc(ci, Vector2(0, -h * 0.45), 18.0, -PI / 2.0, -PI / 2.0 + TAU * left, 24, rc, 3.5)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for part in orphan_parts:
			if is_instance_valid(part) and not part.is_inside_tree():
				part.free()
		orphan_parts.clear()


# ---------------- platform chase (design/gdd/enemy-platform-chase.md) ----------------

## The platform chase of this walker; null until the first awake tick in a
## level (and for enemies outside a level: arenas, tests without a world).
var hop: PlatformHop

## True for a hop mode in which this enemy may leave its floor.
func hop_mode() -> String:
	if hop == null:
		return ""
	return hop.mode

## One tick of the platform chase. True = the hop runs the body this tick and
## the kind's own _behave is skipped (walk to the edge, crouch, fly, land).
func _hop_tick(dt: float) -> bool:
	if world == null or world.level_room == null or span.y <= span.x or flies:
		return false
	var c := hop_cfg()
	if hop == null:
		hop = PlatformHop.new()
		hop.mode = _hop_mode_of(c)
	if hop.mode == "none":
		return false
	hop.cd -= dt
	if hop.busy():
		_hop_run(dt, c)
		return true
	return _hop_start(dt, c)

## The chase numbers of this enemy: enemy_chase.json (MiniBoss: merged with its "boss" block).
func hop_cfg() -> Dictionary:
	return PlatformHop.cfg()

## The hop mode of this enemy (PlatformHop.mode_of: bosses and flyers stay put;
## MiniBoss overrides it with the "boss" block).
func _hop_mode_of(c: Dictionary) -> String:
	return PlatformHop.mode_of(kind_id, EnemyRoster.base_of(kind_id, Tune.table("enemies")), stats, flies, boss, weight, c)

## Extra gate of a kind before a hop may start (MiniBoss: no hazards out, intro over).
func _hop_ok() -> bool:
	return true

## Decides whether to start a hop now (the hero awake-near on another floor,
## the body calm, cooldown over). True when one started.
func _hop_start(dt: float, c: Dictionary) -> bool:
	var p := hero()
	if p == null or p.dead or status.rooted() or is_winding() or not (st in (c.get("calm_states", []) as Array)) or not _hop_ok():
		hop.away_t = 0.0
		return false
	var hp := p.position
	var d := hp - position
	if absf(d.x) > float(c.get("range_x", 640.0)) or absf(d.y) > float(c.get("range_y", 420.0)):
		hop.away_t = 0.0
		return false
	var lr := world.level_room
	if _hero_on_my_floor():
		hop.away_t = 0.0
		return false
	hop.away_t += dt
	if hop.away_t < float(c.get("hero_settle_s", 0.25)) or hop.cd > 0.0:
		return false
	if hop.mode == "ranged" and d.length() < float(c.get("ranged_engage", 420.0)):
		return false
	hop.cd = 0.4  # re-pick throttle when no floor is better
	var sp := {"x0": span.x, "x1": span.y, "y": floor_y}
	var r := PlatformHop.pick(lr, position, sp, w / 2.0, h, hp, hop.mode, c)
	if r.is_empty():
		return false
	hop.kind = String(r.kind)
	hop.takeoff = r.takeoff
	hop.land = r.land
	hop.apex = float(r.lift)
	hop.phase = "edge"
	hop.t = 0.0
	return true

## True when the hero stands on this walker's own floor span (or there is no hero).
func _hero_on_my_floor() -> bool:
	var p := hero()
	if p == null or world == null or world.level_room == null:
		return true
	var hsp := world.level_room.span_at(p.position)
	return absf(float(hsp.y) - floor_y) < 1.0 and absf(float(hsp.x0) - span.x) < 1.0

## Runs the started hop: edge -> tell -> air -> land.
func _hop_run(dt: float, c: Dictionary) -> void:
	hop.t += dt
	var heavy := hop.mode == "drop"
	match hop.phase:
		"edge":
			var dx := hop.takeoff.x - position.x
			if absf(dx) <= 4.0:
				position.x = hop.takeoff.x
				vel.x = 0.0
				hop.phase = "tell"
				hop.t = 0.0
				face = 1 if hop.land.x >= position.x else -1
			elif hop.t > float(c.get("edge_walk_max_s", 2.5)) or _hero_on_my_floor():
				_hop_drop()
			else:
				face = 1 if dx > 0.0 else -1
				var sp := stat("speed") if stats.has("speed") and float(stats.speed) > 0.0 else float(c.get("edge_walk_speed", 110.0))
				vel.x = face * minf(sp, absf(dx) / maxf(dt, 0.001))
		"tell":
			vel.x = 0.0
			if hop.t >= PlatformHop.tell_time(c, heavy):
				hop.phase = "air"
				hop.t = 0.0
				hop.takeoff = position
				hop.air_s = PlatformHop.air_time(position.distance_to(hop.land) + hop.apex, c)
				kb = 0.0
				vel = Vector2.ZERO
		"air":
			var k := clampf(hop.t / maxf(hop.air_s, 0.01), 0.0, 1.0)
			position = PlatformHop.arc_point(hop.takeoff, hop.land, hop.apex, k)
			if k >= 1.0:
				_hop_landed()
		"land":
			vel.x = 0.0
			if hop.t >= float(c.get("land_s", 0.16)):
				hop.phase = ""
				hop.cd = float(c.get("cd_s", 1.1))
				hop.away_t = 0.0
	scale = hop.squash(c)

## Takes the floor and span under the landing point (as LevelRoom.fit_enemy does).
func _hop_landed() -> void:
	position = hop.land
	vel = Vector2.ZERO
	var sp := world.level_room.span_at(position)
	floor_y = float(sp.y)
	position.y = floor_y
	span = Vector2(float(sp.x0), float(sp.x1))
	span_wall = Vector2i(1 if bool(sp.wall_l) else 0, 1 if bool(sp.wall_r) else 0)
	hop.phase = "land"
	hop.t = 0.0
	var shake := float(hop_cfg().get("land_shake", 0.0))
	if shake > 0.0:
		world.add_shake(shake)

## Drops a hop that has not left the ground yet (stun, a habit, a mark move).
func _hop_drop() -> void:
	if hop == null or not hop.busy() or hop.airborne():
		return
	hop.cancel()
	vel.x = 0.0
	scale = Vector2.ONE

## The read of a hop: a dust ring at the feet and two chevrons pointing where
## it goes (up for a jump, down for a drop), growing over the crouch.
func _draw_hop_tell() -> void:
	var c := hop_cfg()
	var k := hop.tell_k(c, hop.mode == "drop")
	var col := Color(alert_colour, 0.35 + 0.55 * k)
	var rx := w * (0.45 + 0.35 * k)
	var pts := PackedVector2Array()
	for i in 17:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * rx, sin(a) * rx * 0.22 - 2.0))
	PaintFx.polyline(self, pts, col, 2.0)
	var up := hop.kind != "drop"
	var dir := -1.0 if up else 1.0
	var base := Vector2((hop.land.x - position.x) * 0.12, -h - 14.0 if up else 10.0)
	for i in 2:
		var y := base.y + dir * (i * 9.0 + 6.0 * k)
		PaintFx.polyline(self, PackedVector2Array([Vector2(base.x - 8, y - dir * 6), Vector2(base.x, y), Vector2(base.x + 8, y - dir * 6)]), col, 3.0)
