## A challenge chest (design/gdd/loot-and-chests.md §3.6, owner 2026-11-30).
## At most one a level; opened by holding E (hold_open_t), so it is never opened
## by chance. Two kinds (loot.json challenge):
## - "guard" («Сторожевой ларь»): the chains hold, an elite of the location
##   stands up beside it; the chest opens when the guard dies.
## - "trial" («Ларец Мары»): kill N enemies with no hp lost. Any hp lost kills
##   the hero (Player.doom; a revive token still saves), on Сказка it
##   costs a share of max hp instead. The trial ends with the level (the chest
##   goes with the world when the lair is entered).
## The loot (RunDirector.open_chest → _challenge_loot) comes at the lid pop as
## for any chest.
class_name ChallengeChest
extends Chest

const GUARD: String = "guard"
const TRIAL: String = "trial"
const CHAIN_TEX: String = "res://assets/art/props/challenge_chain.webp"
const LOCK_TEX: String = "res://assets/art/props/challenge_lock.webp"
const SICKLE_TEX: String = "res://assets/art/props/challenge_sickle.webp"
static var _texs: Dictionary = {}

## A painted piece of the chest at `path`, null when it is missing.
static func _tex(path: String) -> Texture2D:
	if not _texs.has(path):
		_texs[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _texs[path]

## "guard" or "trial".
var kind: String = GUARD
## "" (shut), "guarded", "running", "won", "failed".
var state: String = ""
## Trial: kills needed and made.
var need: int = 0
var kills: int = 0
## The guard enemy (guard kind).
var guard: Enemy
## Seconds E has been held by the chest.
var hold: float = 0.0
var _hp0: float = 0.0
var _say_t: float = 0.0
var _cfg: Dictionary = {}

## Which chest of `chests` (level.chests rows) is the challenge, and its kind:
## {i, kind}, i = -1 for none. Rolled from the level seed (no game stream used).
## Ordinary chests only: the arena / gauntlet ones (ChestPlacement), never a
## nook (the заклятый клад's place).
static func pick(chests: Array, rooms: Array, lseed: int, tier: int, navi: int, first_run: bool, cfg: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = lseed * 7 + 13
	var ch := float((cfg.get("chance_by_tier", {}) as Dictionary).get(str(clampi(tier, 1, 5)), 0.0))
	ch += minf(float(cfg.get("navi_chance_step", 0.0)) * navi, float(cfg.get("navi_chance_cap", 0.0)))
	if rng.randf() >= ch:
		return { "i": -1, "kind": "" }
	# §3.7: the arena / gauntlet chests (challenge_ok); levels made before the
	# placement rules fall back to any ordinary chest out of a nook or the entry.
	var pool: Array = []
	var any_ok := false
	for c: Dictionary in chests:
		any_ok = any_ok or bool(c.get("challenge_ok", false))
	for i in chests.size():
		var c: Dictionary = chests[i]
		if bool(c.get("rich", false)) or bool(c.get("vault", false)):
			continue
		if any_ok and not bool(c.get("challenge_ok", false)):
			continue
		var ri := int(c.get("room", -1))
		if ri >= 0 and ri < rooms.size() and String((rooms[ri] as Dictionary).get("kind", "")) in ["nook", "entry"]:
			continue
		pool.append(i)
	if pool.is_empty():
		return { "i": -1, "kind": "" }
	var kw: Dictionary = cfg.get("kind_w", { GUARD: 1 })
	var k := GUARD
	if not first_run:
		var tot := float(kw.get(GUARD, 0)) + float(kw.get(TRIAL, 0))
		k = TRIAL if tot > 0.0 and rng.randf() * tot >= float(kw.get(GUARD, 0)) else GUARD
	return { "i": int(pool[rng.randi_range(0, pool.size() - 1)]), "kind": k }

## Kills the trial needs at `tier` and виток `navi`.
static func trial_need(tier: int, navi: int, cfg: Dictionary) -> int:
	var n := int((cfg.get("trial_n_by_tier", {}) as Dictionary).get(str(clampi(tier, 1, 5)), 10))
	return n + mini(int(cfg.get("trial_n_navi_per2", 1)) * (navi / 2), int(cfg.get("trial_n_cap", 5)))

## The trial verdict when the hero's hp went from `hp0` to `hp`: true = failed.
## Shield soaks, parries, dodges and i-frames lose no hp, so they never fail it.
static func trial_broken(hp0: float, hp: float) -> bool:
	return hp < hp0 - 0.01

func look_key() -> String:
	return kind

func prompt_text() -> String:
	return "E — удерживать, открыть"

func _enter_tree() -> void:
	for p: String in [CHAIN_TEX, LOCK_TEX, SICKLE_TEX]:
		_tex(p)  # loaded here: first loaded inside _draw() a texture stays blank
	grade = ChestLoot.PLAIN  # no grade roll: the challenge is its own look
	super._enter_tree()
	_cfg = Tune.table("loot").get("challenge", {})

func _exit_tree() -> void:
	if Events.enemy_killed.is_connected(_on_kill):
		Events.enemy_killed.disconnect(_on_kill)
	if _line and is_instance_valid(_line) and world and _line.get_parent() == world.hud_layer:
		_line.visible = false

func _wants_open(dt: float) -> bool:
	if Input.is_action_pressed(&"interact"):
		hold += dt
	else:
		hold = 0.0
	return hold >= float(_cfg.get("hold_open_t", 0.8))

func _physics_process(dt: float) -> void:
	if not near:
		hold = 0.0
	_say_t = maxf(0.0, _say_t - dt)
	match state:
		"guarded":
			if guard == null or not is_instance_valid(guard) or guard.dead:
				state = "won"
				_unlock()
		"running":
			var p := world.player if world else null
			if p and is_instance_valid(p) and not p.dead:
				if trial_broken(_hp0, p.hp):
					_fail(p)
				_hp0 = p.hp
	super._physics_process(dt)
	_show_hud()

## Starts the challenge (the hold reached hold_open_t). The lid stays shut
## until the guard dies or the trial is won.
func open() -> void:
	if is_open:
		return
	if state == "won":
		super.open()
		return
	is_open = true
	_say_t = 4.0
	if Audio.has_sound(&"chest_rattle"):
		Audio.play_at(&"chest_rattle", global_position)
	if kind == GUARD:
		state = "guarded"
		_spawn_guard()
		if guard == null:
			state = "won"
			_unlock()
	else:
		state = "running"
		need = trial_need(world.director.run.tier if world and world.director and world.director.run else 1, Navi.level, _cfg)
		kills = 0
		var p := world.player if world else null
		_hp0 = p.hp if p else 0.0
		Events.enemy_killed.connect(_on_kill)
	if world:
		world.add_ring(position + Vector2(0, -30), 110.0)
		world.add_shake(0.18)

func _on_kill(e: Node2D, _hit: RefCounted) -> void:
	if state != "running" or e == null:
		return
	if e is Enemy and (e as Enemy).prop:
		return
	kills += 1
	if kills >= need:
		state = "won"
		Events.enemy_killed.disconnect(_on_kill)
		_unlock()

func _fail(p: Player) -> void:
	state = "failed"
	_say_t = 4.0
	if Events.enemy_killed.is_connected(_on_kill):
		Events.enemy_killed.disconnect(_on_kill)
	if world:
		world.add_flash(0.5)
	if Difficulty.current == "skazka":
		p.hp = maxf(1.0, p.hp - Legacy.max_hp() * float(_cfg.get("trial_fail_easy_hp", 0.5)))
	else:
		p.doom(Hit.make(Hit.Kind.STRIKE, 0.0, position.x, 0.0))

## The challenge is won: the lid opens (shake → pop → loot).
func _unlock() -> void:
	_say_t = 3.0
	is_open = false
	open()

func _spawn_guard() -> void:
	if world == null:
		return
	var kinds: Array[String] = []
	var table := Tune.table("enemies")
	var ros := EnemyRoster.for_tier(world.tier, Tune.table("locations"), Tune.data)
	for id: String in (ros.intro as Dictionary).keys():
		var row: Dictionary = table.get(id, {})
		if row.is_empty() or bool(row.get("flies", false)) or bool(row.get("prop", false)):
			continue
		kinds.append(id)
	if kinds.is_empty():
		return
	kinds.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(position.x) * 31 + int(position.y) * 7 + 5
	var id := kinds[rng.randi_range(0, kinds.size() - 1)]
	var e := EnemyRoster.make(id)
	if e == null:
		return
	e.mark = EliteMarks.pick(rng, id, Tune.data)
	e.mark2 = NaviRunLaws.second_mark(rng, id, e.mark, Navi.level, Navi.table(), Tune.data)
	var dx := float(_cfg.get("guard_dx", 150))
	var p := world.player
	var side := 1.0 if p == null or p.position.x < position.x else -1.0
	var at := position + Vector2(side * dx, -10.0)
	if world.level_room:
		at.y = world.level_room.floor_below(Vector2(at.x, position.y - 60.0)) - 10.0
	guard = world.spawn_enemy(e, at, 9100, false, rng.randi())
	world.add_ring(at, 90.0)

## The challenge line on the HUD (top centre): the rule before, the count during.
func _hud_text() -> String:
	match state:
		"":
			if not near:
				return ""
			return Loc.t("Сторожевой ларь: открой — встанет страж") if kind == GUARD \
				else Loc.t("Ларец Мары: убей %d врагов, не потеряв здоровья. Ранят — смерть") % trial_need(world.director.run.tier if world and world.director and world.director.run else 1, Navi.level, _cfg)
		"guarded":
			return Loc.t("Сторожевой ларь: убей стража")
		"running":
			return Loc.t("Мара: %d / %d") % [kills, need]
		"won":
			return Loc.t("Испытание пройдено") if _say_t > 0.0 else ""
		"failed":
			return Loc.t("Мара взяла своё") if _say_t > 0.0 else ""
	return ""

## Priority of this chest's HUD line: a challenge in progress beats a passing
## message, which beats the rule shown by a shut chest.
func _hud_prio() -> int:
	return 2 if state in ["guarded", "running"] else (1 if state in ["won", "failed"] else 0)

## One HUD line shared by all challenge chests (top centre, under the timer):
## each frame the chest of the highest priority writes it.
static var _line: Label
static var _line_frame: int = -1
static var _line_prio: int = -1

func _show_hud() -> void:
	var t := _hud_text()
	var f := Engine.get_physics_frames()
	if _line == null or not is_instance_valid(_line):
		_line = null
		if world == null or world.hud_layer == null:
			return
		_line = Label.new()
		_line.name = "ChallengeLine"
		_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_line.position = Vector2(360, 112)
		_line.size = Vector2(1200, 40)
		UiFont.size_to(_line, 26)
		_line.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.03))
		_line.add_theme_constant_override(&"outline_size", 6)
		world.hud_layer.add_child(_line)
	if f != _line_frame:
		_line_frame = f
		_line_prio = -1
		_line.visible = false
	if t == "" or _hud_prio() < _line_prio:
		return
	_line_prio = _hud_prio()
	_line.visible = true
	_line.text = t
	_line.add_theme_color_override(&"font_color", Color(String(look().get("glow", "#ffffff"))))

func _draw() -> void:
	super._draw()
	var tex := art()
	var h := Tune.f("chest_art_h")
	var w := tex.get_width() * (h / tex.get_height()) if tex else 52.0
	var col := Color(String(look().get("glow", "#ffffff")))
	# Chains across the lid while it is shut (guard: until the guard dies).
	# texture audit 2026-12-08: painted chain links and a painted lock / sickle
	# (assets/art/props/challenge_*.webp); the drawn lines stay as the fallback.
	var chain := _tex(CHAIN_TEX)
	if state in ["", "guarded", "running"]:
		draw_set_transform(Vector2(0, sink(_fk, h)))  # on the sunk lid (frame_rect)
		var ink := Color(0.05, 0.04, 0.04, 0.95)
		for s in [-1.0, 1.0]:
			var a := Vector2(-w * 0.55, -h * (0.75 if s < 0 else 0.35))
			var b := Vector2(w * 0.55, -h * (0.35 if s < 0 else 0.75))
			if chain != null:
				var ln := a.distance_to(b)
				var ch := 16.0
				var cw := ch * chain.get_width() / float(chain.get_height())
				draw_set_transform(a + Vector2(0, sink(_fk, h)), (b - a).angle(), Vector2.ONE)
				var x := 0.0
				while x < ln:
					var seg := minf(cw, ln - x)
					draw_texture_rect_region(chain, Rect2(x, -ch * 0.5, seg, ch), Rect2(0, 0, chain.get_width() * seg / cw, chain.get_height()),
						Color(col.lightened(0.4), 1.0) if kind == TRIAL else Color.WHITE)
					x += cw
				draw_set_transform(Vector2(0, sink(_fk, h)))
			else:
				draw_line(a, b, ink, 6.0)
				draw_line(a, b, Color(col, 0.9) if kind == TRIAL else Color("#9a8a7a"), 3.0)
		draw_set_transform(Vector2.ZERO)
	# The mark over the lid: a skull lock (guard) or Мара's sickle (trial).
	var c := Vector2(0, -h - 26.0 + sin(_gt * 2.0) * 3.0)
	var mark := _tex(LOCK_TEX if kind == GUARD else SICKLE_TEX)
	if mark != null:
		var mh := 40.0
		var mw := mh * mark.get_width() / float(mark.get_height())
		draw_circle(c, 22.0, Color(col, 0.18))
		draw_texture_rect(mark, Rect2(c - Vector2(mw, mh) * 0.5, Vector2(mw, mh)), false)
	else:
		draw_circle(c, 15.0, Color(0.03, 0.03, 0.04, 0.85))
		if kind == GUARD:
			draw_circle(c + Vector2(0, -2), 8.0, col)
			draw_circle(c + Vector2(-3, -3), 2.2, Color(0.05, 0.04, 0.04))
			draw_circle(c + Vector2(3, -3), 2.2, Color(0.05, 0.04, 0.04))
			draw_rect(Rect2(c + Vector2(-4, 4), Vector2(8, 5)), col)
		else:
			draw_arc(c + Vector2(2, 0), 9.0, PI * 0.55, PI * 1.75, 16, col, 3.0)
			draw_line(c + Vector2(-3, 6), c + Vector2(4, 12), col, 2.5)
	# The hold ring: fills while E is held.
	if hold > 0.0 and not is_open:
		var k := clampf(hold / float(_cfg.get("hold_open_t", 0.8)), 0.0, 1.0)
		draw_arc(c, 19.0, -PI / 2.0, -PI / 2.0 + TAU * k, 32, Color(1, 1, 1, 0.95), 3.0)
