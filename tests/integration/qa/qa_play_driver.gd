## QA play driver (Integration, tests/integration/qa/, gate: BLOCKING evidence for
## the first-play QA pass, qa-report-2026-11-27). Plays the DEFAULT game (the
## real main.tscn with no check flags, so the RunDirector run mode) by injecting
## real InputEventKey events (keycode + physical_keycode) — the same path a
## keyboard takes: InputMap actions for the hero, _unhandled_input for screens.
## Holds right, chases and strikes enemies, jumps, dashes, uses the Flare, walks
## to the reward and through doors, picks cards on screens, survives death.
## Logs anomalies as "ANOMALY <kind>": STUCK (hero x moved < 4 px in 10 s of
## game time outside screens), NO_DOORS (room clear but no doors 8 s later),
## ENEMY_OOB, HERO_FALL, HERO_OOB, HP_NAN, UNREACHABLE (target enemy took no
## damage for 30 s), ROOM_SLOW (fight > 60 s; after 90 s the rest is killed and
## ASSIST is logged), SCREEN_SNAP (a choice screen closed < 0.3 s after opening).
## Run: godot --path . --fixed-fps 60 res://tests/integration/qa/qa_play.tscn
##        -- --fresh --save=user://qa_play_save.json --seed=<n> --qa-out=<dir>
## Writes <dir>/qa-play-log.txt and screenshots; quits after --qa-seconds=
## (default 180) of unpaused game time.
extends Node

var out_dir: String = "/tmp/claude-0/qa/play"
var game_seconds: float = 180.0
var world: World
var d: RunDirector
var rng := RandomNumberGenerator.new()
var _log: PackedStringArray = []
var _held: Dictionary = {}
var _queue: Array = []  # [frame, keycode, pressed]
var _frame: int = 0
var _game_frames: int = 0
var _anom: Dictionary = {}
var _shots: int = 0
var _last_x: float = 0.0
var _last_x_frame: int = 0
var _phase_frame: int = 0
var _last_phase: String = ""
var _clear_seen_frame: int = -1
var _room_frame: int = 0
var _room_name: String = ""
var _target: Enemy = null
var _target_hp: float = 0.0
var _target_frame: int = 0
var _door_pick: int = -1
var _screen: Control = null
var _screen_frame: int = 0
var _screen_acted: bool = false
var _next_dash: int = 120
var _rooms: int = 0
var _deaths: int = 0
var _runs: int = 1
var _assist_done: bool = false
var _block_frame: int = 0
var _counts: Dictionary = {}
var _done: bool = false
## Graph level (phase "level"): the objective point, its name, and progress toward it.
var _goal: Vector2 = Vector2.INF
var _goal_name: String = ""
var _goal_best: float = INF
var _goal_frame: int = 0
var _goal_set_frame: int = 0
var _trail_pick: Dictionary = {}
## --qa-mash: tap J every 9 frames even while a screen is open (a player mashing attack).
var mash: bool = false
## --qa-facetank: in a boss lair, walk up to the boss and spam attack, with no
## dodge, dash, jump or flare (the "stand next to it and mash" tactic). With
## --qa-god the hero cannot die, so a facetank_dead event marks the moment the
## fight's damage taken reached the hero's max hp (an honest hero dies there).
var facetank: bool = false
var _ft_dead: bool = false
## --qa-god: the hero's hp is topped up every frame (finds progression bugs past
## balance walls; damage still lands, so hurt paths run). Logged in the summary.
var god: bool = false
## --qa-nav: walk the graph levels with QaNav (jump physics path finder) instead of
## "walk toward x"; NAV_ASSIST only after 40 s without progress or with no path.
var nav_on: bool = false
var nav: QaNav = null
var _nav_level: int = -1
var _nav_fail_spots: Array = []
var _max_tier: int = 0
var _boss_kills: Array[String] = []
var _wins: int = 0
## Balance telemetry (balance pass 5): per run and tier {dmg, hp_lair, max_lair,
## lair_s, boss_s, boss, surica, forge, levels, t_in, t_out, died}; written to
## <dir>/qa-balance.json. Damage is counted before the god top-up.
var _bal: Array = []
var _bal_hp: float = -1.0
var _bal_lair_frame: int = -1
var _seed: int = 0
## --qa-honest (qa-lead QA-01): no god, no hidden help — every assist is logged
## as ANOMALY ASSIST_NEEDED and the run is marked assist=true (not a live run).
var honest: bool = false
## Shared run log (qa-lead.md «Общий контракт лога», schema 1): one JSON object
## per line in <dir>/run-log.jsonl. Events: run_start, room_end, lair_enter,
## boss_end, death, run_end, cycle, anomaly, assist.
var _jl: PackedStringArray = []
var _build_hash: String = ""
var _run_assist: bool = false
var _run_start_frame: int = 0
var _room_rec: Dictionary = {}
var _frame_ms: Array[float] = []
var _calls_max: int = 0
var _sig_player: Player = null
var _hits3: Array = []  # [game frame, amount]
var _wind_start: Dictionary = {}  # enemy instance id -> game frame its wind-up began
var _boss_rec: Dictionary = {}
## Boss pace 2026-12-02: mini-boss fights by instance id {kind, f0, winds, st,
## taken, node}; a mini_end event is written when the mini-boss dies.
var _mini_rec: Dictionary = {}
var _death_frame: int = -1
var _death_ms: int = -1
## Pass 6: --qa-dodge rolls away from a wind-up DODGE_REACT frames after it
## starts (a human's ~250 ms), at most once every DODGE_CD frames.
var dodge: bool = false
const DODGE_REACT: int = 15
const DODGE_CD: int = 40
const DODGE_RANGE: float = 300.0
var _dodge_frame: int = -1000
var _dodge_until: int = -1
var _dodge_dir: int = 0
var _dodges: int = 0
## Pass 6: off-graph unstick (the hero wedged on a ledge corner with no nav
## node): back off and jump, as a player would; not an assist.
var _wig_x: float = 0.0
var _wig_frame: int = 0
var _wig_until: int = -1
var _wig_dir: int = 0
var _wiggles: int = 0
var _hop_until: int = -1000
var _hop_dir: int = 0
var _hops: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var s := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qa-out="):
			out_dir = a.trim_prefix("--qa-out=")
		elif a.begins_with("--seed="):
			s = int(a.trim_prefix("--seed="))
		elif a == "--qa-nav":
			nav_on = true
		elif a == "--qa-god":
			god = true
		elif a == "--qa-mash":
			mash = true
		elif a == "--qa-facetank":
			facetank = true
		elif a == "--qa-honest":
			honest = true
		elif a == "--qa-dodge":
			dodge = true
		elif a.begins_with("--qa-seconds="):
			game_seconds = float(a.trim_prefix("--qa-seconds="))
	rng.seed = s * 31 + 7
	DirAccess.make_dir_recursive_absolute(out_dir)
	world = (load("res://scenes/main.tscn") as PackedScene).instantiate() as World
	add_child(world)
	d = world.director
	if d == null:
		_note("FATAL no RunDirector: the default game did not start run mode")
		_finish()
		return
	d.noted.connect(_on_run_note)
	d.room_started.connect(_on_room)
	if honest:
		god = false
	_seed = s
	var gh: Array = []
	OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "--short", "HEAD"], gh)
	_build_hash = String(gh[0]).strip_edges() if gh.size() > 0 else ""
	_note("qa play seed %d, %d s of game time, god %s, nav %s, honest %s" % [s, int(game_seconds), god, nav_on, honest])
	_jl_run_start()
	if nav_on and not FileAccess.file_exists("/tmp/reach_sim"):
		OS.execute("bash", ["-c", "gcc -O2 -o /tmp/reach_sim %s -lm" % ProjectSettings.globalize_path("res://tools/qa/reach_sim.c")])

## The telemetry row of this run's tier (made on first use).
func _bal_row() -> Dictionary:
	var tier := d.run.tier if d and d.run else 0
	for r: Dictionary in _bal:
		if int(r.run) == _runs and int(r.tier) == tier:
			return r
	var r := { "run": _runs, "tier": tier, "dmg": 0.0, "hp_lair": -1.0, "max_lair": -1.0, "lair_s": -1.0, "boss_s": -1.0,
		"boss": "", "surica": 0, "forge": 0, "levels": {}, "t_in": _game_frames / 60.0, "t_out": -1.0, "died": false, "dmg_out": {}, "weapon": {} }
	_bal.append(r)
	return r

## Combat-slot rune levels of the build now ({slot: level}).
func _bal_levels() -> Dictionary:
	var out := {}
	if d and d.build:
		for sl: String in ["strike", "dash", "flare", "aura"]:
			var id := String(d.build.slots.get(sl, ""))
			if id != "":
				out[sl] = d.build.level(id)
	return out

func _bal_track(p: Player) -> void:
	if d.run == null:
		return
	if _bal_hp >= 0.0 and p.hp < _bal_hp:
		var r := _bal_row()
		r.dmg = float(r.dmg) + (_bal_hp - p.hp)
	_bal_hp = p.hp

## Pass 7: damage the hero deals, by Hit kind (the bot-vs-model build gap).
var _boss_dmg: Dictionary = {}
var _boss_hp: float = 0.0
## Strike blows on the boss: count, damage as the hero made it, and as it landed
## (the build gap split into blows a second, hero-side and boss-side multipliers).
var _boss_strike: Dictionary = {}

func _hook_damage() -> void:
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and not e.has_meta("qa_dmg_hook"):
			e.set_meta("qa_dmg_hook", true)
			e.damaged.connect(_on_enemy_damaged)

func _on_enemy_damaged(e: Enemy, amount: float, hit: Hit) -> void:
	# Count only the hp the hit removed: a killing blow emits its whole damage (a
	# lore finish emits twice the hp left), which made a last blow look like 100 % STRIKE.
	if e.hp < 0.0:
		amount = maxf(0.0, amount + e.hp)
	var k: String = Hit.Kind.keys()[hit.kind] if hit else "?"
	if hit and hit.tag != "":
		k += ":" + hit.tag
	if hit and hit.kind == Hit.Kind.STRIKE and world.player and world.player.weapon:
		k = "STRIKE:" + world.player.weapon.id
	if d and d.run:
		var row := _bal_row()
		var dout: Dictionary = row.get("dmg_out", {})
		dout[k] = float(dout.get(k, 0.0)) + amount
		row["dmg_out"] = dout
		row["weapon"] = _weapon_info()
	if e is LairBoss and not _boss_rec.is_empty():
		_boss_dmg[k] = float(_boss_dmg.get(k, 0.0)) + amount
		_boss_hp = maxf(_boss_hp, e.max_hp)
		if hit and hit.kind == Hit.Kind.STRIKE and amount > 0.0:
			_boss_strike["n"] = int(_boss_strike.get("n", 0)) + 1
			_boss_strike["made"] = float(_boss_strike.get("made", 0.0)) + hit.dmg
			_boss_strike["landed"] = float(_boss_strike.get("landed", 0.0)) + amount
			if bool(hit.mods.get("crit", false)):
				_boss_strike["crit_n"] = int(_boss_strike.get("crit_n", 0)) + 1
			if hit.finisher:
				_boss_strike["fin_n"] = int(_boss_strike.get("fin_n", 0)) + 1
			_boss_strike["weak"] = e.weak_mult

func _weapon_info() -> Dictionary:
	var p := world.player if world else null
	if p == null or p.weapon == null:
		return {}
	return { "id": p.weapon.id, "q": p.weapon.q, "affix": p.weapon.affix, "dmg_mult": p.weapon.dmg_mult(), "quality_mult": p.weapon.quality_mult() }

func _on_run_note(t: String) -> void:
	_log.append("  [run] " + t)
	if t.begins_with("boss ") and t.contains(" killed") and d.run:
		if not _boss_rec.is_empty():
			var fr := maxi(1, int(_boss_rec.frames))
			_jl_ev("boss_end", { "boss": t.get_slice(" ", 1), "fight_ms": roundi((_game_frames - int(_boss_rec.f0)) * 1000.0 / 60.0),
				"boss_uptime": float(_boss_rec.reach_f) / fr, "phase_reached": int(_boss_rec.phase), "loc": d.run.tier,
				"ward_ms": roundi(int(_boss_rec.ward_f) * 1000.0 / 60.0), "phase_ms": (_boss_rec.phase_ms as Array).duplicate(),
				"hp_out": world.player.hp if world.player else -1.0, "assist": _run_assist, "fight_assist": _assist_n > int(_boss_rec.get("a0", 0)),
				"dmg_src": _boss_dmg.duplicate(), "boss_hp": _boss_hp, "weapon": _weapon_info(), "runes": _bal_levels(),
				"strike": _boss_strike.duplicate(), "strike_base": Tune.f("strike_dmg"),
				"hurt_by": (_boss_rec.get("hurt_by", {}) as Dictionary).duplicate(),
				"taken": float(_room_rec.get("dmg", 0.0)), "max_hp": d.run.max_hp, "facetank": facetank,
				"winds": int(_boss_rec.get("winds", 0)), "moves": int(_boss_rec.get("moves", 0)) })
			_boss_dmg = {}
			_boss_strike = {}
			_boss_hp = 0.0
			_boss_rec = {}
		var r := _bal_row()
		r.boss = t.get_slice(" ", 1)
		if _bal_lair_frame >= 0:
			r.boss_s = (_game_frames - _bal_lair_frame) / 60.0
		r.t_out = _game_frames / 60.0
	if t.begins_with("boss ") and t.contains(" killed"):
		_boss_kills.append(t.get_slice(" ", 1))
		_note("PROGRESS boss %s down (tier %d)" % [t.get_slice(" ", 1), d.run.tier if d.run else 0])
		_shot("boss-%02d-%s.png" % [_boss_kills.size(), t.get_slice(" ", 1)])
	elif t.begins_with("win:"):
		_wins += 1
		_note("PROGRESS WIN #%d" % _wins)
	elif t.begins_with("enter level tier "):
		var tr := int(t.get_slice(" ", 3))
		if tr > _max_tier:
			_max_tier = tr
			_note("PROGRESS reached tier %d" % tr)
			_shot("tier-%d.png" % tr)

func _note(t: String) -> void:
	_log.append("[%6.1fs] %s" % [_game_frames / 60.0, t])
	print("[qa-play] ", t)

func _anomaly(kind: String, t: String, shot: bool = true) -> void:
	_counts[kind] = int(_counts.get(kind, 0)) + 1
	_note("ANOMALY %s: %s" % [kind, t])
	_jl_ev("anomaly", { "kind": kind, "text": t })
	if shot and int(_anom.get(kind, 0)) < 3:
		_anom[kind] = int(_anom.get(kind, 0)) + 1
		_shot("anom-%s-%d.png" % [kind.to_lower(), _anom[kind]])

func _shot(file: String) -> void:
	if _shots > 40 or DisplayServer.get_name() == "headless":  # headless: numbers only
		return
	_shots += 1
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot " + file)

func _key(code: int, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code as Key
	e.physical_keycode = code as Key
	e.pressed = pressed
	Input.parse_input_event(e)

func _hold(code: int, on: bool) -> void:
	if bool(_held.get(code, false)) == on:
		return
	_held[code] = on
	_key(code, on)

func _release_all() -> void:
	for c: int in _held.keys():
		_hold(c, false)

func _tap(code: int, at: int = 0) -> void:
	_queue.append([_frame + at, code, true])
	_queue.append([_frame + at + 3, code, false])

func _on_room(stage: String, k: int) -> void:
	_rooms += 1
	_jl_room_end()
	if stage == "base":
		_jl_cycle()
	_room_rec = { "loc": d.run.tier if d.run else 0, "room_k": k, "stage": stage, "f0": _game_frames,
		"hp_in": world.player.hp if world.player else -1.0, "kills0": d.run.kills if d.run else 0, "dmg": 0.0,
		"hh0": _run_int("hero_hits"), "uh0": _run_int("unseen_hits"),
		"dg0": _dodges, "wg0": _wiggles, "hp0": _hops }
	_frame_ms.clear()
	_calls_max = 0
	if stage == "lair" and d.run and world.player:
		_boss_dmg = {}  # a fight the hero died in never reached boss_end
		_boss_strike = {}
		_boss_hp = 0.0
		_boss_rec = { "boss": String(d._loc().get("boss", "")), "f0": _game_frames, "a0": _assist_n, "reach_f": 0, "frames": 0, "phase": 1, "ward_f": 0, "phase_ms": [] }
		_jl_ev("lair_enter", { "boss": _boss_rec.boss, "hp_in": world.player.hp, "max_hp": d.run.max_hp, "runes": _bal_levels(), "loc": d.run.tier })
	if stage == "lair" and d.run and world.player:
		var r := _bal_row()
		r.hp_lair = world.player.hp
		r.max_lair = d.run.max_hp
		r.lair_s = _game_frames / 60.0 - float(r.t_in)
		r.levels = _bal_levels()
		_bal_lair_frame = _game_frames
	elif stage != "lair":
		_bal_lair_frame = -1
	_room_frame = _game_frames
	_room_name = "%s t%d k%d" % [stage, d.run.tier if d.run else 0, k]
	_assist_done = false
	_ft_dead = false
	_trail_pick.clear()  # a new level has its own forks (a stale pick indexed past them)
	_clear_seen_frame = -1
	_door_pick = -1
	_target = null
	if _rooms <= 6 or stage != "room":
		_shot("room-%02d-%s.png" % [_rooms, stage])

func _physics_process(_dt: float) -> void:
	if _done:
		return
	_frame += 1
	if _frame % 30 == 0:
		_hook_damage()
	if _frame % 600 == 0:
		_note("heartbeat: frame %d, game %.0f s, phase %s, rooms %d, deaths %d, paused %s, screen %s, ui %s" % [_frame, _game_frames / 60.0,
			d.phase if d else "-", _rooms, _deaths, get_tree().paused, d.screen if d else null, _ui_names()])
		if d and d.phase in ["level", "fight"] and world.player:
			var t := _nearest(world.player)
			_note("  hero (%d,%d) goal %s (%d,%d); nearest %s" % [world.player.position.x, world.player.position.y, _goal_name, _goal.x if _goal != Vector2.INF else -1.0, _goal.y if _goal != Vector2.INF else -1.0,
				"%s (%d,%d) hp %d st %s" % [t.kind_id, t.position.x, t.position.y, t.hp, t.st] if t else "-"])
		_flush()
	for q in _queue.duplicate():
		if int(q[0]) <= _frame:
			_key(int(q[1]), bool(q[2]))
			_queue.erase(q)
	if d == null:
		return
	var paused := get_tree().paused
	# The prologue / story boxes of a fresh save (no RunDirector screen): confirm
	# them and press «Пропустить» like a player would (the bot hung here, review P0-7).
	if _story_open():
		_release_all()
		if _frame % 40 == 0:
			_tap(KEY_ENTER)
			_tap(KEY_E, 12)
		if _frame % 600 == 0:
			_note("story scene / prologue running%s" % _story_detail())
		return
	_track_screen()
	# pass 6: a pause menu over the base (opened by a stray key under a base
	# menu) has no screen slot: close it like a player, with Esc
	if paused and _screen == null and not get_tree().root.find_children("*", "PauseMenu", true, false).is_empty():
		_release_all()
		if _frame % 60 == 0:
			_tap(KEY_ESCAPE)
		if int(_counts.get("pause_menu_closed", 0)) == 0 or _frame % 600 == 0:
			_counts["pause_menu_closed"] = int(_counts.get("pause_menu_closed", 0)) + 1
			_note("pause menu open: Esc")
		return
	if paused or d.screen != null:
		if mash and _frame % 9 == 0:
			_tap(KEY_J)
			return
		_drive_screen()
		return
	_game_frames += 1
	if _game_frames >= int(game_seconds * 60.0):
		_finish()
		return
	var p := world.player
	if p == null or not is_instance_valid(p):
		return
	_bal_track(p)
	if god and p.hp > 0.0:
		p.hp = maxf(p.hp, (d.run.max_hp if d.run else Tune.f("player_hp")))
		_bal_hp = p.hp
	_checks(p)
	_jl_tick(p)
	match d.phase:
		"fight":
			_fight(p)
		"reward":
			_release_all()
			if d.orb:
				_walk_to(p, d.orb.position.x)
		"doors":
			_doors(p)
		"level":
			_level(p)
		"base":
			_base(p)
		"dead", "summary":
			_release_all()

## Class names of what sits on the world's canvas layers (heartbeat).
func _ui_names() -> String:
	var out: PackedStringArray = []
	for c in world.get_children():
		if c is CanvasLayer:
			for g in c.get_children():
				if g is Control and (g as Control).visible:
					var sc: Script = g.get_script()
					out.append(sc.resource_path.get_file() if sc else g.get_class())
	return ",".join(out)

## True while the prologue or a story box / card is up (outside RunDirector.screen).
## What the open story box shows (diagnostic for a bot stuck in a scene).
func _story_detail() -> String:
	var out := ""
	for n in get_tree().root.find_children("*", "DialogueBox", true, false):
		var b := n as DialogueBox
		out += " | box %s '%s' opts %s locked %s vis %s" % [b.get_path(), b.text.left(40), b.options, b.input.locked() if b.input else "?", b.is_visible_in_tree()]
	for n in get_tree().root.find_children("*", "StoryCaption", true, false):
		out += " | caption %s" % n.get_path()
	return out

func _story_open() -> bool:
	if d.screen != null:
		return false
	for c in world.get_children():
		if c is Prologue:
			return true
		if c is CanvasLayer:
			for g in c.get_children():
				if g is DialogueBox or g is StoryCard:
					return true
	return false

func _track_screen() -> void:
	var s: Control = d.screen
	if s == null:
		for c in world.get_children():
			if c is CanvasLayer:
				for g in c.get_children():
					if g is RunSummaryScreen or g is DifficultyChoiceScreen or g is ShopScreen:
						s = g
	if s != _screen:
		if _screen != null and _frame - _screen_frame < 18:
			_anomaly("SCREEN_SNAP", "%s closed %d frames after opening" % [_screen.get_class(), _frame - _screen_frame], false)
		if s != null:
			_note("screen opened: %s" % _screen_name(s))
			if d.run and s is RuneOfferScreen:
				var mo := (s as RuneOfferScreen).mode
				if mo == "surica" or mo == "forge":
					var br := _bal_row()
					br[mo] = int(br[mo]) + 1
			_release_all()
			if int(_counts.get("screen_" + _screen_name(s), 0)) < 1:
				_counts["screen_" + _screen_name(s)] = 1
				_shot("screen-%s.png" % _screen_name(s).to_lower())
		_screen = s
		_screen_frame = _frame
		_screen_acted = false

func _screen_name(s: Control) -> String:
	if s is RuneOfferScreen:
		return "RuneOffer_" + (s as RuneOfferScreen).mode
	if s is GodChoiceScreen:
		return "GodChoice"
	if s is RunSummaryScreen:
		return "RunSummary"
	if s is DifficultyChoiceScreen:
		return "DifficultyChoice"
	return s.get_class()

func _drive_screen() -> void:
	if _screen == null or _screen_acted or _frame - _screen_frame < 40:
		if _screen != null and _frame - _screen_frame > 600:
			_anomaly("SCREEN_HANG", "%s did not close after 10 s of input" % _screen_name(_screen))
			_screen_frame = _frame
			_screen_acted = false
			_tap(KEY_ESCAPE)  # pass 6: a base menu the bot does not know closes on Esc
		return
	_screen_acted = true
	if _screen is ShopScreen:  # pass 6: the bot walked into a base shop and sat paused in it
		_tap(KEY_ESCAPE)
		_queue.append([_frame + 60, KEY_ESCAPE, true])
		_queue.append([_frame + 63, KEY_ESCAPE, false])
		return
	if _screen is DifficultyChoiceScreen:  # a fresh save asks first (the bot hung here)
		_tap(KEY_ENTER)
		_queue.append([_frame + 120, KEY_ENTER, true])
		_queue.append([_frame + 123, KEY_ENTER, false])
		return
	if _screen is RunSummaryScreen:
		_jl_room_end()
		_jl_ev("run_end", { "outcome": ("abort" if _aborting else "death") if _death_frame >= _run_start_frame else "win",
			"rooms": d.run.rooms_cleared if d.run else -1, "kills": d.run.kills if d.run else -1, "embers": d.run.embers if d.run else -1,
			"loc": d.run.tier if d.run else 0, "run_ms": roundi((_game_frames - _run_start_frame) * 1000.0 / 60.0),
			"summary_matches_stats": _summary_matches(), "god": god, "assist": _run_assist,
			"hero_hits": _run_int("hero_hits"), "unseen_hits": _run_int("unseen_hits") })
		_deaths += 1
		if d.run:
			_bal_row().died = true
		_bal_hp = -1.0
		_note("summary: " + " | ".join((_screen as RunSummaryScreen).lines()))
		_tap(KEY_ENTER)
		_runs += 1
		_death_ms = Time.get_ticks_msec()
		_jl_run_start()
		return
	match rng.randi_range(0, 3):
		0:
			_tap(KEY_1 + rng.randi_range(0, 2))
		1:
			_tap(KEY_RIGHT)
			_tap(KEY_ENTER, 6)
		2:
			_tap(KEY_A)
			_tap(KEY_J, 6)
		_:
			_tap(KEY_SPACE)
	# Retry if the first input did nothing (e.g. a digit above the card count).
	_queue.append([_frame + 120, KEY_ENTER, true])
	_queue.append([_frame + 123, KEY_ENTER, false])

func _walk_to(p: Player, x: float) -> void:
	var dx := x - p.position.x
	_hold(KEY_D, dx > 12.0)
	_hold(KEY_A, dx < -12.0)
	_unstick(p)

func _unstick(p: Player) -> void:
	if (_held.get(KEY_D, false) or _held.get(KEY_A, false)) and absf(p.velocity.x) < 5.0 and _frame - _block_frame > 30:
		_block_frame = _frame
		_tap(KEY_SPACE)

func _nearest(p: Player) -> Enemy:
	var best: Enemy = null
	var bd := INF
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e.dead or not is_instance_valid(e) or e.prop:  # berry bushes are no foes
			continue
		# pass 6: a body outside the room bounds (a head beyond the view edge, a
		# summon still flying in) is no target: the bot pressed into the wall
		if world.level_room == null and world.room and (e.center().x < 0.0 or e.center().x > float(world.room.layout.w)):
			continue
		var dd := _aim(e).distance_to(p.position)
		if dd < bd:
			bd = dd
			best = e
	return best

## A kneeling boss waits for its finisher: fetch the folk weapon from its cache,
## then press E next to the boss (the bot sat in the lair forever, pass 5).
## True while a finisher waits (the fight logic is skipped).
## Where a waiting finisher sends the hero: the cache while the weapon is
## not fetched, else the kneeling boss. INF when no finisher waits.
func _finisher_target() -> Vector2:
	for n in get_tree().get_nodes_in_group(BossFinisher.GROUP):
		var f := n as BossFinisher
		if f == null or not is_instance_valid(f) or f.state != "wait":
			continue
		# a finisher that 60 s of trying did not reach is logged and left
		if not f.has_meta("qa_seen"):
			f.set_meta("qa_seen", _game_frames)
		if _game_frames - int(f.get_meta("qa_seen")) > 3600:
			if not f.has_meta("qa_left"):
				f.set_meta("qa_left", true)
				_anomaly("FINISHER_UNREACHED", "kneeling %s at (%d,%d) not finished in 60 s" % [String(f.boss.boss_id) if f.boss and is_instance_valid(f.boss) else "?", f.position.x, f.position.y])
			continue
		var at: Vector2 = f.boss.position if f.boss and is_instance_valid(f.boss) else f.position
		if not f.has_item() and f.boss and is_instance_valid(f.boss) and f.boss.cache and is_instance_valid(f.boss.cache):
			at = f.boss.cache.position
		return at
	return Vector2.INF

func _finisher_has_item() -> bool:
	for n in get_tree().get_nodes_in_group(BossFinisher.GROUP):
		var f := n as BossFinisher
		if f != null and is_instance_valid(f) and f.state == "wait":
			return f.has_item()
	return false

func _finisher(p: Player) -> bool:
	var at := _finisher_target()
	if at == Vector2.INF:
		return false
	# pass 6: in a level a far kneeling mini-boss is a nav goal (_level_goal),
	# not a straight walk that runs the hero into walls
	if d.phase == "level" and p.position.distance_to(at) > 250.0:
		return false
	_walk_to(p, at.x)
	var under := absf(p.position.x - at.x) < 120.0 and at.y > p.position.y + 60.0
	_hold(KEY_S, under)
	# pass 6: the cache can sit on a ledge over the hero: jump up to it
	if absf(p.position.x - at.x) < 120.0 and at.y < p.position.y - 60.0 and p.is_on_floor() and _frame % 30 == 0:
		_tap(KEY_SPACE)
		_hold(KEY_D, at.x > p.position.x)
		_hold(KEY_A, at.x < p.position.x)
	# pass 6: or under the hero's platform: drop through it (S + jump)
	elif under and p.is_on_floor() and _frame % 30 == 0:
		_tap(KEY_SPACE)
	elif absf(p.position.x - at.x) < 80.0 and _frame % 30 == 0:
		_release_all()
		_tap(KEY_E)
	if _frame % 600 == 0:
		_note("finisher wait: hero (%d,%d) target (%d,%d) item %s" % [p.position.x, p.position.y, at.x, at.y, _finisher_has_item()])
	if int(_counts.get("finisher_note", 0)) < 1:
		_counts["finisher_note"] = 1
		_note("finisher: fetching the weapon and finishing the boss")
	return true

func _fight(p: Player) -> void:
	if _finisher(p):
		return
	var e := _nearest(p)
	if facetank and world.room and bool(world.room.layout.get("lair", false)):
		_facetank(p, e)
		return
	var fight_s := (_game_frames - _room_frame) / 60.0
	if d.phase == "level":
		pass
	elif fight_s > (Q_LAIR_ASSIST_S if _in_lair() else 90.0) and not _assist_done:
		_assist_done = true
		_assist_mark("room fight > 90 s in %s" % _room_name)
		_note("ASSIST: killing the rest after 90 s in %s (%d alive)" % [_room_name, d.alive_enemies()])
		for x: Enemy in get_tree().get_nodes_in_group("enemies"):
			if not x.dead:
				_note("  alive: %s st=%s asleep=%s pos=(%d,%d) hp=%d" % [x.kind_id, x.st, x.asleep, x.position.x, x.position.y, x.hp])
				x.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, x.position.x, 0.0))  # from its own x: no front shield
		return
	if d.phase != "level" and fight_s > (Q_LAIR_ASSIST_S * 0.7 if _in_lair() else 60.0) and int(_anom.get("ROOM_SLOW_" + _room_name, 0)) == 0:
		_anom["ROOM_SLOW_" + _room_name] = 1
		_anomaly("ROOM_SLOW", "%s fight > 60 s, %d alive" % [_room_name, d.alive_enemies()])
	if e == null:
		_walk_to(p, float(world.room.layout.w) - 200.0)
		return
	if e != _target:
		_target = e
		_target_hp = e.hp
		_target_frame = _game_frames
	elif e.hp < _target_hp:
		_target_hp = e.hp
		_target_frame = _game_frames
	elif _game_frames - _target_frame > 1800:
		_anomaly("UNREACHABLE", "%s in %s at (%d,%d) st=%s asleep=%s took no damage for 30 s; hero (%d,%d)" % [e.kind_id, _room_name, e.position.x, e.position.y, e.st, e.asleep, p.position.x, p.position.y])
		_target_frame = _game_frames
	var c := _aim(e)
	var dx := c.x - p.position.x
	var dy := c.y - (p.position.y - 40.0)
	var close := absf(dx) < 95.0
	# Retreat a little now and then when low.
	var low := p.hp < 30.0 and rng.randf() < 0.3
	_hold(KEY_D, (dx > 60.0) != low and absf(dx) > 60.0)
	_hold(KEY_A, (dx < -60.0) != low and absf(dx) > 60.0)
	if close and absf(dx) <= 60.0:
		_hold(KEY_D, dx > 4.0 and p.face < 0)
		_hold(KEY_A, dx < -4.0 and p.face > 0)
	_hold(KEY_W, dy < -90.0 and (close or (e.flies and absf(dx) < 160.0)))
	# pass 6: a flyer hanging over the hero: jump and strike up at it
	if e.flies and dy < -110.0 and absf(dx) < 160.0 and p.is_on_floor() and _frame % 24 == 0:
		_tap(KEY_SPACE)
		_tap(KEY_J, 8)
	# pass 6: a foe below (the hero on a ledge over it, or on its head): jump
	# and strike down (S + J in the air)
	var below := dy > 45.0 and absf(dx) < 110.0
	_hold(KEY_S, below and not p.is_on_floor())
	if below and p.is_on_floor() and _frame % 30 == 0:
		_tap(KEY_SPACE)
	# pass 6: close and swinging, but 4 s without a scratch (a front shield, a
	# guard): hop over it and strike from behind
	if close and not below and _game_frames - _target_frame > 240 and _frame >= _hop_until + 120:
		_hop_until = _frame + 28
		_hop_dir = 1 if dx > 0.0 else -1
		_tap(KEY_SPACE)
		_hops += 1
	if _frame < _hop_until:
		_hold(KEY_D, _hop_dir > 0)
		_hold(KEY_A, _hop_dir < 0)
	if close and _frame % 9 == 0:
		_tap(KEY_J)
	# QA_DEBUG_FIGHT=1: one line a second of what the fight logic decided
	if OS.has_environment("QA_DEBUG_FIGHT") and _frame % 60 == 0:
		_note("DBG fight %s aim (%d,%d) dx %d dy %d low %s below %s hop %s dodge %s held %s" % [e.kind_id, c.x, c.y, dx, dy, low, below, _frame < _hop_until, _frame < _dodge_until, _held])
	if dy < -110.0 and absf(dx) < 160.0 and _frame % 40 == 0:
		_tap(KEY_SPACE)
	if _frame >= _next_dash:
		_next_dash = _frame + rng.randi_range(70, 200)
		_tap(KEY_SHIFT)
	if rng.randf() < 1.0 / 150.0:
		_tap(KEY_SPACE)
	if p.amulet and p.amulet.charge >= p.amulet.cap * 0.99 and absf(dx) < 300.0 and rng.randf() < 0.05:
		_note("flare at charge %.0f" % p.amulet.charge)
		_tap(KEY_L)
	_dodge_step(p)
	_unstick(p)

## Seconds of a boss fight before the bot's assist kills the rest. Boss x3
## (2026-12-01): bosses have x1.5 hp, so the room's 90 s cut 10 of 71 god boss
## fights short (Кощей 4 of 8) and hid their real length.
const Q_LAIR_ASSIST_S: float = 300.0

## True in a boss lair (its room layout says so).
func _in_lair() -> bool:
	return world != null and world.room != null and bool(world.room.layout.get("lair", false))

## --qa-facetank in a lair: stand at the boss's open spot and mash attack (up
## when it is above), never dodging, dashing or jumping. After 300 s the rest is
## killed (an assist) so the run goes on; facetank_dead is logged once when the
## damage taken in this fight reaches max hp.
func _facetank(p: Player, e: Enemy) -> void:
	var fight_s := (_game_frames - _room_frame) / 60.0
	var boss: Enemy = null
	for x: Enemy in get_tree().get_nodes_in_group("enemies"):
		if x.boss and not x.dead:
			boss = x
	if not _ft_dead and d.run and float(_room_rec.get("dmg", 0.0)) >= d.run.max_hp:
		_ft_dead = true
		_jl_ev("facetank_dead", { "boss": String(_boss_rec.get("boss", "")), "t_s": snappedf(fight_s, 0.1), "phase": int(_boss_rec.get("phase", 1)),
			"boss_hp_frac": snappedf(boss.hp / maxf(boss.max_hp, 1.0), 0.01) if boss else -1.0, "max_hp": d.run.max_hp, "loc": d.run.tier })
		_note("FACETANK: damage taken %.0f >= max hp %.0f at %.1f s" % [float(_room_rec.dmg), d.run.max_hp, fight_s])
	if fight_s > 300.0 and not _assist_done:
		_assist_done = true
		_assist_mark("facetank fight > 300 s in %s" % _room_name)
		for x: Enemy in get_tree().get_nodes_in_group("enemies"):
			if not x.dead:
				x.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, x.position.x, 0.0))
		return
	var t := boss if boss else e
	if t == null:
		_release_all()
		return
	var c := _aim(t)
	var dx := c.x - p.position.x
	var dy := c.y - (p.position.y - 40.0)
	_hold(KEY_D, dx > 40.0 or (absf(dx) <= 40.0 and dx > 4.0 and p.face < 0))
	_hold(KEY_A, dx < -40.0 or (absf(dx) <= 40.0 and dx < -4.0 and p.face > 0))
	_hold(KEY_W, dy < -90.0)
	_hold(KEY_S, false)
	if _frame % 9 == 0:
		_tap(KEY_J)

## Where the bot swings at `e`: a boss's open spot (goal_rect: Кощей's chest,
## hare, duck, egg) or hurt box (Горыныч's lying head), else the body centre
## (pass 6: the bot chased Горыныч's body while only the heads take hits).
func _aim(e: Enemy) -> Vector2:
	if e.boss:
		var r: Rect2 = e.call("goal_rect") if e.has_method("goal_rect") else e.hurt_rect()
		if r.position.x > -50000.0 and r.size.x > 2.0:
			return r.get_center()
	return e.center()

## --qa-dodge: DODGE_REACT frames after a wind-up starts within DODGE_RANGE
## (bosses: their room width / 3), roll away from it.
func _dodge_step(p: Player) -> void:
	if not dodge:
		return
	if _frame < _dodge_until:
		_hold(KEY_D, _dodge_dir > 0)
		_hold(KEY_A, _dodge_dir < 0)
		return
	if _frame - _dodge_frame < DODGE_CD:
		return
	for en: Enemy in get_tree().get_nodes_in_group("enemies"):
		if en.dead or en.prop or not is_instance_valid(en):
			continue
		var id := en.get_instance_id()
		if not _wind_start.has(id) or _game_frames - int(_wind_start[id]) != DODGE_REACT:
			continue
		var rng_x := DODGE_RANGE
		if en.boss and world.room:
			rng_x = maxf(DODGE_RANGE, float(world.room.layout.w) / 3.0)
		var ex := _aim(en).x
		if absf(ex - p.position.x) > rng_x:
			continue
		_dodge_dir = -1 if ex > p.position.x else 1
		var w := float(world.room.layout.w) if world.room and world.level_room == null else INF
		if (_dodge_dir < 0 and p.position.x < 160.0) or (_dodge_dir > 0 and p.position.x > w - 160.0):
			_dodge_dir = -_dodge_dir  # back to a wall: roll through
		_dodge_frame = _frame
		_dodge_until = _frame + 10
		_dodges += 1
		_hold(KEY_D, _dodge_dir > 0)
		_hold(KEY_A, _dodge_dir < 0)
		_tap(KEY_SHIFT)
		return

func _doors(p: Player) -> void:
	if d.doors.is_empty():
		return
	if _door_pick < 0 or _door_pick >= d.doors.size():
		var n := d.doors.size()
		_door_pick = rng.randi_range(0, n - 1)
		if String(d.doors[_door_pick].info.type) == "base" and n > 1:
			_door_pick = (_door_pick + 1) % n
		_note("doors: %s -> pick %d" % [", ".join(PackedStringArray(d.doors.map(func(x: Door) -> String: return x.label()))), _door_pick])
		if int(_counts.get("door_shot", 0)) < 3:
			_counts["door_shot"] = int(_counts.get("door_shot", 0)) + 1
			_shot("doors-%d.png" % _counts.door_shot)
	var door := d.doors[_door_pick]
	_walk_to(p, door.position.x)
	if door.near and _frame % 30 == 0:
		_release_all()
		_tap(KEY_E)

func _checks(p: Player) -> void:
	var w := float(world.room.layout.w) if world.room else 0.0
	var gy := Tune.f("ground_y")
	if world.level_room:  # graph level: its own bounds, no flat ground
		w = float(world.level_room.layout.w)
		gy = float(world.level_room.layout.h)
	if is_nan(p.hp) or is_inf(p.hp):
		_anomaly("HP_NAN", "hero hp %s" % p.hp)
	if p.position.y > gy + 4.0:
		_anomaly("HERO_FALL", "hero y %.1f below ground %d in %s" % [p.position.y, gy, _room_name])
		if world.level_room == null:
			p.position.y = gy
	if p.position.x < -8.0 or p.position.x > w + 8.0:
		_anomaly("HERO_OOB", "hero x %.1f outside 0..%d in %s" % [p.position.x, w, _room_name])
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e.dead or not is_instance_valid(e):
			continue
		if is_nan(e.hp) or is_nan(e.position.x) or is_nan(e.position.y):
			_anomaly("HP_NAN", "enemy %s hp %s pos %s" % [e.kind_id, e.hp, e.position])
		if e.position.x < -20.0 or e.position.x > w + 20.0 or e.position.y > gy + 20.0 or e.position.y < -700.0:
			if not e.has_meta("qa_oob"):
				e.set_meta("qa_oob", true)
				_anomaly("ENEMY_OOB", "%s at (%d,%d) st=%s in %s (room w %d)" % [e.kind_id, e.position.x, e.position.y, e.st, _room_name, w])
	if d.phase != _last_phase:
		_last_phase = d.phase
		_phase_frame = _game_frames
	if d.phase == "fight" and d.alive_enemies() == 0:
		if _clear_seen_frame < 0:
			_clear_seen_frame = _game_frames
		elif _game_frames - _clear_seen_frame == 480:
			_anomaly("NO_DOORS", "%s: 0 enemies for 8 s, phase still fight" % _room_name)
	if d.phase == "reward" and _game_frames - _phase_frame == 900:
		_anomaly("NO_DOORS", "%s: reward phase for 15 s (orb %s, hero x %d)" % [_room_name, d.orb.position.x if d.orb else -1.0, p.position.x])
	if d.phase == "doors" and _game_frames - _phase_frame == 1200:
		_anomaly("STUCK", "%s: doors open 20 s but no door entered (hero x %d, door %d)" % [_room_name, p.position.x, _door_pick])
	if d.phase in ["fight", "reward", "doors", "level"]:
		if absf(p.position.x - _last_x) >= 4.0:
			_last_x = p.position.x
			_last_x_frame = _game_frames
		elif _game_frames - _last_x_frame >= 600:
			_anomaly("STUCK", "hero x %d did not move 10 s in %s phase %s (held %s, vx %.0f, on_floor %s)%s" % [p.position.x, _room_name, d.phase, _held, p.velocity.x, p.is_on_floor(),
				(" nav node %s edge %s phase %s path %s plans %d goal %s" % [nav.node_of(p), nav.edge, nav.phase, nav.path, nav.plans, nav.goal_key]) if nav_on and nav else ""])
			_last_x_frame = _game_frames
	else:
		_last_x_frame = _game_frames

## The base after a death: walk to the gate and use it (the yard's own
## talk boxes are confirmed by _story_open / _drive_screen).
func _base(p: Player) -> void:
	if d.base == null:
		return
	var gate: Station = null
	for st: Station in d.base.stations:
		if st.id() == "gate":
			gate = st
	if gate == null:
		return
	if int(_counts.get("base_visits_" + str(_runs), 0)) == 0:
		_counts["base_visits_" + str(_runs)] = 1
		_note("base: walking to the gate at x %d" % gate.position.x)
	_walk_to(p, gate.position.x)
	if absf(p.position.x - gate.position.x) < 60.0 and _frame % 30 == 0:
		_release_all()
		_tap(KEY_E)

## Graph level: fight what is near, else go to the objective — the first
## untaken shrine of the chosen way, else the next fork's gate door (E there:
## the hero goes through, the roots close the others), else the lair door. Walks and jumps; after 8 s
## without getting closer it moves the hero next to the goal (NAV_ASSIST: the
## bot has no path finder, the count is in the summary).
func _level(p: Player) -> void:
	var fl := d.flow
	var lr := world.level_room
	if fl == null or lr == null:
		return
	if DoorPassage.busy(world):
		# going through a gate door: no input, the stall timers wait
		_release_all()
		_goal_frame = _game_frames
		return
	if _finisher(p):
		return
	var e := _nearest(p)
	var hero_room := lr.room_at(p.position - Vector2(0, 20))
	var near := e != null and absf(e.position.y - p.position.y) < (330.0 if e.flies else 220.0) and (e.center().distance_to(p.position) < 420.0
		or (lr.room_at(e.position) == hero_room and e.center().distance_to(p.position) < 900.0))
	if near and e.has_meta("qa_skip_until") and _game_frames < int(e.get_meta("qa_skip_until")):
		near = false
	if near:
		# per enemy: no damage taken for 25 s of fighting it -> struck down (logged)
		if not e.has_meta("qa_hp") or float(e.get_meta("qa_hp")) > e.hp:
			e.set_meta("qa_hp", e.hp)
			e.set_meta("qa_f", _game_frames)
		elif _game_frames - int(e.get_meta("qa_f")) > 360 and e.center().y < p.position.y - 150.0 and not e.flies:
			# pass 6: a foe on a ledge above that 6 s of swinging did not reach:
			# leave it for 10 s and go on, as a player would (no assist)
			e.set_meta("qa_skip_until", _game_frames + 600)
			e.remove_meta("qa_hp")
			_counts["skip_above"] = int(_counts.get("skip_above", 0)) + 1
		elif _game_frames - int(e.get_meta("qa_f")) > 1500 and honest and not e.has_meta("qa_unhurt_skip"):
			# path to 9 (bot9f: 13 of 37 honest runs aborted here, the hero wedged in the
			# level beside a foe): out in the level a player walks away from a foe it
			# cannot reach, so the first time the bot leaves it for 15 s and follows its
			# goal; the second time the run ends as before
			e.set_meta("qa_unhurt_skip", true)
			e.set_meta("qa_skip_until", _game_frames + 900)
			e.remove_meta("qa_hp")
			_counts["skip_unhurt"] = int(_counts.get("skip_unhurt", 0)) + 1
			_note("SKIP: %s at (%d,%d) took no damage for 25 s, left for 15 s (hero %d,%d)" % [e.kind_id, e.position.x, e.position.y, p.position.x, p.position.y])
		elif _game_frames - int(e.get_meta("qa_f")) > 1500:
			_counts["fight_assist"] = int(_counts.get("fight_assist", 0)) + 1
			_assist_mark("%s took no damage for 25 s" % e.kind_id)
			if honest:
				# honest mode: the bot cannot win this fight, so the run ends here
				# (outcome "abort", no death event) instead of the foe being struck down
				_note("ABORT: %s at (%d,%d) st=%s took no damage for 25 s, run ended (hero %d,%d)" % [e.kind_id, e.position.x, e.position.y, e.st, p.position.x, p.position.y])
				_abort_run(p, "%s took no damage for 25 s" % e.kind_id)
				return
			_note("ASSIST: %s at (%d,%d) st=%s took no damage for 25 s, killed (hero %d,%d)" % [e.kind_id, e.position.x, e.position.y, e.st, p.position.x, p.position.y])
			e.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, e.position.x, 0.0))
			return
		_fight(p)
		return
	var goal := _level_goal(fl, lr)
	if String(goal.name) != _goal_name:
		_goal_name = goal.name
		# a goal held under 2 s (flipping back and forth) keeps the stall timer running
		if _game_frames - _goal_set_frame > 120:
			_goal_best = INF
			_goal_frame = _game_frames
		else:
			_goal_best = p.position.distance_to(goal.pos as Vector2)
		_goal_set_frame = _game_frames
		_room_frame = _game_frames
		_note("level goal: %s at (%d,%d)" % [_goal_name, (goal.pos as Vector2).x, (goal.pos as Vector2).y])
	_goal = goal.pos
	var dist := p.position.distance_to(_goal)
	if nav_on and _nav_ready(lr):
		_level_nav(p, goal, dist)
		return
	if dist < _goal_best - 40.0:
		_goal_best = dist
		if _game_frames - _goal_set_frame > 120:  # only a goal held 2 s counts as progress
			_goal_frame = _game_frames
	elif _game_frames - _goal_frame > 480:
		_goal_frame = _game_frames
		_goal_best = INF
		_counts["nav_assist"] = int(_counts.get("nav_assist", 0)) + 1
		_assist_mark("nav to %s" % _goal_name)
		var to := goal.pos as Vector2
		var ri := lr.room_at(to - Vector2(0, 20))
		if ri >= 0:
			to = lr.cell_floor(lr.stand_near(lr.cell_of(to - Vector2(0, 20)), ri))
		_note("NAV_ASSIST to %s: hero (%d,%d) -> (%d,%d)" % [_goal_name, p.position.x, p.position.y, to.x, to.y])
		p.global_position = to
		p.velocity = Vector2.ZERO
		return
	_walk_to(p, _goal.x)
	if _goal.y < p.position.y - 80.0 and absf(_goal.x - p.position.x) < 260.0 and _frame % 30 == 0:
		_tap(KEY_SPACE)
	if bool(goal.get("use", false)) and dist < 90.0 and _frame % 30 == 0:
		_release_all()
		_tap(KEY_E)

## Builds the path graph once per level (QaNav over tools/qa/reach_sim).
func _nav_ready(lr: LevelRoom) -> bool:
	if _nav_level != lr.get_instance_id():
		_nav_level = lr.get_instance_id()
		nav = QaNav.new()
		var t0 := Time.get_ticks_msec()
		var okb := nav.build(lr, "/tmp/reach_sim", Tune.data, out_dir)
		_note("NAV graph: %s, %d nodes, %d ms" % [okb, nav.nodes.size(), Time.get_ticks_msec() - t0])
	return nav != null and nav.ok

## Shrines the bot gave up on, by "level seed:shrine index".
var _shrine_skip: Dictionary = {}
func _shrine_key(si: int) -> String:
	return "%d:%d" % [int(d.level.get("seed", 0)) if d and d.level else 0, si]

## Graph level move with the path finder: hold what QaNav says; press E at a "use"
## goal; after 40 s without getting closer, or when no path exists, log NAV_FAIL
## (with a screenshot of the spot) and NAV_ASSIST the hero to the goal.
func _level_nav(p: Player, goal: Dictionary, dist: float) -> void:
	var gpos := goal.pos as Vector2
	var gname := String(goal.name)
	var rx := 1
	if gname.begins_with("enemy"):
		rx = 4
	elif gname.begins_with("gate") or gname.begins_with("fork"):
		rx = 3
	var goals := nav.goal_nodes(gpos, rx, 2 if not gname.begins_with("enemy") else 4)
	var r := nav.step(p, goals, gname, 1.0 / 60.0)
	for c: int in [KEY_A, KEY_D, KEY_S, KEY_SPACE]:
		_hold(c, bool((r.hold as Dictionary).get(c, false)))
	for c: int in r.taps:
		_tap(c)
	_wiggle(p)
	if dist < _goal_best - 40.0:
		_goal_best = dist
		_goal_frame = _game_frames
	var stall := _game_frames - _goal_frame > 2400
	if _game_frames - _goal_frame > 900 and _frame % 120 == 0:
		_note("nav stall: hero (%d,%d) node %s on_floor %s phase '%s' edge %s path %d state %s hold %s; %s" % [p.position.x, p.position.y, nav.node_of(p), p.is_on_floor(), nav.phase, nav.edge, nav.path.size(), r.state, r.hold, _blocker(p, gpos)])
	if (String(r.state) == "nopath" or stall) and goal.has("shrine"):
		# a shrine is optional: a player who cannot reach it (or its guard) goes on
		# without it; no teleport, no assist (path-to-9, bot/QA item 4)
		_goal_frame = _game_frames
		_goal_best = INF
		_shrine_skip[_shrine_key(int(goal.shrine))] = true
		_counts["shrine_skip"] = int(_counts.get("shrine_skip", 0)) + 1
		_note("SHRINE_SKIP: %s (%s), hero (%d,%d)" % [gname, "no path" if String(r.state) == "nopath" else "40 s no progress", p.position.x, p.position.y])
		nav.reset()
		_release_all()
		return
	if String(r.state) == "nopath" or stall:
		_goal_frame = _game_frames
		_goal_best = INF
		_counts["nav_fail"] = int(_counts.get("nav_fail", 0)) + 1
		_anomaly("NAV_FAIL", "%s: %s to %s at (%d,%d), hero (%d,%d) cell %s, bans %d" % [_room_name, "no path" if String(r.state) == "nopath" else "40 s no progress",
			gname, gpos.x, gpos.y, p.position.x, p.position.y, nav.node_of(p), nav.bans])
		_note("  blocker: %s" % _blocker(p, gpos))
		_nav_fail_spots.append([d.run.tier if d.run else 0, int(d.level.get("seed", 0)), roundi(p.position.x), roundi(p.position.y), gname])
		var to := gpos
		var lr := world.level_room
		var ri := lr.room_at(to - Vector2(0, 20))
		if ri >= 0:
			to = lr.cell_floor(lr.stand_near(lr.cell_of(to - Vector2(0, 20)), ri))
		_counts["nav_assist"] = int(_counts.get("nav_assist", 0)) + 1
		_assist_mark("nav to %s" % gname)
		_note("NAV_ASSIST to %s: hero (%d,%d) -> (%d,%d)" % [gname, p.position.x, p.position.y, to.x, to.y])
		p.global_position = to
		p.velocity = Vector2.ZERO
		nav.reset()
		_release_all()
		return
	if bool(goal.get("use", false)) and dist < 90.0 and _frame % 30 == 0:
		_release_all()
		_tap(KEY_E)
	elif String(r.state) == "arrived":
		# the last few px: shrines and the lair door take the hero within door_reach
		var dxa := gpos.x - p.position.x
		_hold(KEY_D, dxa > 20.0)
		_hold(KEY_A, dxa < -20.0)

## What stops the hero going toward `to` (diagnostic of a NAV_FAIL): the
## first body a ray 120 px sideways at chest height hits.
func _blocker(p: Player, to: Vector2) -> String:
	var dir := signf(to.x - p.position.x)
	var from := p.global_position + Vector2(0, -30)
	var q := PhysicsRayQueryParameters2D.create(from, from + Vector2(dir * 120.0, 0))
	q.exclude = [p.get_rid()]
	var hit := p.get_world_2d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return "nothing within 120 px"
	var c: Object = hit.collider
	var shape := ""
	if c is CollisionObject2D:
		var co := c as CollisionObject2D
		var owner_id := co.shape_find_owner(int(hit.shape))
		var sh := co.shape_owner_get_owner(owner_id) as CollisionShape2D
		if sh and sh.shape is RectangleShape2D:
			var ext := (sh.shape as RectangleShape2D).size
			var at := sh.global_position
			shape = " shape rect (%d,%d)-(%d,%d) one_way %s parent %s script %s" % [at.x - ext.x / 2, at.y - ext.y / 2, at.x + ext.x / 2, at.y + ext.y / 2, sh.one_way_collision, co.get_parent().name, co.get_parent().get_script().resource_path if co.get_parent().get_script() else "-"]
	return "%s %s at (%d,%d)%s" % [c.get_class(), (c as Node).get_path() if c is Node else "", (hit.position as Vector2).x, (hit.position as Vector2).y, shape]

## Off-graph unstick: the hero has not moved 8 px in 2.5 s while the path
## finder holds keys -> back off the other way for 18 frames with a jump, then
## dash. Counted as `wiggles` in room_end (a player's own input, not an assist).
func _wiggle(p: Player) -> void:
	if _frame < _wig_until:
		_hold(KEY_D, _wig_dir > 0)
		_hold(KEY_A, _wig_dir < 0)
		if _wig_until - _frame == 6:
			_tap(KEY_SHIFT)
		return
	if absf(p.position.x - _wig_x) > 8.0 or absf(p.velocity.y) > 30.0:
		_wig_x = p.position.x
		_wig_frame = _frame
		return
	if _frame - _wig_frame < 150:
		return
	_wig_dir = -1 if _held.get(KEY_D, false) else 1
	if not _held.get(KEY_D, false) and not _held.get(KEY_A, false):
		_wig_dir = 1 if rng.randf() < 0.5 else -1
	_wig_until = _frame + 18
	_wig_frame = _frame
	_wiggles += 1
	if nav:
		nav.fail_current()
		nav.reset()
	_tap(KEY_SPACE)

## {name, pos, use (press interact there)} of the level objective now.
func _level_goal(fl: LevelFlow, lr: LevelRoom) -> Dictionary:
	var fin := _finisher_target()
	if fin != Vector2.INF:
		return { "name": "kneeling boss", "pos": fin }
	# pass 6: an encounter that shut its roots round the hero opens only when
	# its waves are dead: hunt them first (the bot walked into the roots for
	# 40 s, a foe 9 cells below out of its fight reach)
	for n in _sites():
		var es := n as EncounterSite
		if es == null or not is_instance_valid(es) or es.runner == null or es.runner.state == "idle" or es.runner.done() or es.mine.is_empty():
			continue
		if not lr.room_rect(int(es.info.room)).has_point(world.player.position - Vector2(0, 20)):
			continue
		for en: Enemy in es.mine:
			if is_instance_valid(en) and not en.dead:
				return { "name": "enemy %s of the shut encounter" % en.kind_id, "pos": _foe_floor(lr, en) }
	var lv := fl.level
	var cand: Array[int] = [0]
	for fi in fl.forks.size():
		var ch := int(fl.forks[fi].chosen)
		if ch >= 0:
			cand.append((lv.shrines as Array).find(int(lv.forks[fi].trails[ch].shrine)))
	for si in cand:
		if si < 0 or si >= fl.shrines.size() or bool(fl.shrines[si].taken) or _shrine_skip.has(_shrine_key(si)):
			continue
		# its rooms must be clear first: go to a living enemy there
		for en: Enemy in get_tree().get_nodes_in_group("enemies"):
			if not en.dead and not en.prop and lr.room_at(en.position) in (fl.shrines[si].rooms as Array):
				return { "name": "enemy %s for shrine %d" % [en.kind_id, si + 1], "pos": _foe_floor(lr, en), "shrine": si }
		return { "name": "shrine %d" % (si + 1), "pos": fl.shrines[si].pos, "shrine": si }
	for fi in fl.forks.size():
		var f: Dictionary = fl.forks[fi]
		if int(f.chosen) >= 0:
			continue
		if not fl.gates_set(fi):
			return { "name": "fork %d room" % (fi + 1), "pos": lr.room_rect(int(f.room)).get_center() }
		if not _trail_pick.has(fi):
			_trail_pick[fi] = rng.randi_range(0, (f.gates as Array).size() - 1)
		var g: Dictionary = f.gates[int(_trail_pick[fi])]
		# owner 2026-12-01: the opening is sealed until the interact button at the
		# gate door picks it, so the bot walks to the door and presses E there
		return { "name": "gate %d of fork %d" % [int(_trail_pick[fi]) + 1, fi + 1], "pos": (g.door as Door).position, "use": true }
	if fl.spring_node and not fl.spring_node.taken:
		return { "name": "spring before the lair", "pos": fl.spring_node.position }
	return { "name": "lair door", "pos": fl.lair_pos, "use": true }

var _sites_cache: Array = []
var _sites_frame: int = -9999

## The level's encounter sites, looked up once a second (a tree walk).
func _sites() -> Array:
	if _frame - _sites_frame > 60:
		_sites_frame = _frame
		_sites_cache = world.find_children("*", "EncounterSite", true, false)
	return _sites_cache.filter(func(n: Node) -> bool: return is_instance_valid(n))

## Where the bot stands to fight `en` (pass 6): the floor straight under a
## flyer (a bat over the floor was a goal in the air: no path, 11 assists), the
## nearest standing cell of its room for a foe on a ledge or in water.
func _foe_floor(lr: LevelRoom, en: Enemy) -> Vector2:
	var c := lr.cell_of(en.position - Vector2(0, 20))
	var ri := lr.room_at(en.position - Vector2(0, 20))
	if en.flies:
		for dy in range(0, 30):
			var b := c + Vector2i(0, dy)
			if lr.floor_cell(b + Vector2i(0, 1)) and not lr.solid(b) and not lr.solid(b + Vector2i(0, -1)):
				return lr.cell_floor(b)
	if ri >= 0:
		return lr.cell_floor(lr.stand_near(c, ri))
	return en.position

## Writes the log so far (also every 10 s of wall frames: a hung run keeps its trail).
func _flush() -> void:
	var f := FileAccess.open(out_dir.path_join("qa-play-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
		f.close()
	var j := FileAccess.open(out_dir.path_join("run-log.jsonl"), FileAccess.WRITE)
	if j:
		j.store_string("\n".join(_jl) + ("\n" if not _jl.is_empty() else ""))
		j.close()

func _finish() -> void:
	if _done:
		return
	_done = true
	_release_all()
	_note("NAV fail spots %s" % [_nav_fail_spots])
	_note("PROGRESS SUMMARY god %s max tier %d, bosses %s, wins %d" % [god, _max_tier, _boss_kills, _wins])
	_note("END rooms entered %d, deaths %d, runs %d, anomalies %s" % [_rooms, _deaths, _runs, _counts])
	if d and d.run:
		_note("last run: seed %d tier %d stage %s room %d hp %s embers %d kills %d" % [d.run.run_seed, d.run.tier, d.run.stage, d.run.room_k, d.run.hp, d.run.embers, d.run.kills])
	_jl_room_end()
	_flush()
	var bf := FileAccess.open(out_dir.path_join("qa-balance.json"), FileAccess.WRITE)
	if bf:
		bf.store_string(JSON.stringify(_bal, "  "))
		bf.close()
	_shot("end.png")
	await get_tree().create_timer(0.2, true, false, true).timeout
	CheckExit.quit(self)

# ---------------- shared run log (qa-lead.md, schema 1) ----------------

func _jl_ev(ev: String, fields: Dictionary) -> void:
	var o := { "schema": 1, "ev": ev, "t_ms": roundi(_game_frames * 1000.0 / 60.0), "run_idx": _runs, "seed": _seed }
	o.merge(fields, true)
	_jl.append(JSON.stringify(o))

func _jl_run_start() -> void:
	_run_assist = false
	_aborting = false
	_run_start_frame = _game_frames
	_jl_ev("run_start", { "build": _build_hash, "difficulty": Difficulty.current, "navi_level": Navi.level,
		"slot": Game.save_path, "god": god, "assist": false, "honest": honest })

var _assist_n: int = 0

## Marks the run assisted (not a live run); in honest mode also ANOMALY ASSIST_NEEDED.
func _assist_mark(why: String) -> void:
	_assist_n += 1
	if not _run_assist:
		_run_assist = true
		_jl_ev("assist", { "why": why })
	if honest:
		_anomaly("ASSIST_NEEDED", why, false)

func _jl_room_end() -> void:
	if _room_rec.is_empty() or d == null or d.run == null:
		return
	var ms := _frame_ms.duplicate()
	ms.sort()
	var avg := 0.0
	for x: float in ms:
		avg += x
	avg /= maxf(1.0, float(ms.size()))
	_jl_ev("room_end", { "loc": _room_rec.loc, "room_k": _room_rec.room_k, "stage": _room_rec.stage,
		"ttk_ms": roundi((_game_frames - int(_room_rec.f0)) * 1000.0 / 60.0), "hp_in": _room_rec.hp_in,
		"hp_out": world.player.hp if world.player else -1.0, "kills": d.run.kills - int(_room_rec.kills0),
		"fps_avg": 1000.0 / avg if avg > 0.0 else 0.0, "frame_p95_ms": ms[int(ms.size() * 0.95)] if not ms.is_empty() else 0.0,
		"draw_calls_max": _calls_max, "assist": _run_assist, "god": god, "dmg_taken": _room_rec.dmg, "dmg_src_in": _room_rec.get("dmg_src", {}), "haz_at": _room_rec.get("haz_at", {}),
		"hero_hits": _run_int("hero_hits") - int(_room_rec.hh0), "unseen_hits": _run_int("unseen_hits") - int(_room_rec.uh0),
		"dodges": _dodges - int(_room_rec.get("dg0", 0)), "wiggles": _wiggles - int(_room_rec.get("wg0", 0)), "hops": _hops - int(_room_rec.get("hp0", 0)) })
	_room_rec = {}

## A RunState counter by name, -1 when this build has no such field.
func _run_int(field: String) -> int:
	if d == null or d.run == null:
		return -1
	var v: Variant = d.run.get(field)
	return int(v) if v != null else -1

func _jl_cycle() -> void:
	_jl_ev("cycle", { "obj_count": Performance.get_monitor(Performance.OBJECT_COUNT),
		"node_count": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"resource_count": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"orphan_nodes": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"mem_static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"death_to_control_ms": Time.get_ticks_msec() - _death_ms if _death_ms >= 0 else -1 })

## Per game frame: frame time, draw calls, the boss's reach share, wind-up
## starts of enemies, and the hero's hurt / death signals.
func _jl_tick(p: Player) -> void:
	_frame_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_calls_max = maxi(_calls_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	if _sig_player != p:
		_sig_player = p
		p.hurt_taken.connect(_on_hero_hurt)
		p.died.connect(_on_hero_died)
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e.dead or e.prop:
			continue
		var id := e.get_instance_id()
		if e.is_winding():
			_wind_seen[id] = _game_frames
			if not _wind_start.has(id):
				_wind_start[id] = _game_frames
		elif _wind_start.has(id) and _game_frames - int(_wind_start[id]) > 120:
			_wind_start.erase(id)
		if e is MiniBoss and not (e as MiniBoss).asleep and (e as MiniBoss).introduced:
			_mini_tick(e as MiniBoss)
		if e.boss and not (e is MiniBoss) and not _boss_rec.is_empty():
			_boss_rec.frames = int(_boss_rec.frames) + 1
			# boss pace 2026-12-02: attacks started (a new wind-up state)
			var bst := String(e.get("st"))
			if bst != String(_boss_rec.get("st", "")) and e.is_winding():
				_boss_rec["winds"] = int(_boss_rec.get("winds", 0)) + 1
			_boss_rec["st"] = bst
			_boss_rec["moves"] = maxi(int(_boss_rec.get("moves", 0)), (e as LairBoss).attack_log.size())
			var ph: Variant = e.get("phase")
			var ph_now := int(ph) if ph != null else 1
			if ph_now > int(_boss_rec.phase):
				(_boss_rec.phase_ms as Array).append(roundi((_game_frames - int(_boss_rec.f0)) * 1000.0 / 60.0))
			_boss_rec.phase = maxi(int(_boss_rec.phase), ph_now)
			if e.damage_immune():
				_boss_rec.ward_f = int(_boss_rec.ward_f) + 1
			var r: Rect2 = e.call("goal_rect") if e.has_method("goal_rect") else e.hurt_rect()
			if Rect2(p.position.x - 140.0, p.position.y - 160.0, 280.0, 200.0).intersects(r):
				_boss_rec.reach_f = int(_boss_rec.reach_f) + 1
	_mini_flush()
	while not _hits3.is_empty() and _game_frames - int(_hits3[0][0]) > 180:
		_hits3.pop_front()

## Boss pace 2026-12-02: one frame of an awake mini-boss's fight (wind-ups started).
func _mini_tick(e: MiniBoss) -> void:
	var id := e.get_instance_id()
	if not _mini_rec.has(id):
		_mini_rec[id] = { "kind": e.kind_id, "f0": _game_frames, "winds": 0, "st": "", "taken": 0.0, "node": e, "hp": e.max_hp }
	var r: Dictionary = _mini_rec[id]
	if e.st != String(r.st) and e.is_winding():
		r.winds = int(r.winds) + 1
	r.st = e.st
	r["moves"] = maxi(int(r.get("moves", 0)), e.attack_log.size())

## Writes mini_end for every recorded mini-boss that died or left the tree.
func _mini_flush() -> void:
	for id: int in _mini_rec.keys():
		var r: Dictionary = _mini_rec[id]
		var n: Variant = r.node
		var gone := not is_instance_valid(n)
		if gone or (n as Enemy).dead:
			_jl_ev("mini_end", { "kind": r.kind, "fight_ms": roundi((_game_frames - int(r.f0)) * 1000.0 / 60.0),
				"winds": int(r.winds), "moves": int(r.get("moves", 0)), "taken": float(r.taken), "hp": float(r.hp), "killed": not gone,
				"loc": d.run.tier if d and d.run else 0 })
			_mini_rec.erase(id)

func _on_hero_hurt(amount: float, hit: Hit) -> void:
	_hits3.append([_game_frames, amount])
	if hit and is_instance_valid(hit.source) and hit.source is MiniBoss and _mini_rec.has((hit.source as Node).get_instance_id()):
		var mr: Dictionary = _mini_rec[(hit.source as Node).get_instance_id()]
		mr.taken = float(mr.taken) + amount
	if not _boss_rec.is_empty():
		# path to 9 R5.3: lair damage by who dealt it (the boss by its state, else the kind)
		var bsrc: Variant = hit.source if hit and is_instance_valid(hit.source) else null
		var k := "?"
		if bsrc is LairBoss:
			k = "boss:" + String((bsrc as LairBoss).st)
		elif bsrc is Enemy:
			k = (bsrc as Enemy).kind_id
		elif bsrc is Node:
			k = (bsrc as Node).get_class()
		var hb: Dictionary = _boss_rec.get("hurt_by", {})
		hb[k] = float(hb.get(k, 0.0)) + amount
		_boss_rec["hurt_by"] = hb
	if not _room_rec.is_empty():
		_room_rec.dmg = float(_room_rec.dmg) + amount
		# damage taken by source (an enemy's kind, a hazard's script), for the
		# level designer: where a level's damage comes from
		var key: String = Hit.Kind.keys()[hit.kind] if hit else "?"
		var src: Variant = hit.source if hit else null
		if src is Enemy and is_instance_valid(src):
			key = String((src as Enemy).kind_id)
		elif src is Node and is_instance_valid(src) and (src as Node).get_script() != null:
			key = String(((src as Node).get_script() as Script).resource_path.get_file().get_basename())
			# a hazard hit: which room template it was in (graph levels)
			var lr: LevelRoom = world.level_room
			var hp := world.player.position if world.player and is_instance_valid(world.player) else Vector2.ZERO
			if lr and hp != Vector2.ZERO:
				var ri := lr.room_at(hp)
				var at: Dictionary = _room_rec.get("haz_at", {})
				var where := "%s:%s" % [key, String(lr.level.rooms[ri].id) if ri >= 0 else "?"]
				at[where] = int(at.get(where, 0)) + 1
				_room_rec["haz_at"] = at
		var by: Dictionary = _room_rec.get("dmg_src", {})
		by[key] = float(by.get(key, 0.0)) + amount
		_room_rec["dmg_src"] = by

## Last frame each enemy was winding up (by instance id): a shot in flight or a
## grab that follows a wind-up was telegraphed even when the body has moved on.
var _wind_seen: Dictionary = {}

## Honest mode: ends the run the bot cannot go on with. The hero falls, but the
## fall is logged as run_abort, not as a death (rerate path-to-9, bot/QA item).
var _aborting: bool = false
func _abort_run(p: Player, why: String) -> void:
	_aborting = true
	_jl_ev("run_abort", { "why": why, "loc": d.run.tier if d.run else 0, "room_k": d.run.room_k if d.run else 0 })
	_counts["run_abort"] = int(_counts.get("run_abort", 0)) + 1
	var h := Hit.make(Hit.Kind.WALL, 1.0e6, p.position.x, 0.0)
	h.ignore_cap = true
	p.inv = 0.0
	p.dash_t = 0.0
	p.flare_t = 0.0
	p.hurt(h)

func _on_hero_died(hit: Hit) -> void:
	_death_frame = _game_frames
	if _aborting:
		return
	var src: Variant = hit.source if hit else null
	var e: Enemy = src as Enemy if src is Enemy and is_instance_valid(src) else null
	var cam := world.cam
	var view := Rect2()
	if cam:
		var sz := get_viewport().get_visible_rect().size / cam.zoom
		view = Rect2(cam.get_screen_center_position() - sz / 2.0, sz)
	var wind := -1
	if e and _wind_start.has(e.get_instance_id()):
		wind = roundi((_game_frames - int(_wind_start[e.get_instance_id()])) * 1000.0 / 60.0)
	elif e and _wind_seen.has(e.get_instance_id()) and _game_frames - int(_wind_seen[e.get_instance_id()]) <= 240:
		# the wind-up ended before the blow landed (a held pull, a shot in flight):
		# ms since the last wind-up frame seen, the same window as "telegraphed"
		wind = roundi((_game_frames - int(_wind_seen[e.get_instance_id()])) * 1000.0 / 60.0)
	var dk: Variant = world.ward.light_r if world.ward else null
	_jl_ev("death", { "killer_id": d.run.killer_id if d.run else "", "hit_kind": Hit.Kind.keys()[hit.kind] if hit else "",
		"damage": hit.dmg if hit else 0.0, "hp_before": (hit.dmg if hit else 0.0) + maxf(0.0, world.player.hp if world.player else 0.0),
		"killer_on_screen": _killer_on_screen(e, src, view),
		"killer_lit": e.revealed() if e else null, "windup_ms": wind, "iframes_left_ms": null,
		"dark_mutator": null, "ward_r": dk, "hits_last_3s": _hits3.size(), "loc": d.run.tier if d.run else 0,
		"room_k": d.run.room_k if d.run else 0, "god": god, "assist": _run_assist,
		"in_ward": _any_boss_ward(), "telegraphed": _telegraphed(hit, e), "killer_st": String(e.st) if e else "", "killer_phase": int(e.get("phase")) if e and e.get("phase") != null else 0 })

## The killer is on screen: an enemy's hurt box meets the view; a trap or hazard
## node (no Enemy) is judged by its position, with a 64 px margin for its body.
func _killer_on_screen(e: Enemy, src: Variant, view: Rect2) -> bool:
	if not view.has_area():
		return false
	if e:
		return view.intersects(e.hurt_rect())
	if src is Node2D and is_instance_valid(src):
		return view.grow(64.0).has_point((src as Node2D).global_position)
	return false

## True when the run summary on screen shows the run's own kills and rooms
## (RunSummaryScreen line "Комнат зачищено: N   Убито врагов: M"); null without a run.
func _summary_matches() -> Variant:
	if d == null or d.run == null or _screen == null:
		return null
	var want := "Комнат зачищено: %d   Убито врагов: %d" % [d.run.rooms_cleared, d.run.kills]
	var txt := "\n".join((_screen as RunSummaryScreen).lines()) if _screen is RunSummaryScreen else _screen_text(_screen)
	return txt.contains(want)

func _screen_text(n: Node) -> String:
	var out := ""
	if n is Label:
		out += (n as Label).text + "\n"
	elif n is RichTextLabel:
		out += (n as RichTextLabel).get_parsed_text() + "\n"
	for c: Node in n.get_children():
		out += _screen_text(c)
	return out

## True while a lair boss in the room is in its phase-change ward.
func _any_boss_ward() -> bool:
	for n in world.get_tree().get_nodes_in_group("enemies"):
		if n is LairBoss and (n as LairBoss).damage_immune():
			return true
	return false

## True when the killing blow followed a wind-up of its source within 4 s, or
## came from a level hazard (the vent's glow, the pendulum's swing are its cue).
func _telegraphed(hit: Hit, e: Enemy) -> bool:
	if hit and hit.source and is_instance_valid(hit.source) and not (hit.source is Enemy):
		return true
	var id: int = e.get_instance_id() if e else (hit.source.get_instance_id() if hit and hit.source and is_instance_valid(hit.source) else 0)
	return id != 0 and _wind_seen.has(id) and _game_frames - int(_wind_seen[id]) <= 240
