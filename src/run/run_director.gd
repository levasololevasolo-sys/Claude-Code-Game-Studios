## Plays one run on the World scene (GDD room-generation-and-doors §3.2, §3.7-3.9,
## §3.14, §3.16; economy-and-meta §3.2-3.3, §3.7; ADR-0003). Flow: start rune
## offer → combat rooms 1..rooms_per_loc (packs sleep, all dead → reward at the
## right edge → doors) → lair (stand-in boss, choice of 3 gods) → haven (heal,
## save, next location or base) → death / base → summary → the base «Застава»
## (src/base/base.gd, economy-and-meta §3.6) → its gate → new run.
## Owns no rules of its own: forks and pacing are DoorRules, state is RunState,
## files are the injected Game autoload. Phases: "fight" → "reward" → "busy"
## (a screen is open) → "doors"; "dead" → "summary" → "base".
class_name RunDirector
extends Node

## A room was built (stage "room"/"lair"/"haven", room number).
signal room_started(stage: String, k: int)
## The doors of the room are open.
signal doors_opened(doors: Array[Door])
## A choice screen opened (RuneOfferScreen, GodChoiceScreen, RunSummaryScreen).
signal screen_opened(screen: Control)
## One line of what happened (the run check logs these).
signal noted(text: String)

var world: World
## The Game autoload (meta, run, rng, save), injected by World.
var game: Node
var run: RunState
var build: RunBuild
var phase: String = "fight"
var orb: RewardOrb
var doors: Array[Door] = []
## Open screen, null when none.
var screen: Control
var _clear_t: float = 0.0
var _dead_t: float = 0.0
var _confirm_t: float = 0.0
var _toast: String = ""
var _toast_t: float = 0.0
var _unl: Dictionary = {}
## Tier whose Навий витязь has already stood in a room (one per location, §3.6):
## RunState.knight_tier (EP-02, r4 package 47), so it never outlives its run.
var knight_tier: int:
	get:
		return run.knight_tier if run else -1
	set(v):
		if run:
			run.knight_tier = v
## Хозяева мест (redesign-plan БС-1, design/gdd/mini-boss-rewards.md): the fork
## and trail of this location's dangerous door ((-1, -1) = none) and the
## mini-boss it leads to (null when not spawned or dead).
var mb_slot: Vector2i = Vector2i(-1, -1)
var miniboss: MiniBoss
## The base between runs (null during a run).
var base: Base
const BASE_SCENE: String = "res://scenes/base/base.tscn"

## Story scene playing (first win), null when none.
var scene: Node
## Called instead of finish("win") when the last built boss falls (checks hook it).
var win_hook: Callable
## Graph mode (GDD level-structure): the live level of this location, null in rooms mode.
var flow: LevelFlow
## First run: the start offer waiting for the first kills ("" = none).
var _late_offer: String = ""
var _tut_layer: CanvasLayer
## The LevelGen level of the current location (graph mode), {} otherwise.
var level: Dictionary = {}
## Level seed forced by a check (--level2-check); -1 = seed_level from the run.
static var level_seed_override: int = -1

func _ready() -> void:
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.player_hurt.connect(_on_hurt_ash)
	Events.player_hurt.connect(_on_hurt_light)
	Events.rune_taken.connect(_on_rune_taken)
	Events.story_beat.connect(_on_story_beat)

## Story events of a taken rune (StoryRules.note_rune: rune_first, duo_first).
func _on_rune_taken(id: String, slot: String, _replaced: String) -> void:
	if run == null or build == null:
		return
	StoryRules.note_rune(game.meta, run.story_ev, id, build.god_of(id), slot)
	var cost := int(build.price(id).get("embers", 0))
	if cost > 0:
		run.embers = maxi(0, run.embers - cost)

## The god voice over a rune offer (gods.md §0; StoryRules.god_line): first
## offer of the god = its first line, a union card = the partner god answers,
## else a random line not among the last god_line_recent.
func god_voice(scr: RuneOfferScreen) -> void:
	if scr == null or scr.god == "" or scr.mode != "take":
		return
	var union := ""
	for id in scr.ids:
		var gs: Array = build.row(id).get("gods", []) if build else []
		if String(build.slot_of(id)) == "duo" and gs.size() == 2:
			union = String(gs[1]) if String(gs[0]) == scr.god else String(gs[0])
			break
	var st: Dictionary = game.meta.story
	var ctx := { "seen": int((st.god_seen as Dictionary).get(scr.god, 0)), "union": union,
		"recent": st.god_recent, "roll": game.rng.stream("story").randf() if game.rng else randf() }
	var bank: Array = Tune.table("dialogue").get("god_lines", [])
	var l: Dictionary = {}
	if int(ctx.seen) > 0:  # Н-6: the family speaks (feuds, unions, refusals, Недоля)
		var fam := { "held": build.gods_taken() if build else [], "union": union, "curse": run != null and not run.curse.is_empty(),
			"refused": int((st.get("god_refused", {}) as Dictionary).get(scr.god, 0)), "said": st.said,
			"recent": st.god_recent, "roll": ctx.roll, "chance": Tune.f("god_family_chance") }
		l = StoryRules.family_line(bank, scr.god, fam)
		StoryRules.note_family_line(game.meta, l)
	if l.is_empty():
		l = StoryRules.god_line(bank, scr.god, ctx)
	StoryRules.note_god_line(game.meta, scr.god, l, int(Tune.f("god_line_recent")))
	if l.is_empty():
		return
	scr.voice_god = String(l.god)
	scr.voice_text = String(l.get("ru", ""))
	scr.queue_redraw()
	_note("god voice %s: %s" % [scr.voice_god, scr.voice_text])

## True when tier `t` is the last location with a built lair (the next row is a stub).
## The next row is the one the active route (RunRoute) plays at t + 1.
static func last_built(t: int) -> bool:
	var nxt: Dictionary = Tune.table("locations").get(RunRoute.key(t + 1), {})
	return t >= 5 or nxt.is_empty() or bool(nxt.get("stub", false))

## Starts: resumes a run saved at the haven (edge case 16), else a new run.
func begin() -> void:
	var saved: RunState = game.run
	if daily_seed > 0:
		new_run(daily_seed)  # GD-09 «Нить дня» from the main menu
		return
	if saved != null and saved.stage == "haven":
		run = saved
		RunRoute.bind(run)
		if run.daily > 0:
			_daily_mods()
		build = RunBuild.from_dict(run.build)
		_bind_build()
		world.arm = Weapon.from_dict(run.arm)
		world.sub_arm = Weapon.from_dict(run.sub)
		world.spare_arm = Weapon.from_dict(run.spare)
		if world.arm == null:
			_start_weapons()
		_note("resume run seed %d at haven of tier %d" % [run.run_seed, run.tier])
		enter_room()
	elif starts_at_base(OS.get_cmdline_user_args()):
		# A normal launch begins in the base «Застава»; its gate starts the run.
		game.run = null
		enter_base()
	else:
		new_run()

## True when a launch begins in the base, not straight in a run: every normal
## start. Scripted checks and the demo (and --run-now) keep starting a run. Pure (tested).
static func starts_at_base(args: PackedStringArray) -> bool:
	for a in args:
		if (a.contains("-check=") and not a.begins_with("--menu-check=")) or a.begins_with("--demo=") or a == "--run-now" or a.begins_with("--seed="):
			return false
	return true

## A new run on `run_seed` (-1 = --seed= or a fresh random seed).
func new_run(run_seed: int = -1) -> void:
	if run_seed < 0:
		run_seed = _next_seed if _next_seed >= 0 else randi() % 2147483647
		_next_seed = -1
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--seed=") and game.meta.runs == 0:
				run_seed = int(a.trim_prefix("--seed="))
	run = game.start_run(run_seed)
	RunRoute.bind(run)
	if daily_seed > 0:
		_daily_start()
	else:
		_road_pack_start()
	build = RunBuild.make()
	# Сова's amulet (economy §3.10 `lantern`) unless --amulet= picks one for a check.
	var amulet_arg := false
	for a in OS.get_cmdline_user_args():
		amulet_arg = amulet_arg or a.begins_with("--amulet=")
	if not amulet_arg and Tune.table("amulets").has(game.meta.lantern):
		world.amulet_id = game.meta.lantern
	run.amulet = world.amulet_id
	_bind_build()
	_start_weapons()
	run.stage = "room"
	run.room_k = 1
	run.tier = 1
	_note("new run seed %d, finished runs %d, gods open %s, door types %s" % [run.run_seed, game.meta.runs, _unl.gods, _unl.types])
	# The start offer is a god reward (gods-and-runes §3.3): pacing first, then room 1's reward.
	DoorRules.apply_pacing(run, "god", _doors_rng(), Tune.data)
	run.reward = DoorRules.first_room_reward(_doors_rng(), _ctx(), Tune.data)
	_set_unlocks()  # UX-2: the HUD reveal and the omen roll read it in the first room
	if RescueRules.enforce:
		RescueRules.settle(game.meta, RescueRules.table())  # a new save is marked before its first run ends
	enter_room()
	_maybe_tutorial()
	if (FateRules.open(game.meta.runs, FateRules.table()) or run.daily > 0) and (not _check_args() or "--fates" in OS.get_cmdline_user_args() or run.daily > 0):
		_deal_fates()  # С-7: the Доли come first, the start rune after the choice
		return
	_start_offer()

# ---------------- Нить дня (ТЗ GD-09, DailyRules) ----------------

## Day seed (YYYYMMDD) of the «Нить дня» run the next begin() / new_run()
## starts; 0 = an ordinary run. Spent by that run.
var daily_seed: int = 0

## Marks the fresh run as the day's run: the Родовое древо, Пепел and витки
## off, the hp without the tree's bonus.
func _daily_start() -> void:
	run.daily = daily_seed
	daily_seed = 0
	run.legacy = {}
	_daily_mods()
	if RoadPack.packed(game.meta) != "" or not (HeartTreba.state(game.meta).lit as Array).is_empty():
		_say("Узелок и требы ждут обычного забега")
	run.hp = Legacy.max_hp()
	run.max_hp = Legacy.max_hp()
	_note("daily run %d: seed %d, tree / ash / navi off" % [run.daily, run.run_seed])

## Узелок в дорогу (ТЗ-ED-01): the packed bundle joins this ordinary run's fx
## snapshot (with the tree and armor) and is spent; a toast names it.
## Then the lit Сердечные требы (ТЗ-ED-03) join it the same way.
func _road_pack_start() -> void:
	var rp := RoadPack.table()
	var tb := HeartTreba.table()
	var id := RoadPack.packed(game.meta)
	var trebas := HeartTreba.lit_names(game.meta, tb) if HeartTreba.open(game.meta) else ([] as Array[String])
	if id == "" and trebas.is_empty():
		return
	var said: PackedStringArray = []
	if id != "":
		said.append(Loc.f("В котомке: %s", [String(RoadPack.item(id, rp).get("name", id))]))
		run.legacy = RoadPack.apply(game.meta, run.legacy, rp, false)
	if not trebas.is_empty():
		said.append(Loc.f("Треба: %s", [", ".join(trebas.map(func(x: String) -> String: return Loc.t(x)))]))
		run.legacy = HeartTreba.apply(game.meta, run.legacy, tb, false)
	Legacy.fx = run.legacy.duplicate()
	run.hp = Legacy.max_hp()
	run.max_hp = Legacy.max_hp()
	_say(" · ".join(said))
	_note("road pack %s, trebas %s spent: fx %s" % [id, trebas, run.legacy])

## The meta mods a day's run plays without (restored by Game.end_run's sync).
func _daily_mods() -> void:
	Legacy.fx = {}
	Ash.vows = {}
	Navi.level = 0

## Door unlocks of this run: fixed for a day's run (DailyRules.unlock_args), else by the save.
func _run_unlocks() -> Dictionary:
	if run and run.daily > 0:
		var ua := DailyRules.unlock_args(Tune.data)
		return DoorRules.unlocks(ua.x, ua.y, _all_gods(), Tune.data)
	return DoorRules.unlocks(game.meta.runs, game.meta.bosses_beaten(), _all_gods(), Tune.data)

## The start rune offer of a new run (gods-and-runes §3.3).
func _start_offer() -> void:
	var gods: Array = _unl.gods
	var god := String(gods[game.rng.stream("boons").randi_range(0, gods.size() - 1)])
	# Review P0-10: on the very first run the hero first learns to hit; the
	# start rune comes after first_run_offer_kills kills.
	_late_offer = ""
	var late := int(Tune.f("first_run_offer_kills"))
	if game.meta.runs == 0 and late > 0 and not _check_args():
		_late_offer = god
		_note("start offer: %s, after %d kills (first run)" % [god, late])
		return
	_note("start offer: %s" % god)
	_start_offer_for(god)

## Onboarding gate (И-2, UnlockFlow): on in a real run, off under checks
## (`--unlock-flow` turns it on for a check).
func _set_unlocks() -> void:
	UnlockFlow.enforce = not _check_args() or "--unlock-flow" in OS.get_cmdline_user_args()
	RescueRules.enforce = not _check_args() or "--rescue" in OS.get_cmdline_user_args()
	UnlockFlow.runs = game.meta.runs

## Lessons of the mechanics open now and not yet taught: the HUD lesson line
## (TutorialHint, review P0-10; И-2 spreads them over the first runs).
func _maybe_tutorial() -> void:
	_set_unlocks()
	if not UnlockFlow.enforce:
		return
	var flags: Dictionary = game.meta.story.flags
	if flags.has("tutorial_done"):  # saves from before И-2 learned the first run's set
		for l: String in ["jump", "strike", "dash", "flare"]:
			flags["lesson_" + l] = true
	var todo := UnlockFlow.lessons(game.meta.runs, UnlockFlow.table(), flags)
	if todo.is_empty():
		return
	if _tut_layer and is_instance_valid(_tut_layer):
		return
	_tut_layer = CanvasLayer.new()
	_tut_layer.layer = PostFx.LAYER + 2
	var hint := TutorialHint.new()
	hint.world = world
	hint.only = todo
	# Top centre, under the weapon panel: at 860 it lay over the hero (bot QA 2026-11-28).
	hint.position = Vector2(960, float(Tune.table("tutorial").get("hint_y", 210)))
	# UX-6: «Приёмы» in the pause read these (✓ = mastered).
	hint.mastered.connect(func(id: String) -> void: game.meta.story.flags["mastered_" + id] = true)
	hint.finished.connect(func() -> void:
		for l: String in todo:
			game.meta.story.flags["lesson_" + l] = true
		_note("tutorial done")
		_tut_layer.queue_free())
	_tut_layer.add_child(hint)
	add_child(_tut_layer)

## True when a check / bot runs with flags that expect the start offer at once.
func _check_args() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.ends_with("-check") or a.contains("-check="):
			return true
	return false

## Opens the delayed first-run start offer when no other screen is up.
func _give_late_offer() -> void:
	if _late_offer == "" or run == null:
		return
	if screen != null or get_tree().paused:
		get_tree().create_timer(0.5).timeout.connect(_give_late_offer)
		return
	var god := _late_offer
	_late_offer = ""
	_note("start offer (late): %s" % god)
	_start_offer_for(god)

func _bind_build() -> void:
	world.hero_armor = game.meta.armor
	world.build = build
	world.offer_rng = game.rng.stream("boons")
	_unl = _run_unlocks()
	_apply_patrons()

## Redesign-plan С-2: the run's patrons (Patrons.pick, kept in RunState.patrons)
## replace the open gods of every door, lair and start offer.
func _apply_patrons() -> void:
	if run == null:
		return
	var open: Array = _unl.get("gods", [])
	var keep := Patrons.restore(run.patrons, open)
	if keep.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([run.run_seed, "patrons"])
		var pairs := Patrons.duo_pairs(build.table)
		# Родовое древо «Пятый покровитель»: one more patron (Patrons.pick keeps it within the open gods).
		keep = Patrons.pick(rng, open, pairs, int(Tune.f("patrons_n")) + roundi(Legacy.add("patrons")), int(Tune.f("patrons_min_duos")))
		run.patrons = Array(keep)
		if keep.size() > 1:
			_note("patrons: %s (duo pairs %d)" % [keep, Patrons.pairs_in(keep, pairs)])
			var names := PackedStringArray()
			for g in keep:
				names.append(String((Tune.table("gods").get(g, {}) as Dictionary).get("name", g)))
			_say("Покровители забега: " + ", ".join(names))
	_unl["gods"] = keep

## Builds the room of run.stage and puts the hero in with the run's hp.
func enter_room() -> void:
	orb = null
	doors.clear()
	RoutePaths.embers_k = RoutePaths.embers_mult(run.path, Tune.data)  # GD-05
	world.tier = run.tier
	world.room_k = run.room_k
	BossWeakRules.target = String(_loc().get("boss", ""))
	world.first_run = game.meta.runs == 0
	var rng: RandomNumberGenerator = game.rng.for_room(run.tier, run.room_k if run.stage == "room" else (10 if run.stage == "lair" else 11))
	var layout: Dictionary
	match run.stage:
		"lair":
			layout = { "w": LairBoss.arena_w(String(_loc().get("boss", LairBoss.FALLBACK_ID))), "plats": LairBoss.arena_plats(String(_loc().get("boss", LairBoss.FALLBACK_ID))), "packs": [], "portal": false, "lair": true }
		"haven":
			layout = { "w": Tune.f("haven_room_w"), "plats": [], "packs": [], "portal": false, "haven": true }
		_:
			if LevelMode.graph_for(String(_loc().get("lib", "swamp"))):
				_enter_level(rng)
				return
			layout = RoomGen.generate(rng, run.room_k, run.tier, Tune.data, true, room_opts())
			layout["portal"] = false
	flow = null
	world.nav_mult = CrossroadsRules.mod(_fate(), "nav_mult")
	world.start_room(layout, rng)
	_apply_fate()
	if run.stage == "room" and run.room_k == 1 and world.player and world.player.amulet:  # «Тлеющий уголь»
		world.player.amulet.charge = Legacy.location_charge(world.player.amulet.charge, world.player.amulet.ready_at())
	if run.stage == "lair":
		GrudgeKeeper.burn(self)  # redesign Н-8: a knot not taken burns at the lair
	else:
		GrudgeKeeper.lay(self, layout)
	StoryRules.note_place(game.meta, String((Tune.table("dialogue").get("locations", {}) as Dictionary).get(RunRoute.key_in(run.route, run.tier), "")))
	world.player.hp = run.hp
	world.player.died.connect(_on_died)
	# GDD difficulty F5 + Капище «Крепкая нить» + Родовое древо «Вторая нить»: tokens left this run.
	_set_revives()
	world.player.revived.connect(_on_revived)
	if run.stage == "lair":
		var boss := LairBoss.make(String(_loc().get("boss", LairBoss.FALLBACK_ID)))
		if boss is KoscheiBoss:
			(boss as KoscheiBoss).needle_stage = run.needle_stage  # LD-3 «Дубовая тропа»
		boss.title = String(_loc().get("boss_name", "Хозяин"))
		boss.poster_on = true
		if boss is KoscheiBoss:  # N-4: kos_intro_needle when the egg came along (LD-3 needle_stage)
			var ns: Variant = run.get("needle_stage")
			(boss as KoscheiBoss).egg_carried = ns is String and String(ns) == "egg"
		world.spawn_enemy(boss, Vector2(layout.w * 0.6, Tune.f("ground_y")), 0, true, rng.randi())
		var tid := TrophyRules.arm_boss(boss, run.trophies)  # the Слово против хозяина
		_boss_lore(boss, String(_loc().get("boss", "")))  # CD-5 / SD-02 «Чем светить»
		if tid != "":
			_note("trophy %s arms the lair boss %s" % [tid, boss.boss_id])
		# before the boss wakes; seen goes to the save at the run's end (a save
		# here would overwrite the haven's resume point)
		# the boss sleeps through the scene's settle delay: its intro comes after
		if _navi_scene("lair", func() -> void: boss.process_mode = Node.PROCESS_MODE_INHERIT, boss.boss_id):
			boss.process_mode = Node.PROCESS_MODE_DISABLED
	if run.stage == "lair":
		preload_art.release()  # the boss holds its own art now
		_prepare_next()  # the next location loads while the boss is fought
	phase = "fight"
	_clear_t = Tune.f("clear_delay")
	_note("enter %s tier %d room %d (w %d, packs %d), reward %s, hp %d" % [run.stage, run.tier, run.room_k, int(layout.w), (layout.packs as Array).size(), run.reward, roundi(run.hp)])
	room_started.emit(run.stage, run.room_k)
	if run.stage == "haven":
		_enter_haven()

## Graph mode (level-structure §3.1, §3.4): builds the whole location level by
## seed_level = hash(seed_run, tier) and plays it: shrine 1 gives the pacing
## reward, each fork's gates show DoorRules rewards, the chosen trail's shrine
## gives it, the lair door at the bottom leads to the lair.
func _enter_level(rng: RandomNumberGenerator) -> void:
	var t_load := Time.get_ticks_msec()
	var prm := level_params(run.run_seed, run.tier, String(_loc().get("lib", "swamp")), _unl)
	level = _take_prebuilt(prm)
	if level.is_empty():
		level = LevelGen.build(prm.seed, run.tier, prm.lib, prm.lt, prm.opts)
	var t_built := Time.get_ticks_msec()
	if not (level.get("knight", {}) as Dictionary).is_empty():
		knight_tier = run.tier
	_plan_mb_door()
	world.nav_mult = CrossroadsRules.mod(_fate(), "nav_mult")
	preload_art.finish(RunRoute.key(run.tier))
	world.start_level(level, rng)
	var t_world := Time.get_ticks_msec()
	preload_art.release()
	preload_art.request(RunRoute.key(run.tier) + LevelPreload.LAIR)  # the boss loads while the level is played
	_apply_fate()
	# Родовое древо «Тлеющий уголь»: the amulet enters each location with more charge.
	if world.player and world.player.amulet:
		world.player.amulet.charge = Legacy.location_charge(world.player.amulet.charge, world.player.amulet.ready_at())
	StoryRules.note_place(game.meta, String((Tune.table("dialogue").get("locations", {}) as Dictionary).get(RunRoute.key_in(run.route, run.tier), "")))
	_bark.call_deferred("loc_enter")
	flow = LevelFlow.new()
	world.add_child(flow)
	flow.setup(world)
	flow.shrine_reached.connect(_on_shrine)
	flow.gate_entered.connect(_on_gate)
	flow.fork_entered.connect(func(fi: int) -> void:
		if not flow.gates_set(fi):
			_set_fork(fi))
	flow.lair_used.connect(_on_lair_door)
	flow.spring_used.connect(_on_spring)
	flow.set_shrine_info(0, run.reward)
	GrudgeKeeper.lay(self)  # redesign Н-8: the killer guards the knot of the last death
	world.player.hp = run.hp
	world.player.died.connect(_on_died)
	_set_revives()
	world.player.revived.connect(_on_revived)
	phase = "level"
	_note("enter level tier %d seed %d: %d rooms, %d forks (%s trails), %d packs, %d chests, attempts %d%s, reward 1 %s" % [run.tier,
		int(level.seed), (level.rooms as Array).size(), (level.forks as Array).size(),
		",".join(PackedStringArray((level.forks as Array).map(func(f: Dictionary) -> String: return str((f.trails as Array).size())))),
		(level.packs as Array).size(), (level.chests as Array).size(), int(level.attempts), " FALLBACK" if bool(level.fallback) else "", run.reward])
	room_started.emit("level", run.room_k)
	_note("level load tier %d: params+build %d ms, world %d ms, rest %d ms" % [run.tier, t_built - t_load, t_world - t_built, Time.get_ticks_msec() - t_world])

## Everything LevelGen.build needs for the level of `tier` in a run on `run_seed`
## (graph mode): {seed, lib, lib_id, lt, opts}. `unl` is DoorRules.unlocks.
## `fresh` = the request is for a run not started yet (the prebuild on the
## summary / base): no knight has stood in it, whatever the ending run had (EP-02).
## `loc_key` = the location key (locations.json) the level is for when it is not
## yet the active route's (a haven door being prebuilt); `path` = that door's
## path (null: the run's path when `tier` is the run's tier).
func level_params(run_seed: int, tier: int, lib_id: String, unl: Dictionary, fresh: bool = false, loc_key: String = "", path: Variant = null) -> Dictionary:
	var types: Array = unl.get("types", [])
	var nt := Navi.table()
	var kt := -1 if fresh else knight_tier
	var opts := { "knight": kt != tier and MiniBossRules.knight_on(Tune.table(MiniBossRules.TABLE), tier, Ash.points_of(Ash.vows, Ash.table()) > 0), "secret_ok": "cache" in types,
		"elites_ok": NaviRunLaws.elites_ok(tier, int(Tune.f("elite_from_tier")), game.meta.bosses_beaten(), Navi.level, nt) }
	var lt := LevelGen.tuning_for(Tune.data)
	lt["elite_chance"] = float(lt.get("elite_chance", 0.18)) * Ash.mult("elite")  # Пепел «Отборная стая»
	var loc_row: Dictionary = RunRoute.row(tier) if loc_key == "" else (Tune.table("locations").get(loc_key, {}) as Dictionary)
	lt["land"] = String(loc_row.get("land", ""))  # LD-4: encounters filter by land, not tier
	if Navi.level > 0:
		# Витки laws 6 / F3 (navi-turns.md §3.5): more elites, one more per pack, the first room.
		lt["elite_chance"] = NaviRunLaws.elite_chance(float(lt.elite_chance), Navi.level, nt)
		lt["elite_max"] = NaviRunLaws.elite_max(int(lt.get("elite_max", 2)), Navi.level, nt)
		if NaviRunLaws.first_room_elite(Navi.level, nt):
			opts["first_elite"] = true
	var pth := String(path) if path != null else (run.path if run and tier == run.tier else "")
	if pth != "":  # GD-05: the dark path's elites
		lt["elite_chance"] = RoutePaths.elite_chance(float(lt.elite_chance), pth, Tune.data)
	return { "seed": level_seed_override if level_seed_override >= 0 else LevelGen.level_seed(run_seed, tier),
		"lib_id": lib_id, "lib": LevelGen.library(lib_id), "tier": tier,
		"lt": LevelGen.with_tables(LevelGen.with_encounters(LevelGen.with_seals(lt, Tune.table("artifacts"), int(RunRoute.key(tier) if loc_key == "" else loc_key)), EncounterRunner.for_runs(Tune.table(EncounterRunner.TABLE), game.meta.runs)), tier), "opts": opts }

## Identity of a level request: equal keys build the same level (pure, tested).
static func level_key(prm: Dictionary) -> int:
	return hash([prm.seed, prm.tier, prm.lib_id, prm.lt, prm.opts])

## Redesign Т-6: starts building the tier-`tier` level of a run on `run_seed` on a
## WorkerThreadPool thread (LevelGen.build is pure: it reads only its arguments),
## so the run summary and the base hide the cost. A new request waits for the old ones.
func prebuild(run_seed: int, tier: int) -> void:
	var lib_id := String(RunRoute.row(tier).get("lib", "swamp"))
	if not LevelMode.graph_for(lib_id):
		return
	_drop_prebuilt()
	prebuild_params(level_params(run_seed, tier, lib_id, DoorRules.unlocks(game.meta.runs, game.meta.bosses_beaten(), _all_gods(), Tune.data), true))

## Starts building the level of request `prm` (level_params) on a worker thread,
## next to the ones already building (one per haven door, bug 2026-12-01: the
## next location's level was built in place behind the door). Same request
## twice = one build. Returns false when it was already building.
func prebuild_params(prm: Dictionary) -> bool:
	var key := level_key(prm)
	if _pres.has(key):
		return false
	var holder: Array = [{}]
	var t0 := Time.get_ticks_msec()
	var task := WorkerThreadPool.add_task(func() -> void:
		holder[0] = LevelGen.build(prm.seed, prm.tier, prm.lib, prm.lt, prm.opts))
	_pres[key] = { "key": key, "task": task, "out": holder, "t0": t0 }
	_note("prebuild level tier %d seed %d (%s) on a worker thread" % [int(prm.tier), int(prm.seed), String(prm.lib_id)])
	return true

## The prebuilt level when one answers exactly `prm`, else {} (built in place).
## Waits for that worker when it is still running (counted in the note); the
## other prebuilt levels are dropped.
func _take_prebuilt(prm: Dictionary) -> Dictionary:
	if _pres.is_empty():
		return {}
	var key := level_key(prm)
	var pre: Dictionary = _pres.get(key, {})
	_pres.erase(key)
	_drop_prebuilt()
	if pre.is_empty():
		_note("prebuilt level discarded: the request changed")
		return {}
	var w0 := Time.get_ticks_msec()
	WorkerThreadPool.wait_for_task_completion(int(pre.task))
	_note("prebuilt level used (waited %d ms, built in the background)" % (Time.get_ticks_msec() - w0))
	return (pre.out as Array)[0]

func _exit_tree() -> void:
	_drop_prebuilt()  # never free the director under a running worker
	preload_art.finish()  # no loader thread left behind on quit
	preload_art.release()

func _drop_prebuilt() -> void:
	for pre: Dictionary in _pres.values():
		WorkerThreadPool.wait_for_task_completion(int(pre.task))
	_pres.clear()

## Pending background levels by request key: {key, task, out, t0}; the seed the next run will use.
var _pres: Dictionary = {}
var _next_seed: int = -1
## The next location's art loading in the background (LevelPreload).
var preload_art: LevelPreload = LevelPreload.new()

func _process(_dt: float) -> void:
	if not preload_art.done():
		preload_art.poll()

## Bug 2026-12-01 (a ~15 s freeze behind the haven door): while the hero fights
## the lair boss and rests at the haven, the art of every location the haven
## will offer loads in the background, and each one's level is built on a
## worker thread with the exact request the door will make.
func _prepare_next() -> void:
	if run == null or run.tier >= 5 or game == null:
		return
	var unl := _run_unlocks()
	var dark := RoutePaths.offered(RoutePaths.DARK, run.tier, Tune.data)
	for k: String in _route_options():
		var n := preload_art.request(k)
		if n > 0:
			_note("preload art of location %s: %d files in the background" % [k, n])
		var lib_id := String((Tune.table("locations").get(k, {}) as Dictionary).get("lib", "swamp"))
		if not LevelMode.graph_for(lib_id):
			continue
		prebuild_params(level_params(run.run_seed, run.tier + 1, lib_id, unl, false, k, ""))
		if dark:
			prebuild_params(level_params(run.run_seed, run.tier + 1, lib_id, unl, false, k, RoutePaths.DARK))

## Decides the next run's seed and starts building its first level (summary / base).
func _prebuild_next_run() -> void:
	if game == null or run_seed_args():
		return
	_next_seed = randi() % 2147483647
	prebuild(_next_seed, 1)
	preload_art.request(RunRoute.key_in([], 1))

## True when a --seed= argument fixes the seed (scripted checks): no pre-pick.
static func run_seed_args() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			return true
	return false

## Puts DoorRules rewards over the gates of fork `fi` (one per trail; §3.8-3.9 pacing).
func _set_fork(fi: int) -> void:
	var n: int = (flow.forks[fi].gates as Array).size()
	var ctx := _ctx()
	var infos: Array[Dictionary] = DoorRules.make_fork(_doors_rng(), ctx, Tune.data)
	while infos.size() < n:
		infos.append(DoorRules.ordinary(_doors_rng(), infos, _unl.get("types", []), Tune.data))
	infos.resize(n)
	_note_crossroads(infos)
	_place_mb_door(fi, infos)
	# Balance pass 4: the guaranteed Сурица survives the cut to n gates and the
	# dangerous door; it (and the forge) is marked shown only once it really stands.
	DoorRules.ensure_surica(infos, ctx, _unl.get("types", []))
	DoorRules.three_door(infos, ctx, _doors_rng(), Tune.data)  # GD-03: god + power, at most one heal
	_note_forge_shown(infos)
	_note_meet(infos)
	OakTrail.mark_gate(level, fi, infos)  # LD-3: the oak gate «Дубовая тропа» (no god reward)
	flow.set_gates(fi, infos)
	_note("fork %d gates: %s" % [fi + 1, ", ".join(PackedStringArray(infos.map(func(d: Dictionary) -> String: return "%s %s" % [d.type, d.god])))])

func _on_gate(fi: int, ti: int) -> void:
	var info: Dictionary = flow.forks[fi].gates[ti].info
	run.room_k = fi + 2
	run.reward = { "type": info.get("type", "loot"), "god": info.get("god", "") }
	if String(info.get("type", "")) == CrossroadsRules.TYPE:
		_enter_crossroads()
	var tr: Dictionary = level.forks[fi].trails[ti]
	if String(info.get("type", "")) == MiniBossRules.TYPE:
		run.reward["id"] = String(info.get("id", ""))
		_spawn_mb(String(info.get("id", "")), tr)
	flow.set_shrine_info((level.shrines as Array).find(int(tr.shrine)), run.reward)
	_note("gate %d of fork %d entered: %s, others closed by roots" % [ti + 1, fi + 1, run.reward])

func _on_shrine(s: int) -> void:
	if phase != "level":
		return
	flow.take_shrine(s)
	run.rooms_cleared += 1
	if String(run.reward.get("type", "")) == OakTrail.GATE_TYPE:
		# LD-3: the oak trail gives no god reward; its prize is the needle stage.
		_note("oak trail end reached: needle stage %s" % run.needle_stage)
		_level_after_reward()
		return
	_curse_tick()
	_gift_tick()
	phase = "busy"
	_note("shrine %d reached: reward %s" % [s + 1, run.reward])
	_collect()

## The spring before the lair: heals spring_heal of max hp once per level.
func _on_spring() -> void:
	var p := world.player
	var add := spring_heal(run.max_hp, p.hp, float((Tune.data.get("level", {}) as Dictionary).get("spring_heal", 0.3)))
	p.hp = minf(run.max_hp, p.hp + add)
	_reward_sfx(&"spring_water")
	_say("Живой родник: +%d здоровья" % int(add))
	_note("spring before the lair: +%d to %d" % [int(add), roundi(p.hp)])
	_bark("spring")

## Health the spring gives: frac of max hp (difficulty heal applied), at most the missing part. Pure (tested).
static func spring_heal(max_hp: float, hp: float, frac: float) -> float:
	return minf(maxf(0.0, max_hp - hp), roundf(Difficulty.heal(max_hp * frac)))

func _on_lair_door() -> void:
	if phase != "level":
		return
	run.hp = world.player.hp
	run.stage = "lair"
	run.reward = {}
	_note("lair door entered")
	enter_room()
	_bark.call_deferred("lair")

## After a shrine reward in graph mode: the next fork gets its gate signs.
func _level_after_reward() -> void:
	phase = "level"
	var fi := run.room_k - 1
	if fi < (level.forks as Array).size() and not flow.gates_set(fi):
		_set_fork(fi)
	doors_opened.emit(doors)

func _physics_process(dt: float) -> void:
	_toast_t -= dt
	_confirm_t -= dt
	var p := world.player if world else null
	if p == null or not is_instance_valid(p) or (run == null and phase != "base"):
		return
	if run and phase != "base" and phase != "summary" and not get_tree().paused:
		run.time += dt  # GD-09: the run's time (Нить дня result)
	match phase:
		"fight":
			# A kneeling boss waits for its finisher (BossFinisher) before the lair is cleared.
			if alive_enemies() == 0 and not BossFinisher.busy(get_tree()):
				_clear_t -= dt
				if _clear_t <= 0.0:
					_on_cleared()
		"reward":
			if orb and absf(p.position.x - orb.position.x) < Tune.f("door_reach"):
				_collect()
		"doors":
			for i in doors.size():
				var d := doors[i]
				var n := absf(p.position.x - d.position.x) < Tune.f("door_reach")
				if n != d.near:
					d.near = n
					d.queue_redraw()
			if not p.scripted and not DoorPassage.busy(self) and Input.is_action_just_pressed(&"interact"):
				for i in doors.size():
					if doors[i].near and doors[i].active:
						_pass_door(i)
						break
		"dead":
			_dead_t -= dt
			if _dead_t <= 0.0:
				finish("dead")

## Chunk-room options of this room (room-generation §3.6, §3.10; enemies-and-elites
## §3.6). The knight: rooms 2-4 with chance knight_door, surely in the last room;
## rolled here on the doors stream (door helmets are not drawn yet). Elites: from
## elite_from_tier after the first boss win. Breakable wall: not in tier 1 room 1,
## only once the cache door type is open.
func room_opts() -> Dictionary:
	var per_loc := int(Tune.f("rooms_per_loc"))
	var knight := false
	if knight_tier != run.tier and run.room_k >= 2 and _knight_here():
		knight = run.room_k >= per_loc or _doors_rng().randf() < Tune.f("knight_door")
	if knight:
		knight_tier = run.tier
	var types: Array = _unl.get("types", [])
	var nt := Navi.table()
	var o := { "knight": knight,
		"elites_ok": NaviRunLaws.elites_ok(run.tier, int(Tune.f("elite_from_tier")), game.meta.bosses_beaten(), Navi.level, nt),
		"secret_ok": not (run.tier == 1 and run.room_k == 1) and "cache" in types,
		"loc": String(_loc().get("lib", "swamp")), "elite_mult": Ash.mult("elite") }
	if Navi.level > 0:
		# Витки law 6 / F3 (navi-turns.md §3.5): chance, one more per pack, the first room.
		var c0 := Tune.f("elite_chance")
		o["elite_mult"] = NaviRunLaws.elite_chance(c0 * Ash.mult("elite"), Navi.level, nt) / maxf(c0, 0.0001)
		o["elite_max_add"] = NaviRunLaws.elite_max(0, Navi.level, nt)
		if NaviRunLaws.first_room_elite(Navi.level, nt) and run.room_k == 1:
			o["elite_force"] = 1
	return o

## A chest was opened (§3.13): ordinary 18 embers, 3 resource, drop_from("chest");
## secret pocket 40 embers, 6 resource, drop_from("cache"), 50% heal 20.
## Loot-and-chests §3.3: an ordinary chest's grade scales its embers and resource
## (ChestLoot.norm_mult, mean 1.0 per tier) and may add in-run gifts (loot.json
## extras); everything bursts out of the chest as motes (LootFx).
func open_chest(c: Chest) -> void:
	var res_id := String(_loc().get("res", "gears"))
	var at := c.position + Vector2(0, 0)
	if c.vault:
		_open_vault(c)
		return
	var lt := Tune.table("loot")
	var rng: RandomNumberGenerator = game.rng.stream("loot")
	if c is ChallengeChest:
		_challenge_loot(c as ChallengeChest, res_id, at, lt, rng)
		return
	if c.rich:
		var e := roundi(Tune.f("cache_embers") * Difficulty.embers_mult())
		run.embers += e
		run.add_res(res_id, int(Tune.f("cache_res")))
		var healed := 0.0
		if rng.randf() < Tune.f("cache_heal_chance") and world.player:
			healed = minf(run.max_hp - world.player.hp, Difficulty.heal(Tune.f("cache_heal")))
			world.player.hp += healed
		var gift := _chest_gifts("cache", rng, lt)
		var it := drop_from("cache", at)
		_loot_burst(c.mouth(), e, res_id, int(Tune.f("cache_res")), int(gift.get("heart", 0)), c.position.y, 1.25)
		_say("Тайник: +%d углей, +%d %s%s%s" % [e, int(Tune.f("cache_res")), _loc().get("res_name", ""), (", +%d здоровья" % int(healed)) if healed > 0.0 else "", _gift_text(gift)])
		_note("cache chest opened: +%d embers, heal %d, gifts %s, weapon %s" % [e, int(healed), gift, it.id if it else "-"])
	else:
		var g: Dictionary = lt.get("grades", {})
		var m := ChestLoot.norm_mult(c.grade, run.tier, Navi.level, g)
		var e := ChestLoot.scaled(Tune.f("chest_embers") * Difficulty.embers_mult(), m, rng.randf())
		var rn := ChestLoot.scaled(Tune.f("chest_res"), m, rng.randf())
		run.embers += e
		run.add_res(res_id, rn)
		var gift := _chest_gifts(c.grade, rng, lt)
		var src := String((g.get("arms_source", {}) as Dictionary).get(c.grade, "chest"))
		var it := drop_from(src, at)
		_loot_burst(c.mouth(), e, res_id, rn, int(gift.get("heart", 0)), c.position.y, 1.0 + 0.15 * ["plain", "sturdy", "ornate"].find(c.grade))
		_say("%s: +%d углей, +%d %s%s" % [c.title(), e, rn, _loc().get("res_name", ""), _gift_text(gift)])
		_note("chest (%s ×%.2f) opened: +%d embers, +%d res, gifts %s, weapon %s" % [c.grade, m, e, rn, gift, it.id if it else "-"])

## Loot-and-chests §3.6: the reward of a won challenge chest (loot.json
## challenge.reward): the cache embers and resource × mult, Сила света by the
## cache chance, a heart by heart_chance, the weapon of its arms source (the
## trial's rarity by rarity_w).
func _challenge_loot(c: ChallengeChest, res_id: String, at: Vector2, lt: Dictionary, rng: RandomNumberGenerator) -> void:
	var r: Dictionary = ((lt.get("challenge", {}) as Dictionary).get("reward", {}) as Dictionary).get(c.kind, {})
	var e := roundi(Tune.f("cache_embers") * float(r.get("embers_mult", 1.0)) * Difficulty.embers_mult())
	var rn := roundi(Tune.f("cache_res") * float(r.get("res_mult", 1.0)))
	run.embers += e
	run.add_res(res_id, rn)
	var gift := _chest_gifts("cache", rng, lt)
	if not gift.has("heart") and rng.randf() < float(r.get("heart_chance", 0.0)):
		run.add_res("cores", 1)
		gift["heart"] = 1
	var rar := ""
	var rw: Dictionary = r.get("rarity_w", {})
	if not rw.is_empty():
		var tot := 0.0
		for k: String in rw:
			tot += float(rw[k])
		var u := rng.randf() * tot
		for k: String in rw:
			u -= float(rw[k])
			if u < 0.0:
				rar = k
				break
	var it := drop_from(String(r.get("arms", "cache")), at, "", rar)
	_loot_burst(c.mouth(), e, res_id, rn, int(gift.get("heart", 0)), c.position.y, 1.4)
	_say("%s: +%d углей, +%d %s%s" % [c.title(), e, rn, _loc().get("res_name", ""), _gift_text(gift)])
	_note("challenge chest (%s) opened: +%d embers, +%d res, gifts %s, weapon %s" % [c.kind, e, rn, gift, (it.id + " " + it.rarity()) if it else "-"])

## In-run gifts of a chest kind (loot.json extras): Сила света (amulet charge),
## лечение (hp), сердце (cores). Applied here; returns what fell.
func _chest_gifts(kind: String, rng: RandomNumberGenerator, lt: Dictionary) -> Dictionary:
	var gift := ChestLoot.extras(kind, [rng.randf(), rng.randf(), rng.randf()], lt.get("extras", {}))
	var p := world.player if world else null
	if gift.has("light") and p and p.amulet:
		p.amulet.add_flat(float(gift.light))
	if gift.has("heal") and p:
		var hv := minf(run.max_hp - p.hp, Difficulty.heal(float(gift.heal)))
		p.hp += hv
		gift.heal = int(hv)
		if hv <= 0.0:
			gift.erase("heal")
	if gift.has("heart"):
		run.add_res("cores", int(gift.heart))
	return gift

## The toast tail of chest gifts («, Сила света, +15 здоровья, +1 сердце»).
static func _gift_text(gift: Dictionary) -> String:
	var parts: PackedStringArray = []
	if gift.has("light"):
		parts.append("Сила света")
	if gift.has("heal"):
		parts.append("+%d здоровья" % int(gift.heal))
	if gift.has("heart"):
		parts.append("+%d сердце" % int(gift.heart))
	return (", " + ", ".join(parts)) if not parts.is_empty() else ""

## Loot-and-chests §3.1: shows loot already credited as motes bursting from
## `at` toward the hero (embers, the resource `res_id` × `res_n`, `cores` hearts).
func _loot_burst(at: Vector2, embers: int, res_id: String, res_n: int, cores: int, floor_y: float = NAN, power: float = 1.0) -> void:
	var fx := LootFx.of(world)
	if fx == null:
		return
	fx.burst(at, "embers", embers, "", "углей", power, floor_y)
	if res_n > 0:
		fx.burst(at, "res", res_n, res_id, res_name(res_id), power, floor_y)
	if cores > 0:
		fx.burst(at, "cores", cores, "", res_name("cores"), power * 1.1, floor_y)

## A seal vault (artifacts-and-secrets §3.5): embers × M and resources by tier
## from artifacts.json vault, a core by chance, and the seal's lore line once per save.
func _open_vault(c: Chest) -> void:
	var tbl := Tune.table("artifacts")
	var row: Dictionary = (tbl.get("vault", {}) as Dictionary).get(str(run.tier), {})
	var e := roundi(float(row.get("embers", 45)) * Difficulty.embers_mult())
	run.embers += e
	var parts: PackedStringArray = ["+%d углей" % e]
	var res: Dictionary = row.get("res", {})
	for k: String in res:
		run.add_res(k, int(res[k]))
		parts.append("+%d %s" % [int(res[k]), res_name(k)])
	var core := 0
	if game.rng.stream("loot").randf() < float(row.get("core", 0.0)):
		run.add_res("cores", 1)
		core = 1
		parts.append("+1 %s" % res_name("cores"))
	var gift := _chest_gifts("vault", game.rng.stream("loot"), Tune.table("loot"))
	if gift.has("light"):
		parts.append("Сила света")
	var fx := LootFx.of(world)
	if fx:
		fx.burst(c.mouth(), "embers", e, "", "углей", 1.3, c.position.y)
		for k: String in res:
			fx.burst(c.mouth(), "res", int(res[k]), k, res_name(k), 1.3, c.position.y)
		if core > 0:
			fx.burst(c.mouth(), "cores", core, "", res_name("cores"), 1.4, c.position.y)
	var msg := "Закрома: " + ", ".join(parts)
	var flag := "seal_lore_" + c.seal
	var lore := String(((tbl.get("seals", {}) as Dictionary).get(c.seal, {}) as Dictionary).get("lore", ""))
	if c.seal != "" and lore != "" and not game.meta.story.flags.has(flag):
		game.meta.story.flags[flag] = true
		msg += "\n" + lore
	_say(msg)
	_note("vault (%s) opened: %s" % [c.seal, ", ".join(parts)])

## The knight's stone i was taken (enemies-and-elites §3.7): 0 Род rune offer,
## 1 weapon (drop_from "knight", quality +1), 2 rich chest (knight_chest_*).
func knight_reward(i: int, at: Vector2) -> void:
	match i:
		0:
			_note("knight reward: rod rune")
			_offer("rod", func() -> void: pass)
		1:
			var it := drop_from("knight", at)
			_note("knight reward: weapon %s" % (it.id if it else "-"))
		_:
			var e := roundi(Tune.f("knight_chest_embers") * Difficulty.embers_mult())
			run.embers += e
			run.add_res(String(_loc().get("res", "gears")), int(Tune.f("knight_chest_res")))
			_loot_burst(at + Vector2(0, -30), e, String(_loc().get("res", "gears")), int(Tune.f("knight_chest_res")), 0, at.y, 1.2)
			if world.player:
				world.player.hp = minf(run.max_hp, world.player.hp + Difficulty.heal(Tune.f("knight_chest_heal")))
			_say("Богатый сундук: +%d углей" % e)
			_note("knight reward: rich chest +%d embers" % e)

## Living enemies in the room, sleeping ones included (§3.7, AC 15). Props
## (breakable walls) do not count.
func alive_enemies() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e as Enemy).dead and not (e as Enemy).prop:
			n += 1
	return n

## Door slot x positions: index 0 is the leftmost, the last sits at the right edge.
func _door_x(i: int, n: int) -> float:
	return float(world.room.layout.w) - 120.0 - (n - 1 - i) * Tune.f("door_gap")

func _on_cleared() -> void:
	if run.stage == "lair":
		var offer := gor_offer()
		if not offer.is_empty():
			phase = "busy"
			_gor_choice.call_deferred(offer)
			return  # the Змей's choice first; it calls _on_cleared again when answered
	run.rooms_cleared += 1
	_curse_tick()
	_gift_tick()
	if world.player.hp < run.max_hp * float(_barks().get("low_hp", 0.3)):
		_bark("clear_low")
	var w := float(world.room.layout.w)
	var info: Dictionary = run.reward if run.stage == "room" else { "type": "lair", "god": "" }
	orb = RewardOrb.new()
	orb.info = info
	orb.position = Vector2(_door_x(0, 3) - Tune.f("orb_gap"), Tune.f("ground_y"))
	world.add_child(orb)
	phase = "reward"
	_note("cleared %s %d -> reward %s at x %d (room w %d)" % [run.stage, run.room_k, info, int(orb.position.x), int(w)])

## Review canon #1 / logic #14: at the Горыныч defeat, once the 4th win is
## scored (won_4) and neither gorynych_freed nor gorynych_killed is set, the Змей
## asks (StoryRules.gor_choice_offer: dialogue.json boss line moment "choice")
## and the hero answers with two buttons («Порвать цепь» / «Добить», or the
## line's `options`). StoryRules.choose sets the flag, the hero says his
## gor_choice:<key> line, the Змей answers with a "choice_<key>" line if the bank
## has one, then the lair clears as usual.
func _gor_choice(offer: Dictionary) -> void:
	var meta: MetaState = game.meta
	var bank := StoryRules.boss_bank()
	var kills := int(meta.bosses.get("gorynych", 0))
	var opts: Array = offer.options
	var labels: PackedStringArray = []
	for o: Dictionary in opts:
		labels.append(String(o.get("label", "")))
	var name := String((Tune.table("bosses").get("gorynych", {}) as Dictionary).get("name", _loc().get("boss_name", "")))
	# r4 ТЗ-WR-01: the three heads speak one after another, each under its own
	# name and colour; the buttons come only with the last part.
	var ccfg := StoryRules.chorus_cfg()
	var parts := StoryRules.chorus_parts(offer, ccfg)
	_note("[story] chorus gor_choice parts %d" % parts.size())
	var key := ""
	# no default (review2 logic B5): a box closed without a button is asked again
	while key == "":
		for pi in range(maxi(parts.size() - 1, 0)):
			if not await _chorus_box(parts[pi], name):
				return
		var box := DialogueBox.new()
		box.speaker = String(parts[-1].name) if not parts.is_empty() else name
		if not parts.is_empty():
			box.speaker_colour = parts[-1].colour
		box.text = String(parts[-1].text) if not parts.is_empty() else String(offer.ru)
		box.options = labels
		var pick := [-1]
		box.picked.connect(func(i: int) -> void: pick[0] = i)
		_note("gor choice offered: %s" % ", ".join(labels))
		_show(box, 26)
		await box.closed
		if not is_inside_tree():
			return
		key = StoryRules.gor_choice_key(opts, pick[0])
	# a once line counts as said after its last part (r4 ТЗ-WR-01 rule 8)
	if String(offer.id) != "":
		meta.story.said[String(offer.id)] = true
	StoryRules.choose(meta, "gor_choice", key)
	_note("gor choice: %s" % key)
	var hl := StoryRules.hero_line(StoryRules.hero_bank(), "gor_choice:" + key, meta.story.said)
	if not hl.is_empty() and world.player:
		StoryRules.note_hero_line(meta, hl)
		HeroBark.say(world, String(hl.get("ru", "")), true)
	var ans := StoryRules.gor_choice_answer(meta, bank, key, kills)
	if not ans.is_empty():
		var aparts := StoryRules.chorus_parts(ans, ccfg)
		if aparts.is_empty():
			aparts.append({ "name": name, "text": String(ans.get("ru", "")), "colour": Color("#FFC94A") })
		for ap: Dictionary in aparts:
			if not await _chorus_box(ap, name):
				return
		if bool(ans.get("once", false)):
			meta.story.said[String(ans.id)] = true
	if run != null and phase == "busy":
		phase = "fight"
		_on_cleared()

## One part of a chorus line in the dialogue box (r4 ТЗ-WR-01): the head's name
## and colour over its words, closed with the usual «дальше». False when the
## director left the tree meanwhile (the queue is dropped).
func _chorus_box(part: Dictionary, fallback_name: String) -> bool:
	var box := DialogueBox.new()
	box.speaker = String(part.get("name", fallback_name))
	box.speaker_colour = part.get("colour", Color("#FFC94A"))
	box.text = String(part.get("text", ""))
	_show(box, 26)
	await box.closed
	return is_inside_tree()

## The Змей's choice due in this lair (StoryRules.gor_choice_offer), {} when
## the lair is not Горыныч's or the choice is not due.
func gor_offer() -> Dictionary:
	if run == null or String(_loc().get("boss", "")) != "gorynych" or game.meta == null:
		return {}
	return StoryRules.gor_choice_offer(game.meta, StoryRules.boss_bank(), int(game.meta.bosses.get("gorynych", 0)))

func _collect() -> void:
	if orb:
		orb.queue_free()
	orb = null
	phase = "busy"
	if run.stage == "lair":
		_lair_choice()
		return
	if _rescue():
		return  # the found NPC's screen first; its close runs _collect_reward
	_collect_reward()

## The shrine's own reward (run.reward), after any found NPC (_rescue).
func _collect_reward() -> void:
	var type := String(run.reward.get("type", "loot"))
	match type:
		"god":
			_offer(String(run.reward.god), func() -> void: _reward_done("god"))
		"rod":
			_offer("rod", func() -> void: _reward_done("rod"))
		"svarog":
			_forge_offer(func() -> void: _reward_done("svarog"))
		MeetingRules.TYPE:
			_meet()
		CrossroadsRules.TYPE:
			_say(CrossroadsRules.status_text(run.curse, run.gifts, _cross_tbl()))
			_reward_done(CrossroadsRules.TYPE)
		MiniBossRules.TYPE:
			_mb_share()
			_reward_done(MiniBossRules.TYPE)
		"surica":
			var ids := build.raisable()
			if ids.is_empty():
				_reward_sfx(&"shrine_coins")
				_give_loot()
				_reward_done("loot")
				return
			_shuffle(ids, game.rng.stream("boons"))
			var scr := RuneOfferScreen.new()
			scr.mode = "surica"
			scr.build = build
			scr.hero = world.player
			scr.ids.assign(ids.slice(0, int(Tune.f("surica_count"))))
			scr.chosen.connect(func(id: String) -> void:
				_note("surica raised %s to %d" % [id, build.level(id)])
				_reward_done("surica"))
			_show(scr)
		"loot":
			_reward_sfx(&"shrine_coins")
			_give_loot()
			_reward_done("loot")
		"heal":
			_reward_sfx(&"spring_water")
			var p := world.player
			var add := roundf(Difficulty.heal(run.max_hp * Tune.f("heal_frac")))
			p.hp = minf(run.max_hp, p.hp + add)
			_say("Живой родник: +%d здоровья" % int(add))
			_reward_done("heal")
		"arms":
			# §3.8: 1 item in the centre of the room after the clear, quality bonus 1.
			var it := drop_from("door", world.player.position if flow else Vector2(float(world.room.layout.w) / 2.0, Tune.f("ground_y")))
			_say("Оружие: %s" % (it.title() + " " + it.stars() if it else "ничего"))
			_reward_done("arms")

## Plays the soft reward cue `id` (audio.json: shrine_coins, spring_water) and
## keeps the embers poll from ringing ember_pickup over it (player report
## 2026-12-01: the pillars sounded like a creaking door).
func _reward_sfx(id: StringName) -> void:
	var au := get_node_or_null("/root/Audio")
	if au == null:
		return
	au.set("fx_embers_ms", Time.get_ticks_msec())
	au.call("play", id)

func _give_loot() -> void:
	var e := roundi(Tune.f("loot_embers") * Difficulty.embers_mult())
	var r := int(Tune.f("loot_res"))
	run.embers += e
	run.add_res(String(_loc().get("res", "gears")), r)
	_say("Добыча: +%d углей, +%d %s" % [e, r, _loc().get("res_name", "")])

## §3.16: up to 3 different open gods; the chosen one opens its rune offer.
## Edge 15 (no god can give anything) is not reachable yet: every god has 4 runes.
func _lair_choice() -> void:
	# Родовое древо «Четвёртый бог»: one more card, never more than the open gods (lair_gods caps).
	var gods := DoorRules.lair_gods(game.rng.stream("boons"), _unl.gods, build.gods_taken(), int(Tune.f("lair_gods")) + roundi(Legacy.add("god_cards")))
	var scr := GodChoiceScreen.new()
	scr.gods = gods
	scr.held = build.gods_taken()
	scr.build = build  # UX-4 / SD-03: the cards preview the runes
	scr.title = "%s %s — выбери бога" % [_loc().get("boss_name", "Хозяин"), _loc().beaten] if _loc().has("beaten") else "Хозяин повержен — выбери бога"
	scr.chosen.connect(func(g: String) -> void:
		_note("lair god chosen: %s (of %s)" % [g, gods])
		_offer.call_deferred(g, func() -> void: _reward_done("god")))
	_note("lair gods offered: %s" % [gods])
	_show(scr)

## Горн Сварога (gods-expansion §3.12): 2 untaken upgrades of the weapon's
## family + 1 for any weapon (topped up from the other group); no card -> loot.
func _forge_offer(done: Callable) -> void:
	if run.tier not in run.forge_tiers:
		run.forge_tiers.append(run.tier)
	var ids := forge_ids(build, RunBuild.family_of(_hero_weapon()), game.rng.stream("boons"), int(Tune.f("forge_offer")))
	if ids.is_empty():
		_give_loot()
		done.call()
		return
	var scr := RuneOfferScreen.new()
	scr.mode = "forge"
	scr.build = build
	scr.hero = world.player
	scr.god = "svarog"
	scr.ids.assign(ids)
	var l := StoryRules.god_line(Tune.table("dialogue").get("god_lines", []), "svarog", { "seen": int((game.meta.story.get("god_seen", {}) as Dictionary).get("svarog", 0)), "recent": game.meta.story.get("god_recent", []), "roll": game.rng.stream("boons").randf() })
	if not l.is_empty():
		scr.voice_god = "svarog"
		scr.voice_text = String(l.get("ru", ""))
		StoryRules.note_god_line(game.meta, "svarog", l, int(Tune.f("god_line_recent")))
	scr.chosen.connect(func(id: String) -> void:
		_note("forge taken: %s (offer %s)" % [id, ids])
		if DoorRules.svarog_third_ok(build.forge.size(), run.forge_paid, Tune.data):
			_forge_third.call_deferred(done)
		else:
			done.call())
	_show(scr)

## С-4 «третья перековка»: after the last free upgrade the forge offers one
## more for svarog_third_hp of max hp, or the hero leaves («Уйти»).
func _forge_third(done: Callable) -> void:
	var ids := forge_ids(build, RunBuild.family_of(_hero_weapon()), game.rng.stream("boons"), int(Tune.f("forge_offer")), true)
	if ids.is_empty():
		done.call()
		return
	var cost := DoorRules.svarog_third_cost(run.max_hp, Tune.data)
	var scr := RuneOfferScreen.new()
	scr.mode = "forge"
	scr.build = build
	scr.hero = world.player
	scr.god = "svarog"
	scr.hp_cost = cost
	ids.append(RuneOfferScreen.LEAVE)
	scr.ids.assign(ids)
	scr.chosen.connect(func(id: String) -> void:
		if id != RuneOfferScreen.LEAVE:
			run.forge_paid = true
			_note("forge third taken: %s for %d hp" % [id, cost])
		else:
			_note("forge third declined")
		done.call())
	_show(scr)

## The forge cards for a `family` weapon: `count` - 1 of the family, 1 any.
## `paid` = the paid third reforge (Наковальня богов shows only there, SD-06).
static func forge_ids(b: RunBuild, family: String, rng: RandomNumberGenerator, count: int, paid: bool = false) -> Array[String]:
	var pool := b.forge_pool(family, paid)
	var fam: Array = pool.fam
	var any: Array = pool.any
	_shuffle(fam, rng)
	_shuffle(any, rng)
	var out: Array[String] = []
	for id: String in fam.slice(0, maxi(count - 1, 0)):
		out.append(id)
	for id: String in any:
		if out.size() >= count:
			break
		out.append(id)
	for id: String in fam:
		if out.size() >= count:
			break
		if not id in out:
			out.append(id)
	return out

func _offer(god: String, done: Callable) -> void:
	var duos_open: bool = game.meta.runs >= int(Tune.f("unlock_all_gods_runs")) and UnlockFlow.open("duos")  # И-2
	var dry := run.duo_dry if run else 0
	# С-2 duo pity: a window counts when a duo could show at this door.
	var possible: bool = god != "rod" and duos_open and not build.duos_for(god).is_empty()
	# Родовое древо: «Широкая крона» (+cards), «Сродство» (+duo chance).
	var opts := { "duos_open": duos_open, "embers": run.embers if run else 0,
		"duo_force": Patrons.duo_forced(dry, int(Tune.f("duo_pity"))), "loc": run.tier if run else 1,
		"extra": roundi(Legacy.add("rune_choices")), "duo_add": Legacy.add("duo_chance"), "legend_add": Legacy.add("legend_chance") }
	if run and run.path_bump > 0:  # GD-05: the dark path's first offer of the location
		opts["rar_bump"] = run.path_bump
		run.path_bump = 0
	var first := build.take_log.is_empty()
	var scr := world.open_rune_offer(god, false, opts)
	if run:
		run.duo_dry = Patrons.next_dry(dry, possible, RuneOffer.has_duo(scr.ids, build))
		# Капище «Второй взгляд» + Родовое древо «Третий взгляд»: rerolls per run.
		scr.rerolls = maxi(0, rerolls_total() - run.rerolls_used)
		var o2 := opts.duplicate()
		o2.erase("duo_force")
		o2.erase("rar_bump")
		scr.reroll_fn = func() -> Dictionary:
			run.rerolls_used += 1
			var ids := RuneOffer.build_offer(god, build, world.offer_rng, Tune.data, scr.ids.size(), o2)
			_note("rune offer rerolled (%d used): %s" % [run.rerolls_used, ids])
			return { "ids": ids, "rarity": RuneRarity.roll_offer(ids, build.slot_of, world.offer_rng, int(o2.get("loc", 1)), Tune.table("rune_rarity")) }
	screen = scr
	god_voice(scr)
	scr.chosen.connect(func(id: String) -> void:
		# Родовое древо «Старая сила»: the first rune of the run comes a level higher.
		if first and build.has(id):
			for k in roundi(Legacy.add("start_rune_level")):
				build.level_up(id)
		StoryRules.note_god_pick(game.meta, god, build.god_of(id), build.slot_of(id))  # Н-6 refusals
		_note("rune taken: %s (offer %s)" % [id, scr.ids])
		screen = null
		done.call())
	screen_opened.emit(scr)

## Rune-offer rerolls of one run: Капище «Второй взгляд» level + «Третий взгляд».
func rerolls_total() -> int:
	return int(game.meta.up.get("reroll", 0)) + roundi(Legacy.add("rerolls"))

## Родовое древо «Свой путь»: the start offer begins with a choice of 2 open
## gods (cards), then the chosen god's runes. Without the node: `god`'s offer.
func _start_offer_for(god: String) -> void:
	# «Память рода» first: one Свойство of the last won run (navi-legacy §3.6).
	var heir: Array[String] = []
	if Legacy.on("heirloom"):
		heir = heir_ids(build, Legacy.state(game.meta).get("heir", []), int(Tune.f("offer_count")))
	if not heir.is_empty():
		var hs := RuneOfferScreen.new()
		hs.build = build
		hs.hero = world.player
		hs.ids = heir
		hs.voice_text = String(Legacy.table().get("heir_line", ""))
		hs.voice_god = "rod"
		hs.chosen.connect(func(id: String) -> void:
			_note("heirloom rune taken: %s (of %s)" % [id, heir])
			_start_gods.call_deferred(god))
		_note("heirloom offered: %s" % [heir])
		_show(hs)
		return
	_start_gods(god)

## Свойство runes of `ids` (the last win's) the build can take now, up to `n`. Pure.
static func heir_ids(b: RunBuild, ids: Array, n: int) -> Array[String]:
	var out: Array[String] = []
	for v: Variant in ids:
		var id := String(v)
		if out.size() < n and b.slot_of(id) == "passive" and not b.has(id) and not id in out:
			out.append(id)
	return out

## The start offer after «Память рода»: «Свой путь» gods or `god`'s runes.
func _start_gods(god: String) -> void:
	var gods: Array = _unl.gods
	if not Legacy.on("start_god") or gods.size() < 2:
		_offer(god, func() -> void: _save_build())
		return
	var pick := DoorRules.lair_gods(game.rng.stream("boons"), gods, [], int(Legacy.table().get("start_god_cards", 2)))
	var scr := GodChoiceScreen.new()
	scr.gods = pick
	scr.held = []
	scr.title = String(Legacy.table().get("start_god_title", ""))
	scr.chosen.connect(func(g: String) -> void:
		_note("start god chosen: %s (of %s)" % [g, pick])
		_offer.call_deferred(g, func() -> void: _save_build()))
	_note("start gods offered: %s" % [pick])
	_show(scr)

func _show(scr: Control, layer: int = 20) -> void:
	screen = scr
	scr.tree_exited.connect(func() -> void:
		if screen == scr:
			screen = null)
	world.show_screen(scr, layer)
	screen_opened.emit(scr)

func _save_build() -> void:
	run.build = build.to_dict()
	run.arm = world.arm.to_dict() if world.arm else {}
	run.sub = world.sub_arm.to_dict() if world.sub_arm else {}
	run.spare = world.spare_arm.to_dict() if world.spare_arm else {}

## Start quality of weapon `id`: `base_q` (Legacy «Добрая заготовка»), capped at
## forge.start_q_max for a Перековка row (late-weapons-prices.md F3). Pure.
static func start_q_for(id: String, base_q: int, weapons: Dictionary, base: Dictionary) -> int:
	var wrow: Variant = weapons.get(id, null)
	if wrow is Dictionary and ShopRules.is_late(wrow):
		return mini(base_q, int(ShopRules.forge_cfg(base).start_q_max))
	return base_q

## §3.9 p.6, AC 12, edge case 18: the run starts with the bought kinds at ★, no
## affix; a kind missing from the data falls back to blade (if bought) or stick.
func _start_weapons() -> void:
	var m: MetaState = game.meta
	# Родовое древо «Добрая заготовка»: the bought weapon leaves the gate at ★★.
	var q := start_q_for(m.weapon, Legacy.start_q(), Tune.table("weapons"), Tune.table("base"))
	var w := Weapon.from_dict({ "id": m.weapon, "q": q })
	if run and run.daily > 0:  # GD-09: the day's weapon, no bought sub-weapon
		w = Weapon.make(DailyRules.weapon(run.daily, Tune.data))
	if w == null:
		w = Weapon.make("blade" if bool(m.weapons.get("blade", false)) else "stick")
	world.arm = w
	world.spare_arm = null
	world.sub_arm = Weapon.from_dict({ "id": m.sub, "kind": Weapon.SUB }) if m.sub != "" and not (run and run.daily > 0) else null
	if run:
		run.arms_auto = 0
		_save_build()

## Weapon drop hook (weapons-and-loot §3.8) for every source: "boss", "door",
## "knight", "chest", "cache", "elite" (arms_sources: chance, quality bonus,
## counts toward arms_auto_cap). Rolls with LootRoller on the "loot" stream
## (ADR-0003) and lays a WeaponDrop at `at`. Returns the weapon or null.
## `kind` / `rar` / `q` force the slot, rarity, quality (Yaga: "arm", "l", 2).
func drop_from(source: String, at: Vector2, kind: String = "", rar: String = "", q: int = 0) -> Weapon:
	var src: Dictionary = (Tune.get_value("arms_sources") as Dictionary).get(source, {})
	var rng: RandomNumberGenerator = game.rng.stream("loot")
	if src.is_empty() or rng.randf() >= float(src.get("chance", 1.0)):
		return null
	if bool(src.get("auto", false)):
		if run.arms_auto >= int(Tune.f("arms_auto_cap")):
			return null
		run.arms_auto += 1
	var floor_ids: Array = []
	for c in world.get_children():
		if c is WeaponDrop and (c as WeaponDrop).weapon:
			floor_ids.append((c as WeaponDrop).weapon.id)
	var m: MetaState = game.meta
	var ctx := { "kind": kind, "rar": rar, "tier": run.tier, "bonus": int(src.get("bonus", 0)), "luck": false,
		"gods": build.gods_taken(), "held_arm": world.arm.id if world.arm else "", "held_sub": world.sub_arm.id if world.sub_arm else "",
		"floor": floor_ids, "owned_arms": m.weapons, "owned_subs": m.subs, "pity": m.pity,
		"s_add": Legacy.add("quality") }  # Родовое древо «Глаз кузнеца»
	if q > 0:
		ctx["q"] = q
	var d := LootRoller.roll(rng, ctx, { "weapons": Tune.table("weapons"), "subweapons": Tune.table("subweapons"),
		"affixes": Tune.table("affixes") }, Tune.data)
	if d.is_empty():
		return null
	var w := Weapon.from_dict(d)
	StoryRules.note_weapon(m, run.story_ev, w.id)
	var drop := WeaponDrop.new()
	drop.weapon = w
	drop.world = world
	drop.position = at
	world.add_child(drop)
	_note("arms drop (%s): %s %s %s [%s], pity %s" % [source, w.kind, w.id, w.stars(), w.affix, m.pity])
	return w

## A reward was given: pacing (F4.4), snapshot fields, then the doors.
func _reward_done(type: String) -> void:
	if type == "god":
		_bark("rune")
	DoorRules.apply_pacing(run, type, _doors_rng(), Tune.data)
	_save_build()
	run.hp = world.player.hp
	if flow and run.stage == "room":
		_level_after_reward()
		return
	_open_doors()

func _open_doors() -> void:
	var infos: Array[Dictionary] = []
	var per_loc := int(Tune.f("rooms_per_loc"))
	match run.stage:
		"room":
			if run.room_k < per_loc:
				infos = DoorRules.make_fork(_doors_rng(), _ctx(), Tune.data)
				_note_forge_shown(infos)
				_note_crossroads(infos)
				_note_meet(infos)
			else:
				infos = [{ "type": "lair", "god": "", "arg": String(_loc().get("boss_name", "")) }]
		"lair":
			infos = [{ "type": "haven", "god": "" }]
		"haven":
			if run.tier < 5:
				_prepare_next()  # a resume at the haven skipped the lair
				for k: String in _route_options():
					infos.append(route_door(k, Tune.table("locations"), game.meta.bosses if game and game.meta else {}, Tune.table("enemies")))
				if RoutePaths.offered(RoutePaths.DARK, run.tier, Tune.data):  # GD-05 «Тёмная тропа»: the same location, darker
					for k: String in _route_options():
						var nm := String((Tune.table("locations").get(k, {}) as Dictionary).get("name", "?"))
						infos.append({ "type": "next_dark", "god": "", "path": RoutePaths.DARK, "loc": k, "arg": nm })
			infos.append({ "type": "base", "god": "" })
	for i in infos.size():
		var d := Door.new()
		d.info = infos[i]
		d.position = Vector2(_door_x(i, infos.size()), Tune.f("ground_y"))
		world.add_child(d)
		doors.append(d)
	phase = "doors"
	_note("doors (since_god %d, gap_need %d): %s" % [run.since_god, run.gap_need, ", ".join(PackedStringArray(doors.map(func(d: Door) -> String: return d.label())))])
	doors_opened.emit(doors)

## Goes through door `i` (the hero pressed E in front of it, or the run check).
## The interact button at door `i` (owner request 2026-12-01): the hero goes
## through it like onto a new level, the next room is built at full black
## (DoorPassage). The base door's first press only asks for the second one.
func _pass_door(i: int) -> void:
	var info := doors[i].info
	if String(info.get("type", "")) == "base" and _confirm_t <= 0.0:
		enter_door(i)
		return
	DoorPassage.start(world, world.player, doors[i].position.x, func() -> void: enter_door(i))

func enter_door(i: int) -> void:
	if phase != "doors" or i < 0 or i >= doors.size():
		return
	var info := doors[i].info
	run.hp = world.player.hp
	_note("enter door %d: %s" % [i, doors[i].label()])
	if String(info.type) == CrossroadsRules.TYPE:
		_enter_crossroads()
	match String(info.type):
		"lair":
			run.stage = "lair"
			run.reward = {}
		"haven":
			# The win (prologue-and-endings §2): the haven after the lair of the last
			# built location (tier 5, Кощей; last_built) ends the run in _win, whose
			# win_scenes read run.needle (set when Кощей falls with the needle broken).
			if last_built(run.tier) and run.bosses > 0:
				_win()
				return
			run.stage = "haven"
		"next_loc", "next_dark":
			# §3.7 step 3: choosing a door wipes the run snapshot from the file.
			var keep: RunState = game.run
			game.run = null
			game.write_save()
			game.run = keep
			# Маршрут (GD-01 / LD-4): the door's location takes tier + 1.
			run.route = RunRoute.pick(run.route, run.tier + 1, String(info.get("loc", RunRoute.key_in(run.route, run.tier + 1))), Tune.data)
			RunRoute.bind(run)
			run.tier += 1
			_set_path(String(info.get("path", "")))
			run.gifts = CrossroadsRules.gifts_after_location(run.gifts, CrossroadsRules.door_cfg(_cross_tbl()))  # gifts end with the location
			run.stage = "room"
			run.room_k = 1
			_unl = _run_unlocks()
			_apply_patrons()
			run.reward = DoorRules.first_room_reward(_doors_rng(), _ctx(), Tune.data)
		"base":
			if _confirm_t > 0.0:
				finish("home")
				return
			_confirm_t = Tune.f("base_confirm_time")
			doors[i].note = "E ещё раз — на заставу"
			doors[i].queue_redraw()
			return
		_:
			run.room_k += 1
			run.reward = { "type": info.type, "god": info.god }
	enter_room()

## Haven (§3.16, economy-and-meta §3.7): heal haven_heal of max hp, save, doors.
func _enter_haven() -> void:
	var p := world.player
	# Родовое древо «Тёплый привал» adds to haven_heal; «Холодный привал» (Ash) still makes it 0.
	var add := roundf(Difficulty.heal(run.max_hp * (Tune.f("haven_heal") + Legacy.add("haven_heal"))) * Ash.mult("haven_heal"))
	var before := p.hp
	p.hp = minf(run.max_hp, p.hp + add)
	add = maxf(p.hp - before, 0.0)
	run.hp = p.hp
	_save_build()
	var ok: bool = game.write_save()
	# The healed amount after the max-hp clamp (honest-review r3 BUG-b).
	_say("Привал: +%d здоровья, забег сохранён" % int(add) if add >= 1.0 else "Привал: здоровье полное, забег сохранён")
	_haven_weakness()
	_place_peddler()
	_note("haven: healed +%d to %d, save written %s to %s" % [int(add), roundi(p.hp), ok, game.save_path])
	_open_doors()

## «Тёмная тропа» (GD-05): the path `path` ("" or RoutePaths.DARK) of the
## location just entered, to its end; the dark one owes its first rune offer
## a rarity bump. Saved with the run (RunState.path, path_bump).
func _set_path(path: String) -> void:
	run.path = path
	run.path_bump = RoutePaths.rar_bump(path, Tune.data)
	RoutePaths.embers_k = RoutePaths.embers_mult(path, Tune.data)
	if path != "":
		_note("path %s for location %d: %s" % [path, run.tier, RoutePaths.cfg(path, Tune.data)])

## Revive tokens of this run in spending order (Legacy.revive_plan): Капище
## «Крепкая нить» (its hp share + «Крепче нить»), the tree's «Вторая нить»,
## then Нить Мокоши of the difficulty.
func revive_plan() -> Array:
	var kap: Dictionary = (Tune.table("base").get("kapishe", {}) as Dictionary).get("second", {})
	var lt := Legacy.table()
	return Legacy.revive_plan(int(game.meta.up.get("second", 0)), float(kap.get("hp_frac", 0.0)) + Legacy.add("revive_hp"),
		roundi(Legacy.add("revives")), float(lt.get("revive_hp_frac", 0.35)),
		Difficulty.revives_for(Difficulty.current, Difficulty.table()), float(Difficulty.table().get("revive_hp_frac", 0.5)))

## Gives the hero the revive tokens not yet spent this run.
func _set_revives() -> void:
	var left := revive_plan().slice(run.revives_used)
	var fr: Array[float] = []
	for t: Dictionary in left:
		fr.append(float(t.frac))
	if Ash.add("no_revive") > 0.0:  # Пепел «Кощеева игла»: no revives at all
		left = []
		fr = []
	world.player.revives = left.size()
	world.player.revive_fracs = fr

## The hero spent a revive token (GDD difficulty §3.5, Крепкий узелок, Второй
## узелок, Узелок Пряхи — lexicon.json knot_*).
func _on_revived() -> void:
	var plan := revive_plan()
	var src := String((plan[run.revives_used] as Dictionary).src) if run.revives_used < plan.size() else "mokosh"
	run.revives_used += 1
	match src:
		"second":
			_say(String(((Tune.table("base").get("kapishe", {}) as Dictionary).get("second", {}) as Dictionary).get("line", "")))
		"legacy":
			_say(String(Legacy.table().get("revive_line", "")))
		_:
			_say("Узелок Пряхи удержал тебя на этом свете")
	_note("revive: token spent (%d used)" % run.revives_used)

## Words for the killing blow of the run summary: "выстрел, 14 урона" (pure).
## [killer_id, name] of a level hazard that struck the hero, or [] (balance
## pass 7: fire-vent deaths on location 4 were logged with no killer).
static func hazard_killer(src: Node) -> Array:
	if src is FireVent:
		return ["fire_vent", "огненная отдушина"]
	if src is ChainPendulum:
		return ["pendulum", "маятник на цепи"]
	if src is SmorodinaFire:
		return ["smorodina_fire", "огонь Смородины"]
	return []

static func blow_text(hit: Hit) -> String:
	if hit == null:
		return ""
	var what: String = {Hit.Kind.STRIKE: "удар", Hit.Kind.SLAM: "удар сверху", Hit.Kind.PROJECTILE: "выстрел",
		Hit.Kind.CONTACT: "касание", Hit.Kind.WALL: "удар о стену", Hit.Kind.TICK: "яд или огонь",
		Hit.Kind.STATUS: "яд или огонь"}.get(hit.kind, "удар")
	return "%s, %d урона" % [what, int(ceil(hit.dmg))]

func _on_died(hit: Hit) -> void:
	var src: Node = hit.source if hit and is_instance_valid(hit.source) else null
	if src is Enemy:
		run.killed_by = String((src as Enemy).stats.get("name", (src as Enemy).kind_id))
		run.killer_id = String(_loc().get("boss", "boss")) if (src as Enemy).boss and not src is MiniBoss else (src as Enemy).kind_id
	elif src is Trap:
		run.killed_by = (src as Trap).title()
		run.killer_id = "trap"
	elif src == null and hit and hit.src_id != "":  # a shot whose shooter died first
		run.killed_by = hit.src_name
		run.killer_id = hit.src_id
	elif hazard_killer(src) != []:
		run.killer_id = hazard_killer(src)[0]
		run.killed_by = hazard_killer(src)[1]
	else:
		run.killed_by = "неизвестно"
	run.killed_how = blow_text(hit)
	run.death_sec = GrudgeKeeper.death_section(self)
	if src is Enemy and String((src as Enemy).stats.get("role", "")) == "living_bomb" and hit:
		run.killed_how = "взрыв, %d урона" % int(ceil(hit.dmg))  # review r2 D18
	run.hp = 0.0
	for e in world.get_tree().get_nodes_in_group("enemies"):
		if e is LairBoss:
			(e as LairBoss).on_hero_died()
	phase = "dead"
	_dead_t = Tune.f("death_summary_delay")
	_death_pull()
	_note("hero died in %s %d, killed by %s" % [run.stage, run.room_k, run.killed_by])

## Death as a scene (fix-plan P1-13): Доля's red thread lifts the hero while
## her line shows; the summary follows after death_summary_delay.
func _death_pull() -> void:
	if world.player == null or not is_instance_valid(world.player):
		return
	var dlg: Dictionary = Tune.table("dialogue")
	var loc := String((dlg.get("locations", {}) as Dictionary).get(RunRoute.key_in(run.route, run.tier), ""))
	var l := StoryRules.death_pull_line(dlg.get("death_pull_lines", []), loc, run.killer_id, game.meta.runs)
	var dp := DeathPull.new()
	dp.hero = world.player
	dp.line = String(l.get("ru", ""))
	dp.npc = String(l.get("npc", ""))  # ТЗ N-3: the line has its speaker
	dp.speaker = String((dlg.get("names", {}) as Dictionary).get(dp.npc, ""))
	dp.time = Tune.f("death_pull_time")
	dp.lift = Tune.f("death_pull_lift")
	world.add_child(dp)

## The run is won: the main line scenes of this win (StoryRules.win_scenes,
## redesign Н-1: koschei_first + first_win, koschei_truth, the true end
## bridge_whole staged by Finale) play in order, then endRun with outcome "win".
func _win() -> void:
	phase = "busy"
	_note("win: last built boss of tier %d beaten (wins before %d, needle %s)" % [run.tier, game.meta.wins, run.needle])
	if win_hook.is_valid():
		win_hook.call()
		return
	var ids := StoryRules.win_scenes(game.meta.wins, run.needle, game.meta.story.flags,
		Tune.table("scenes").get("triggers", {}))
	_note("win scenes: %s" % ", ".join(PackedStringArray(ids)))
	for id in ids:
		if id == "bridge_whole":
			var fin := Finale.new()
			fin.world = world
			fin.meta = game.meta
			scene = fin
			world.scene_node = fin
			world.add_child(fin)
			await fin.finished
		else:
			var s := StoryScene.named(world, game.meta, id, true, run.needle)
			if id == "first_win":
				s.hero_name = "Нитка"
			scene = s
			world.add_child(s)
			await s.finished
	scene = null
	# Сюжет слоями (story-layers §6): a navi scene on "win" after the base ones.
	if not _navi_scene("win", func() -> void: finish("win")):
		finish("win")

## Сюжет слоями (design/narrative/story-layers.md §1, §6): plays the first ready
## navi_scenes.json scene of moment `on` ("win", "summary", "lair"; `boss` =
## lair boss id), then calls `then`. Its end marks it seen. False (and `then`
## is not called) when no scene is ready.
func _navi_scene(on: String, then: Callable, boss: String = "") -> bool:
	var sc := StoryScene.navi_for(world, game.meta, on, boss)
	if sc == null:
		return false
	_note("navi scene %s (%s)" % [sc.scene_id, on])
	scene = sc
	sc.finished.connect(func() -> void:
		scene = null
		then.call())
	world.add_child(sc)
	return true

## endRun (economy-and-meta §3.7) and the summary; closing it starts a new run.
func finish(outcome: String) -> void:
	phase = "summary"
	_save_build()
	var b := build
	_daily_info = {}
	if run and run.daily > 0:  # GD-09: the day's best, local only
		var res := DailyRules.result_of(run.to_dict())
		var nb := DailyRules.record(game.meta.extra, run.daily, res, Tune.data)
		_daily_info = { "day": run.daily, "res": res, "best": DailyRules.best(game.meta.extra, run.daily), "new": nb }
		_note("daily run %d result %s, best %s%s" % [run.daily, res, _daily_info.best, " (new)" if nb else ""])
	var summary: Dictionary = game.end_run(outcome)
	_prebuild_next_run()  # Т-6: the next level builds while the summary is read
	var fresh: Array = summary.get("artifacts_new", [])
	if not fresh.is_empty():
		# The first full clear: every artifact at once (artifacts-and-secrets).
		var aw := ArtifactAwardScreen.new()
		var tbl := Tune.table("artifacts")
		for id: String in fresh:
			aw.rows.append(Artifacts.row(tbl, id))
		aw.closed.connect(func() -> void: _show_summary(summary, b))
		_note("artifacts granted: %s" % ", ".join(PackedStringArray(fresh)))
		_show(aw, 30)
		return
	_show_summary(summary, b)

func _show_summary(summary: Dictionary, b: RunBuild) -> void:
	var scr := RunSummaryScreen.new()
	scr.summary = summary
	scr.build = b
	var di := _daily_info
	scr.closed.connect(func() -> void:
		var after := func() -> void: _after_summary(scr.quick)
		if not di.is_empty():
			after = func() -> void: _show_daily(di, func() -> void: _after_summary(scr.quick))
		if String(summary.get("outcome", "")) != "win" or not _navi_scene("summary", after):
			after.call())
	_note("run ended (%s): %s" % [String(summary.get("outcome", "")), " | ".join(scr.lines())])
	_note("bylina: %s" % " / ".join(scr.bylina()))
	_show(scr, 30)

## Result of the day's run that just ended ({} = an ordinary run).
var _daily_info: Dictionary = {}

## The «Нить дня» results screen (GD-09); `next` runs when it closes.
func _show_daily(di: Dictionary, next: Callable) -> void:
	var ds := DailyScreen.new()
	ds.day = int(di.day)
	ds.res = di.res
	ds.best = di.best
	ds.new_best = bool(di.new)
	ds.closed.connect(func() -> void: next.call())
	_note("daily screen: %s" % " | ".join(ds.lines()))
	_show(ds, 30)

## The summary closed: «сразу в бой» or the base.
func _after_summary(quick: bool) -> void:
	if quick:  # «сразу в бой» (review P0-8): the save is written, the base skipped
		game.write_save()
		_note("summary: straight into a new run")
		new_run.call_deferred()
	else:
		enter_base.call_deferred()

## The base between runs (economy-and-meta §3.6): the yard is a room without
## enemies, the hero walks it; this visit's lines are picked and the save
## written. The gate (Base.gate_used) starts the next run.
func enter_base() -> void:
	phase = "base"
	_set_unlocks()
	run = null
	RunRoute.bind(null)
	orb = null
	doors.clear()
	world.hero_armor = game.meta.armor
	world.first_run = false
	# Runes live one run (economy-and-meta §3.6): the base starts the hero with
	# an empty build, as on a first launch. Kept, the dead run's «Сияние» drew
	# its light ring around the hero and its runes stayed on the build bar
	# (build check 2026-12-02, b77e462b).
	build = RunBuild.make()
	world.build = build
	var w := float(Tune.table("base").get("width", 2700))
	world.start_room({ "w": w, "plats": [], "packs": [], "portal": false, "base": true })
	base = (load(BASE_SCENE) as PackedScene).instantiate() as Base
	world.add_child(base)
	base.setup(world, game.meta)
	base.gate_used.connect(leave_base)
	base.on_change = func() -> void: game.write_save()
	base.screen_opened.connect(func(scr: Control) -> void: screen_opened.emit(scr))
	var ok: bool = game.write_save()
	if _next_seed < 0:
		_prebuild_next_run()
	_note("enter base: visit %d, lines %s, save %s" % [int(game.meta.story.visits), base.picked.keys(), ok])
	room_started.emit("base", 0)

## Leaves the base through the gate: a new run.
func leave_base() -> void:
	if base == null:
		return
	base.queue_free()
	base = null
	_note("gate: new run")
	new_run.call_deferred()

## A story beat from a fight (Events.story_beat): koschei_fled goes to the
## run's story events once (StoryRules.note_koschei_fled).
func _on_story_beat(event: String) -> void:
	if run == null:
		return
	if event == "koschei_fled":
		StoryRules.note_koschei_fled(game.meta, run.story_ev)
		_note("story beat koschei_fled")

func _on_enemy_killed(enemy: Node2D, _hit: RefCounted) -> void:
	if run == null or not enemy is Enemy:
		return
	var e := enemy as Enemy
	run.kills += 1
	if e is KoscheiBoss and (e as KoscheiBoss).needle_broken and not run.needle:  # redesign Н-1
		run.needle = true
		StoryRules.note_needle(game.meta, run.story_ev)
	StoryRules.note_kill(game.meta, String(_loc().get("boss", "boss")) if e.boss and not e is MiniBoss else e.kind_id)
	if _hit is Hit and bool((_hit as Hit).mods.get("lore_finish", false)):  # «Закон нечисти» finisher bonus (СВ-2 У-7)
		run.embers += int((Tune.data.get("lore", {}) as Dictionary).get("finish_embers", 0))
	if _late_offer != "" and run.kills >= int(Tune.f("first_run_offer_kills")):
		_give_late_offer.call_deferred()
	var res_id := String(_loc().get("res", "gears"))
	if e is MiniBoss:
		_on_mb_killed(e as MiniBoss)
	elif e.boss:
		run.bosses += 1
		var le := roundi(Tune.f("lair_embers") * Difficulty.embers_mult())
		run.embers += le
		run.add_res(res_id, int(Tune.f("lair_res")))
		run.add_res("cores", int(Tune.f("lair_hearts")))
		_loot_burst(e.position + Vector2(0, -40), le, res_id, int(Tune.f("lair_res")), int(Tune.f("lair_hearts")), e.ground(), 1.6)
		var id := String(_loc().get("boss", "boss"))
		game.meta.bosses[id] = int(game.meta.bosses.get(id, 0)) + 1
		game.meta.story.flags[MeetingRules.freed_flag(id)] = true  # БС-5 boss_freed
		_bark.call_deferred("boss_down")
		# §3.8: bosses 1-4 drop a weapon; Koschei (tier 5) is the victory, no weapon.
		if run.tier < 5:
			drop_from("boss", e.position)
		_note("boss %s killed: +%d embers" % [id, int(Tune.f("lair_embers"))])
	else:
		if e is Knight:
			var kr := KnightReward.new()
			kr.world = world
			kr.director = self
			kr.position = Vector2(e.position.x, e.ground()) if flow else Vector2(clampf(e.position.x, 200.0, float(world.room.layout.w) - 200.0), Tune.f("ground_y"))
			world.add_child(kr)
			_note("knight killed at x %d: reward stones laid" % int(e.position.x))
		elif e.mark != "":
			drop_from("elite", e.position)
		# Credited at once; LootFx shows it as motes flying to the hero (loot-and-chests §3.1).
		# Мара's ice copies give no embers (bestiary §3.4).
		_nav_kill(e)
		var em := CrossroadsRules.mod(_fate(), "embers_mult")
		var ke := 0
		if not e.ice_copy and em > 0.0:
			# kill_embers_mult: the fewer-mobs compensation (tuning.json), outside the difficulty cap.
			ke = maxi(1, roundi(float(e.stats.get("embers", 0)) * Difficulty.cap_embers(Difficulty.embers_mult() * em * RodRunes.loot_mult(build), Difficulty.table()) * EnvExecution.ember_mult(e) * Tune.f("kill_embers_mult")))
			run.embers += ke
		var kr := 0
		# game.rng is null with no saved run behind the director (scripted checks
		# such as `look` kill enemies with no run seed): no resource roll then.
		if game.rng != null and game.rng.stream("loot").randf() < Tune.f("res_drop"):
			run.add_res(res_id, 1)
			kr = 1
		# Loot-and-chests §3.1: the kill's embers and resource fly to the hero.
		_loot_burst(e.position + Vector2(0, -24), ke, res_id, kr, 0, e.ground(), 0.75)

## HUD text (World shows it): hp, embers and resources of this run (§3.2: no
## bank line), location and room x/4, rune slots with names and levels.
func hud_text() -> String:
	if phase == "base" and base:
		var n := base.nearest()
		return Loc.f("Застава    %s    Звание: %s\n%s", [base._bank(), base._title(),
			Loc.f("E — %s", [String(n.row.get("name", ""))]) if n else "Подойди к NPC и нажми E · Ворота — новый забег"])
	if run == null:
		return ""
	var p := world.player
	var res_txt: PackedStringArray = []
	for k: String in run.res:
		res_txt.append("%s %d" % [Loc.t(res_name(k)), int(run.res[k])])
	# QA-05: every part is translated before it is glued (Loc.t of the whole
	# line cannot translate a location name or a build line inside it).
	var where := Loc.t("логово") if run.stage == "lair" else (Loc.t("уровень, награда %d/%d") % [run.room_k, int(Tune.f("rooms_per_loc"))]) if flow else (Loc.t("привал") if run.stage == "haven" else Loc.t("комната %d/%d") % [run.room_k, int(Tune.f("rooms_per_loc"))])
	var t := Loc.t("HP %d/%d    Угли %d    %s\n%s — %s    seed %d\n%s") % [roundi(p.hp), roundi(run.max_hp), run.embers,
		"   ".join(res_txt), Loc.t(String(_loc().get("name", ""))), where, run.run_seed, build.hud_text() if build else ""]
	var cross := CrossroadsRules.status_text(run.curse, run.gifts, _cross_tbl())
	if cross != "":
		t += "\n" + Loc.t(cross)
	if _toast_t > 0.0:
		t += "\n" + Loc.t(_toast)
	elif phase == "doors":
		t += Loc.t("\nВстань у двери и нажми E")
	return t

func _say(s: String) -> void:
	_toast = s
	_toast_t = 3.0

## A toast line for `t` s from outside the director (CD-4 Сова's hint).
func say(s: String, t: float = 3.0) -> void:
	if s == "":
		return
	_toast = s
	_toast_t = t

func _note(s: String) -> void:
	print("[run] ", s)
	noted.emit(s)

## The location row of this run's tier, with the alt boss merged in on its turn.
func loc_row() -> Dictionary:
	return _loc()

func _loc() -> Dictionary:
	var tier := run.tier if run else 1
	var row: Dictionary = RunRoute.loc_row(run) if run else RunRoute.row(tier)
	if not row.has("alt_boss"):
		return row
	# boss-fights.md §3.6: the second master (Баба Яга) takes the lair in turn,
	# decided once per run and tier so the kill itself does not flip it.
	var key := "%d:%s" % [run.run_seed if run else 0, RunRoute.key_in(run.route if run else [], tier)]
	if not _alt_pick.has(key):
		_alt_pick[key] = alt_turn(row, game.meta.bosses if game and game.meta else {})
	if not bool(_alt_pick[key]):
		return row
	var out := row.duplicate()
	out.merge(row.alt_boss as Dictionary, true)
	return out

## Per run and tier: true when the location's alt_boss takes the lair this run.
var _alt_pick: Dictionary = {}

## The alt boss's turn: its main boss was beaten at least alt_after times and
## the alt boss has fewer wins than it (so they take turns). Pure (tested).
static func alt_turn(row: Dictionary, bosses: Dictionary) -> bool:
	var alt: Dictionary = row.get("alt_boss", {})
	if alt.is_empty():
		return false
	var main_w := int(bosses.get(String(row.get("boss", "")), 0))
	var alt_w := int(bosses.get(String(alt.get("boss", "")), 0))
	return main_w >= int(alt.get("after", 1)) and alt_w < main_w

## Location keys the haven offers for the next tier (RunRoute.next_options):
## two while the route choice is open and the next tier is a swap slot.
func _route_options() -> Array:
	var open := RunRoute.unlocked(game.meta.runs, game.meta.bosses_beaten(), Tune.data) if game and game.meta else false
	return RunRoute.next_options(run.route, run.tier, open, Tune.data)

## The next_loc door info of location `k` (locations.json row of `locs`): its
## name in the label, the lair boss this run (alt boss on its turn over
## `bosses`), the resource and up to route_door_icons enemy kinds of the
## roster (enemies.json `table` filters unknown ids; {} keeps all). Pure.
static func route_door(k: String, locs: Dictionary, bosses: Dictionary, table: Dictionary) -> Dictionary:
	var row: Dictionary = locs.get(k, {})
	if alt_turn(row, bosses):
		row = row.duplicate()
		row.merge(row.alt_boss as Dictionary, true)
	var icons: Array = []
	for id: Variant in row.get("roster", []):
		if icons.size() >= int(Tune.f("route_door_icons")):
			break
		if table.is_empty() or table.has(String(id)):
			icons.append(String(id))
	var lines: Array = []
	if String(row.get("boss_name", "")) != "":
		lines.append(Loc.t("Хозяин: %s") % Loc.t(String(row.boss_name)))
	if String(row.get("res_name", "")) != "":
		lines.append(Loc.t("Добыча: %s") % Loc.t(String(row.res_name)))
	return { "type": "next_loc", "god": "", "loc": k, "arg": String(row.get("name", "?")) + (" (заглушка)" if bool(row.get("stub", false)) else ""),
		"lines": lines, "icons": icons }

## Display name of a resource id (locations.json res_name; cores = сердца).
static func res_name(k: String) -> String:
	if k == "cores":
		return "сердца"
	for id: String in Tune.table("locations"):
		var row: Variant = Tune.table("locations")[id]
		if row is Dictionary and String(row.get("res", "")) == k:
			return String(row.get("res_name", k))
	return k

func _doors_rng() -> RandomNumberGenerator:
	return game.rng.stream("doors")

func _ctx() -> Dictionary:
	var m: MetaState = game.meta
	var pool := build.forge_pool(RunBuild.family_of(_hero_weapon()))
	var left := (pool.fam as Array).size() + (pool.any as Array).size()
	return { "god_time": DoorRules.god_time(run.since_god, run.gap_need), "gods": _unl.gods,
		"types": _unl.types, "can_surica": not build.raisable().is_empty(), "held": build.gods_taken(),
		"svarog_ok": DoorRules.svarog_ok(m.runs >= int(Tune.f("unlock_all_gods_runs")), run.tier, run.forge_tiers, build.forge.size(), left, Tune.data),
		"svarog_dry": m.svarog_dry, "svarog_due": DoorRules.svarog_due(run.tier, run.forge_shown, Tune.data),
		"surica_due": DoorRules.surica_due(run.tier, run.surica_shown, Tune.data, RoutePaths.surica_need(run.path, Tune.data)),
		"crossroads": CrossroadsRules.door_cfg(_cross_tbl()) if CrossroadsRules.door_ok(m.runs >= int(Tune.f("unlock_all_gods_runs")), run.tier, run.cross_tiers, run.curse, CrossroadsRules.door_cfg(_cross_tbl())) else {},
		"meet": MeetingRules.door_cfg(_meet_tbl()) if MeetingRules.door_ok(m.runs, run.tier, run.meet_tiers, MeetingRules.door_cfg(_meet_tbl())) else {} }


## С-4: a forge door went into a fork of this location (the guaranteed one is spent).
func _note_forge_shown(infos: Array[Dictionary]) -> void:
	if infos.any(func(d: Dictionary) -> bool: return d.type == "svarog") and not run.tier in run.forge_shown:
		run.forge_shown.append(run.tier)
	# Balance pass 4: the guaranteed Сурица of this location is spent too
	# (GD-05: the dark path guarantees surica_need of them, one a fork).
	if infos.any(func(d: Dictionary) -> bool: return d.type == "surica") \
			and DoorRules.shown_count(run.tier, run.surica_shown) < RoutePaths.surica_need(run.path, Tune.data):
		run.surica_shown.append(run.tier)

# ---------------- Перекрёсток (redesign-plan С-9, СВ-6) ----------------

func _cross_tbl() -> Dictionary:
	return Tune.table("crossroads")

## С-11: the carried Гостинец grew a level with this room: say so, put the mods on.
func _gift_tick() -> void:
	var tbl := GiftRules.table()
	var id := GiftRules.carried(game.meta, tbl)
	if id != "" and GiftRules.grew(run.rooms_cleared, GiftRules.cfg(tbl)):
		_say("Гостинец подрос: %s" % GiftRules.label(id, run.rooms_cleared, tbl))
		_apply_fate()

## Curse and gift mods in force this run.
func _fate() -> Dictionary:
	return CrossroadsRules.clamp_mods(CrossroadsRules.combine([CrossroadsRules.active_mods(run.curse, run.gifts, _cross_tbl()), Ash.mods(),
		FateRules.mods(run.fate, FateRules.table()) if run.fate != "" else {},
		GiftRules.mods(GiftRules.carried(game.meta, GiftRules.table()), run.rooms_cleared, GiftRules.table())]), _cross_tbl().get("mod_caps", {})) if run else {}  # + Гостинец (С-11)  # + Пепел rule vows (БЛ-2), Доля (С-7)  # + Пепел rule vows (БЛ-2)

## Puts the mods on the hero's amulet and the spawner (after a room is built
## and whenever the curse starts or ends).
func _apply_fate() -> void:
	var m := _fate()
	world.nav_mult = CrossroadsRules.mod(m, "nav_mult")
	if world.player and is_instance_valid(world.player) and world.player.amulet:
		world.player.amulet.set_mods(m)

## A fork showed a crossroads door: no other one in this location.
func _note_crossroads(infos: Array[Dictionary]) -> void:
	if infos.any(func(d: Dictionary) -> bool: return d.type == CrossroadsRules.TYPE) and not run.tier in run.cross_tiers:
		run.cross_tiers.append(run.tier)

## The hero stepped through Недоля's door: pays HP and takes a random curse.
func _enter_crossroads() -> void:
	var tbl := _cross_tbl()
	var cfg := CrossroadsRules.door_cfg(tbl)
	var p := world.player
	var cost := CrossroadsRules.hp_cost(p.hp, run.max_hp, cfg)
	p.hp -= cost
	run.hp = p.hp
	var id := CrossroadsRules.pick_curse(_doors_rng(), tbl)
	if id == "":
		return
	run.curse = CrossroadsRules.start_curse(id, cfg)
	var row: Dictionary = (tbl.get("curses", {}) as Dictionary).get(id, {})
	_say("Недоля: «%s» на %d заслона (−%d здоровья). %s" % [row.get("name", id), int(run.curse.left), int(cost), row.get("desc", "")])
	_note("crossroads entered: -%d hp, curse %s for %d fights" % [int(cost), id, int(run.curse.left)])
	_apply_fate()
	_bark("curse")

## A fight was cleared: the curse counts down; at its end the gift is earned.
func _curse_tick() -> void:
	var done := CrossroadsRules.tick(run.curse)
	if done == "":
		return
	run.gifts.append(done)
	var gift: Dictionary = ((_cross_tbl().get("curses", {}) as Dictionary).get(done, {}) as Dictionary).get("gift", {})
	_say("Недоля отпускает. Дар «%s» до конца локации: %s" % [gift.get("name", "?"), gift.get("desc", "")])
	_note("curse %s ended: gift %s" % [done, gift.get("name", "?")])
	_apply_fate()

## Купальская ночь: a revealed Навий kill gives charge and may drop Цвет папоротника.
func _nav_kill(e: Enemy) -> void:
	var m := _fate()
	if m.is_empty() or not e.is_nav() or not e.revealed():
		return
	var p := world.player
	var ch := CrossroadsRules.nav_kill_charge(m, Tune.f("charge_per_hit"))
	if ch > 0.0 and p and p.amulet:
		p.amulet.add_flat(ch)
	var fern := String(CrossroadsRules.door_cfg(_cross_tbl()).get("fern_rune", "kupala_fern"))
	if build and build.table.has(fern) and CrossroadsRules.mod(m, "fern_chance") > 0.0 \
			and CrossroadsRules.fern_drops(m, game.rng.stream("loot").randf(), build.has(fern)):
		build.take(fern)
		_save_build()
		_say("Цвет папоротника расцвёл: %s" % String(build.row(fern).get("desc", "")))
		_note("fern dropped: %s" % fern)

## Rune gods this save may meet (gods-expansion §3.13-3.14): open by the
## unlock rows, minus the ones the Prophet switched off (at least gods_min_on).
func _all_gods() -> Array[String]:
	var m: MetaState = game.meta
	var tbl := Tune.table("gods")
	var open := DoorRules.gods_open(tbl, ProphetRules.stats(m))
	return DoorRules.enabled_gods(open, m.gods_off, tbl, int(Tune.f("gods_min_on")))

static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = t

## The hero's main weapon now (world.arm is null while the default sword is held).
func _hero_weapon() -> Weapon:
	if world and world.player and world.player.weapon:
		return world.player.weapon
	return world.arm if world else null

## CD-3 «unseen_hits»: a hit from an enemy that was outside light and not
## self-lit (no wind-up glow, not a shot) when the attack began.
func _on_hurt_light(amount: float, hit: RefCounted) -> void:
	var h := hit as Hit
	if run == null or h == null or amount <= 0.0 or not (h.source is Enemy) or not is_instance_valid(h.source):
		return
	var e := h.source as Enemy
	run.hero_hits += 1
	if LightRules.unseen(h.kind, e.in_light(), e.glow_t):
		run.unseen_hits += 1
		_note("unseen hit from %s (%s)" % [e.kind_id, Hit.Kind.keys()[h.kind]])

## Пепел «Тать» (БЛ-2): a hit that costs hp steals embers.
func _on_hurt_ash(amount: float, _hit: RefCounted) -> void:
	var steal := int(Ash.add("steal_embers"))
	if amount > 0.0 and steal > 0 and run and run.embers > 0:
		run.embers = maxi(0, run.embers - steal)

# ---------------- Слабость хозяина (redesign-plan С-14) ----------------

## CD-5 / SD-02 «Чем светить»: the boss answers to its remedies only in light
## (BossLore); the build lengthens the window (n_weak = held runes + the
## secondary with a weak tag, +1 with this boss's trophy Слово).
func _boss_lore(boss: Enemy, id: String) -> void:
	var rows: Array = build.held().map(func(r: String) -> Dictionary: return build.row(r)) if build else []
	var p := world.player if world else null
	var tag := String(p.sub.row().get("lore_tag", "")) if p and p.sub else ""
	var tid := TrophyRules.trophy_for(id, Tune.table(MiniBossRules.TABLE))
	var word := tid != "" and not TrophyRules.held_entry(run.trophies, tid).is_empty()
	var n := BossWeakRules.n_weak(rows, tag, id, BossWeakRules.table(), word)
	var bl := BossLore.attach_boss(boss, id, n)
	if bl:
		_note("boss %s light window %.1f s (n_weak %d)" % [id, bl.t_win, n])

## The Привал names the next location's boss weakness (its row, the alt boss on its turn).
func _haven_weakness() -> void:
	var opts := _route_options()
	if opts.size() > 1:
		return  # two roads: each door names its own master (RunRoute)
	var nxt: Dictionary = Tune.table("locations").get(String(opts[0]) if not opts.is_empty() else str(run.tier + 1), {})
	if nxt.is_empty():
		return
	if alt_turn(nxt, game.meta.bosses if game and game.meta else {}):
		nxt = nxt.duplicate()
		nxt.merge(nxt.alt_boss as Dictionary, true)
	var line := BossWeakRules.haven_line(String(nxt.get("boss", "")), String(nxt.get("boss_name", "хозяина")), BossWeakRules.table(),
		Tune.table("gods"), (Tune.data.get("lore", {}) as Dictionary).get("remedies", {}))
	if line != "":
		_say(_toast + "\n" + line)
		_toast_t = Tune.f("haven_weak_time")
		_note("haven weakness: " + line)

# ---------------- Коробейник (redesign-plan С-10) ----------------

var peddler: Peddler

## The goods of this location (deterministic per run and tier).
func peddler_goods() -> Array[String]:
	return PeddlerRules.pick_goods(game.rng.for_room(run.tier, 12), PeddlerRules.table())

func _peddler_sold() -> Array:
	if int(run.peddler.get("tier", 0)) != run.tier:
		run.peddler = { "tier": run.tier, "sold": [] }
	return run.peddler.sold

## Puts the Коробейник into the Привал room, left of the doors.
func _place_peddler() -> void:
	var tbl := PeddlerRules.table()
	if tbl.is_empty() or world.room == null:
		return
	peddler = Peddler.new()
	peddler.world = world
	peddler.reach = float(tbl.get("reach", 110.0))
	peddler.left = peddler_goods().size() - _peddler_sold().size()
	peddler.position = Vector2(float(world.room.layout.w) * float(tbl.get("at_x", 0.3)), Tune.f("ground_y"))
	peddler.used.connect(open_peddler)
	world.add_child(peddler)

## Opens the Коробейник's goods (ShopScreen rows; the last row leaves).
func open_peddler() -> void:
	if screen != null and is_instance_valid(screen):
		return
	var tbl := PeddlerRules.table()
	var ids := peddler_goods()
	var scr := ShopScreen.new()
	scr.title = "Коробейник — товар с подвохом"
	scr.bank_fn = func() -> String: return "Угли забега %d" % run.embers
	scr.rows_fn = func() -> Array:
		return ids.map(func(id: String) -> Dictionary: return PeddlerRules.row_of(id, run.tier, run.embers, _peddler_sold(), not build.raisable().is_empty(), tbl))
	scr.pick_fn = func(i: int) -> void:
		if i < 0 or i >= ids.size() or not PeddlerRules.can_buy(ids[i], run.embers, run.tier, _peddler_sold(), not build.raisable().is_empty(), tbl):
			return
		if (PeddlerRules.good(ids[i], tbl).get("effect", {}) as Dictionary).has("offer"):
			scr.close()
		_peddler_buy(ids[i], tbl)
		scr.refresh()
	scr.closed.connect(func() -> void:
		if screen == scr:
			screen = null)
	_show(scr)

## Pays for good `id` and applies its effect and catch.
func _peddler_buy(id: String, tbl: Dictionary) -> void:
	var fx: Dictionary = PeddlerRules.good(id, tbl).get("effect", {})
	var p := world.player
	run.embers -= PeddlerRules.price(id, run.tier, tbl)
	run.embers -= PeddlerRules.catch_embers(id, run.embers, tbl)
	_peddler_sold().append(id)
	var lost := PeddlerRules.catch_hp(id, p.hp, run.max_hp, tbl)
	p.hp -= lost
	if fx.has("heal_frac"):
		p.hp = minf(run.max_hp, p.hp + roundf(Difficulty.heal(run.max_hp * float(fx.heal_frac))))
	if fx.has("charge_hits") and p.amulet:
		p.amulet.add_flat(float(fx.charge_hits) * Tune.f("charge_per_hit"))
	if fx.has("raise"):
		var r := build.raisable()
		if not r.is_empty():
			build.level_up(r[game.rng.stream("boons").randi_range(0, r.size() - 1)])
	if fx.has("weapon"):
		drop_from(String(fx.weapon), p.position + Vector2(80, 0))
	run.hp = p.hp
	_save_build()
	if peddler:
		peddler.left -= 1
	_note("peddler sold %s (-%d hp), embers left %d" % [id, int(lost), run.embers])
	if fx.has("offer") and not run.patrons.is_empty():
		var g := String(run.patrons[game.rng.stream("boons").randi_range(0, run.patrons.size() - 1)])
		_offer.call_deferred(g, func() -> void: _save_build())

# ---------------- Доли (redesign-plan С-7) ----------------

## Deals the Доли cards at the gate; the kept one sets the weapon, the gift,
## the flaw and M_fate, then the start rune offer follows.
func _deal_fates() -> void:
	var tbl := FateRules.table()
	var scr := FateScreen.new()
	scr.tbl = tbl
	scr.ids = FateRules.deal(game.rng.stream("boons"), tbl)
	scr.chosen.connect(func(id: String) -> void:
		screen = null
		take_fate(id)
		_start_offer.call_deferred())
	_note("fates dealt: %s" % [scr.ids])
	_show(scr)

## Applies Доля `id` to the run (also used by checks).
func take_fate(id: String) -> void:
	var tbl := FateRules.table()
	var c := FateRules.card(id, tbl)
	if c.is_empty():
		return
	run.fate = id
	var w := Weapon.make(String(c.get("weapon", "")))
	if w and world.player:
		world.arm = w
		world.player.equip(w)
	var p := world.player
	if p:
		p.hp = minf(p.hp, FateRules.start_hp(id, run.max_hp, tbl))
		run.hp = p.hp
	_apply_fate()
	_save_build()
	_say("Жребий: %s — %s; %s (угли ×%.1f)" % [c.get("name", id), (c.gift as Dictionary).get("name", ""), (c.flaw as Dictionary).get("name", ""), FateRules.m_fate([id], tbl)])
	_note("fate taken: %s, weapon %s" % [id, c.get("weapon", "")])

# ---------------- Хозяева мест (redesign-plan БС-1, У-14; design/gdd/mini-boss-rewards.md) ----------------

func _mb_tbl() -> Dictionary:
	return Tune.table(MiniBossRules.TABLE)

## У-14: Навий витязь guards this location (tiers 1-2, or any while a Пепел vow is taken).
func _knight_here() -> bool:
	return MiniBossRules.knight_on(_mb_tbl(), run.tier, Ash.points_of(Ash.vows, Ash.table()) > 0)

## Picks the fork and trail of this location's dangerous door (MiniBossRules.door_slot).
func _plan_mb_door() -> void:
	mb_slot = Vector2i(-1, -1)
	miniboss = null
	if not TrophyRules.door_allowed(game.meta.runs, false, run.mb_tiers, run.tier) or not _mb_door_ok():
		return
	var trails: Array = []
	for f: Dictionary in level.forks:
		trails.append((f.trails as Array).size())
	mb_slot = MiniBossRules.door_slot(_mb_tbl(), trails, level.get("knight", {}))

## Puts the dangerous door into fork `fi`'s gate infos when this is its fork.
## A fork with the Перекрёсток door passes it on to the next fork that fits.
## The forge door is moved to another gate rather than replaced.
func _place_mb_door(fi: int, infos: Array[Dictionary]) -> void:
	if mb_slot.x != fi:
		return
	var cross := infos.any(func(d: Dictionary) -> bool: return d.type == CrossroadsRules.TYPE)
	if not TrophyRules.door_allowed(game.meta.runs, cross, run.mb_tiers, run.tier):
		var rest: Array = []
		for i in (level.forks as Array).size():
			rest.append((level.forks[i].trails as Array).size() if i > fi else 0)
		mb_slot = MiniBossRules.door_slot(_mb_tbl(), rest, level.get("knight", {}))
		if mb_slot.x <= fi:
			mb_slot = Vector2i(-1, -1)
		return
	var ti := mb_slot.y
	if ti >= infos.size():
		return
	if infos[ti].type == "svarog":
		for j in infos.size():
			if j != ti and infos[j].type != "svarog":
				var keep := infos[j]
				infos[j] = infos[ti]
				infos[ti] = keep
				break
	var id := MiniBossRules.id_here(_mb_tbl(), run.tier, String(_loc().get("land", "")))
	infos[ti] = { "type": MiniBossRules.TYPE, "god": "", "id": id, "arg": String(MiniBossRules.row(_mb_tbl(), id).get("name", "")) }
	run.mb_tiers.append(run.tier)
	_note("dangerous door: fork %d gate %d -> %s" % [fi + 1, ti + 1, id])

## The hero went through the dangerous door: the Хозяин waits in the trail's
## arena (a K mark, else a pack spot); the ordinary pack of that room leaves.
func _spawn_mb(id: String, tr: Dictionary) -> void:
	if id == "" or world.level_room == null:
		return
	var lr := world.level_room
	var rooms: Array = tr.rooms
	var cell := Vector2i(-1, -1)
	var room := -1
	for m: Dictionary in level.marks:
		if int(m.room) in rooms and String(m.ch) == "K" and room < 0:
			cell = m.c
			room = int(m.room)
	if room < 0:
		for pk: Dictionary in level.packs:
			if int(pk.room) in rooms and room < 0:
				cell = pk.c
				room = int(pk.room)
	if room < 0:
		return
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if not en.dead and not en.boss and lr.room_at(en.position) == room:
			en.remove_from_group("enemies")
			en.queue_free()
	miniboss = MiniBoss.make_mb(id)
	miniboss.poster_on = true
	world.spawn_enemy(miniboss, lr.cell_floor(cell), 900, true, game.rng.stream("doors").randi())
	if world.navi_run:
		world.navi_run.mini_boss_in(room)  # витки: no Навьи пятна in the Хозяин's arena
	_note("mini-boss %s waits in room %d" % [id, room])

## A Хозяин fell: the first kill seals it on the save at once (MetaState.hosts,
## story flags), the trophy lies where it fell.
func _on_mb_killed(e: MiniBoss) -> void:
	var meta: MetaState = game.meta
	var first := not e.mb_id in meta.hosts
	var choice := TrophyRules.choice_open(meta.hosts, int((_mb_tbl().get("reward", {}) as Dictionary).get("hosts_n", 5)))
	if first:
		meta.hosts.append(e.mb_id)
		meta.story.flags["host_" + e.mb_id] = true
		if TrophyRules.choice_open(meta.hosts, int((_mb_tbl().get("reward", {}) as Dictionary).get("hosts_n", 5))):
			meta.story.flags["hosts_all"] = true
		run.reward["first"] = true
		game.write_save()
	var tp := TrophyPickup.new()
	tp.director = self
	tp.world = world
	tp.mb_id = e.mb_id
	tp.choice = choice and not first
	tp.position = Vector2(e.position.x, e.ground())
	world.add_child(tp)
	_note("mini-boss %s killed%s: trophy laid%s" % [e.mb_id, " (first: sealed)" if first else "", " with the заветный choice" if tp.choice else ""])

## Ждан picked up the trophy of `id` (`zavet`: the «заветный» one).
func take_trophy(id: String, zavet: bool) -> void:
	if not TrophyRules.held_entry(run.trophies, id).is_empty():
		return
	run.trophies.append({ "id": id, "zavet": zavet })
	var tr: Dictionary = MiniBossRules.row(_mb_tbl(), id).get("trophy", {})
	_say("«%s»\n%s" % [tr.get("name", ""), tr.get("pickup", "")])
	_note("trophy taken: %s%s" % [id, " (заветный)" if zavet else ""])

## «Хозяйская доля» at the trail's shrine: embers × embers_mult (+ the first-kill
## bonus) and the location resource; the Голодная доля curse does not touch it.
func _mb_share() -> void:
	var cfg: Dictionary = _mb_tbl().get("reward", {})
	var r := TrophyRules.reward(bool(run.reward.get("first", false)), cfg, Difficulty.embers_mult())
	run.embers += int(r.embers)
	run.add_res(String(_loc().get("res", "gears")), int(r.res))
	_say("Хозяйская доля: +%d углей, +%d %s" % [int(r.embers), int(r.res), _loc().get("res_name", "")])
	_note("mini-boss share: +%d embers, +%d res" % [int(r.embers), int(r.res)])
# ---------------- Найденные NPC (rescue.json, owner 2026-12-01) ----------------

## At a shrine of a real run: when an NPC of rescue.json waits at this room of
## this land (RescueRules.due), marks them found (saved with the run) and shows
## their MeetingScreen; taking its option goes on to the shrine's reward.
## False (nothing shown) when no NPC is due or the rule is off.
func _rescue() -> bool:
	if not RescueRules.enforce or run == null or run.stage != "room" or game.meta == null:
		return false
	var t := RescueRules.table()
	var id := RescueRules.due(String(_loc().get("land", "")), run.room_k, game.meta.story.flags, game.meta.runs, [], t)
	if id == "":
		return false
	RescueRules.mark_found(id, game.meta.story, t)
	var ev := RescueRules.event_of(id, t)
	var scr := MeetingScreen.new()
	scr.event = ev
	scr.embers = run.embers
	scr.chosen.connect(func(i: int) -> void:
		screen = null
		var opts: Array = ev.get("options", [])
		var line := String((opts[i] as Dictionary).get("out", "")) if i >= 0 and i < opts.size() else ""
		if line != "":
			_say(line)
		_note("rescue %s: sent to the Застава" % id)
		_collect_reward.call_deferred())
	_note("rescue %s opened at %s room %d" % [id, String(_loc().get("land", "")), run.room_k])
	_show(scr)
	return true

# ---------------- «Встреча» (redesign-plan У-11, БС-5) and the hero's voice (Н-5) ----------------

func _meet_tbl() -> Dictionary:
	return Tune.table("meetings")

## A fork showed a meeting door: no other one in this location.
func _note_meet(infos: Array[Dictionary]) -> void:
	if infos.any(func(d: Dictionary) -> bool: return d.type == MeetingRules.TYPE) and not run.tier in run.meet_tiers:
		run.meet_tiers.append(run.tier)

## The shrine behind a meeting door: draws an event (MeetingRules.pick) and
## opens its MeetingScreen; with no event left it falls back to plain loot.
func _meet() -> void:
	var tbl := _meet_tbl()
	var id := MeetingRules.pick(game.rng.stream("meet"), tbl, run.tier, MeetingRules.freed_ids(game.meta.story.flags), run.met)
	if id == "":
		_give_loot()
		_reward_done("loot")
		return
	run.met.append(id)
	var ev: Dictionary = (tbl.get("events", {}) as Dictionary).get(id, {})
	var scr := MeetingScreen.new()
	scr.event = ev
	scr.embers = run.embers
	scr.chosen.connect(func(i: int) -> void:
		screen = null
		_meet_apply.call_deferred(id, (ev.options as Array)[i]))
	_note("meeting %s opened" % id)
	_show(scr)

## Applies option `opt` of event `id`: numbers first, then the actions (rune
## offer, weapon drop, curse, cleanse) through their own systems.
func _meet_apply(id: String, opt: Dictionary) -> void:
	var res := MeetingRules.resolve(opt, game.rng.stream("meet").randf())
	var p := world.player
	var d := MeetingRules.deltas(res.effects, p.hp, run.max_hp)
	p.hp += float(d.hp)
	run.hp = p.hp
	run.embers = MeetingRules.embers_after(run.embers, int(d.embers))
	if int(d.res) != 0:
		run.add_res(String(_loc().get("res", "gears")), int(d.res))
	if float(d.charge) > 0.0 and p.amulet:
		p.amulet.add_flat(float(d.charge))
	var rune := false
	for a: String in d.actions:
		match a:
			"arms":
				drop_from("door", p.position)
			"curse":
				if run.curse.is_empty():
					var cid := CrossroadsRules.pick_curse(game.rng.stream("meet"), _cross_tbl())
					if cid != "":
						run.curse = CrossroadsRules.start_curse(cid, CrossroadsRules.door_cfg(_cross_tbl()))
						_apply_fate()
			"cleanse":
				run.curse = {}
				_apply_fate()
			"rune":
				rune = not _unl.gods.is_empty()
	var line := String(res.text)
	if not run.curse.is_empty() and "curse" in d.actions:
		line += " Недоля: «%s»." % String(((_cross_tbl().get("curses", {}) as Dictionary).get(String(run.curse.id), {}) as Dictionary).get("name", ""))
	_say(line)
	_note("meeting %s: %s (hp %+d, embers %+d, res %+d, charge %+d, %s)" % [id, opt.get("label", ""), int(d.hp), int(d.embers), int(d.res), int(d.charge), d.actions])
	if rune:
		var gods: Array = _unl.gods
		_offer(String(gods[game.rng.stream("meet").randi_range(0, gods.size() - 1)]), func() -> void: _reward_done(MeetingRules.TYPE))
		return
	_bark.call_deferred("meet")
	_reward_done(MeetingRules.TYPE)

## Н-5 bark bank (barks.json).
func _barks() -> Dictionary:
	return Tune.table("barks")

## Time (ms) of the last bark and the lines said lately.
static var _bark_ms: int = -1000000
static var _bark_recent: Array = []
## Own generator: barks never move a seeded run stream.
var _bark_rng := RandomNumberGenerator.new()

## Н-5: the hero says a line of `moment` when the bark cooldown passed and the
## moment's chance rolls; HeroBark keeps its own cooldown and stays quiet in a fight.
func _bark(moment: String) -> void:
	if world == null or world.player == null or not is_instance_valid(world.player):
		return
	var bank := _barks()
	var now := Time.get_ticks_msec()
	if not BarkRules.cooled(now, _bark_ms, float(bank.get("cooldown_s", 40.0))) or _bark_rng.randf() >= BarkRules.chance(bank, moment):
		return
	var line := BarkRules.pick(bank, moment, game.meta.story.flags.has("hero_named"), _bark_recent, _bark_rng.randf())
	if line == "" or HeroBark.say(world, line) == null:
		return
	_bark_ms = now
	_bark_recent = BarkRules.remember(_bark_recent, line, int(bank.get("recent_keep", 6)))
	_note("bark %s: %s" % [moment, line])

## The mini-boss door rule of this location (MiniBossRules.door_ok). In a
## release build a mini-boss without its drawn sheet is skipped, with a
## warning in the log (art-director TZ VD-02).
func _mb_door_ok() -> bool:
	var land := String(_loc().get("land", ""))
	var release := not OS.is_debug_build()
	var ok := MiniBossRules.door_ok(_mb_tbl(), run.tier, run.mb_tiers, land, release)
	if not ok and release and MiniBossRules.door_ok(_mb_tbl(), run.tier, run.mb_tiers, land, false):
		push_warning("mini-boss %s has no drawn sheet: left out of the release pool" % MiniBossRules.id_here(_mb_tbl(), run.tier, land))
	return ok
