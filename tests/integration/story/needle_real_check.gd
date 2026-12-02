## Live check of the needle path (narrative N-4, level-designer LD-3
## acceptance): a save with 4 wins (the truth not seen yet) starts a run, the
## run goes to tier 5 (Кощеево царство: the codex place «kingdom» opens), the
## real RunDirector takes it to the lair, and a scripted hero fights Кощей by
## walking to KoscheiBoss.goal_rect() and swinging: phase 2's chain chest ->
## hare -> duck -> egg -> needle is broken by the hero's own swings
## (Events.hero_acted). run.needle is never assigned here: RunDirector sets it
## when Кощей falls with needle_broken. The check then asserts run.needle,
## needle_found in run.story_ev, win_scenes(1, true, …) = [koschei_truth] and,
## with wins_before = meta.wins = 4, [koschei_truth, bridge_whole]; takes the
## lair reward and the haven door, so RunDirector._win plays koschei_truth and
## then stages the Finale. Starts from needle stage "" (full chain); a later
## RunState.needle_stage (LD-3 Дубовая тропа) is not needed or touched.
## Started by world.gd with `-- --needle-check=<dir>`; run it with
## `--fresh --save=user://needle_save.json`. Saves <dir>/needle-*.png and
## <dir>/needle-check-log.txt.
extends Node

## Frames the whole fight may take before the check gives up.
const FIGHT_FRAMES: int = 60 * 240
## Frames between the scripted blows on the boss when he can be hurt.
const BLOW_GAP: int = 12

var out_dir: String = "user://needle_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0
var _shots: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	var meta: MetaState = get_node("/root/Game").meta
	meta.runs = 12
	meta.wins = 4
	for f: String in ["prologue_seen", "won_1", "hero_named", "gorynych_freed", "ofenya_told"]:
		meta.story.flags[f] = true
	meta.story.flags.erase("koschei_truth_seen")
	meta.story.flags.erase("finale_seen")
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[needle-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _press(key: Key) -> void:
	var k := InputEventKey.new()
	k.keycode = key
	k.physical_keycode = key
	k.pressed = true
	Input.parse_input_event(k)
	await get_tree().process_frame
	var u := InputEventKey.new()
	u.keycode = key
	u.physical_keycode = key
	u.pressed = false
	Input.parse_input_event(u)

func _take_screen() -> void:
	var s := _d.screen
	if s is RuneOfferScreen:
		(s as RuneOfferScreen).take(0)
	elif s is GodChoiceScreen:
		(s as GodChoiceScreen).take(0)

func _finale() -> Finale:
	for c in _w.get_children():
		if c is Finale:
			return c
	return null

func _koschei() -> KoscheiBoss:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is KoscheiBoss:
			return e
	return null

func _events() -> Array:
	return _d.run.story_ev.map(func(e: Dictionary) -> String: return String(e.get("event", "")))

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var meta: MetaState = get_node("/root/Game").meta
	var ok := await _wait(func() -> bool: return _d != null and _d.run != null and _d.phase in ["fight", "level", "clear", "doors"], 1800)
	_check(ok, "a run started")
	if not ok:
		return _finish()
	for i in 6:
		if _d.screen == null:
			break
		_take_screen()
		await _frames(10)
	# --- tier 5: the run walks into Кощеево царство (its level, then the lair)
	_d.run.tier = 5
	_d.run.stage = "room"
	_d.run.room_k = 1
	_d.run.hp = _d.run.max_hp
	_check(not _d.run.needle, "the run starts without the needle")
	_d.enter_room()
	await _frames(30)
	_w.cam.reset_smoothing()
	await _frames(3)
	await _shot("needle-01-tier5.png")
	_check((meta.story.get("places", {}) as Dictionary).has("kingdom"), "entering tier 5 opens the codex place «kingdom» (Места %d/%d)" %
		[CodexScreen.counts(CodexScreen.page("places", meta)).x, CodexScreen.counts(CodexScreen.page("places", meta)).y])
	ok = await _wait(func() -> bool: return _d.phase == "level", 600)
	_check(ok, "tier 5 plays as a level (phase %s)" % _d.phase)
	_d._on_lair_door()
	ok = await _wait(func() -> bool: return _koschei() != null, 300)
	_check(ok, "the lair of tier 5 holds KoscheiBoss")
	if not ok:
		return _finish()
	var boss := _koschei()
	# a lair scene (navi_scenes) may hold him asleep: confirm it through
	for i in 1200:
		if _d.scene == null or not is_instance_valid(_d.scene):
			break
		if i % 30 == 29:
			await _press(KEY_ENTER)
		await get_tree().process_frame
	await _fight(boss)
	if _fail > 0 and not _d.run.needle:
		return _finish()
	# --- the story side of the needle
	_check(_d.run.needle, "run.needle is true after Кощей fell (set by RunDirector, not by the check)")
	_check(_events().has("needle_found"), "run.story_ev holds needle_found: %s" % [_events()])
	var trig: Dictionary = Tune.table("scenes").get("triggers", {})
	var one := StoryRules.win_scenes(1, _d.run.needle, meta.story.flags, trig)
	_check(one.has("koschei_truth"), "win_scenes(1, needle, …) = %s holds koschei_truth" % [one])
	var four := StoryRules.win_scenes(meta.wins, _d.run.needle, meta.story.flags, trig)
	_check(meta.wins == 4 and ",".join(PackedStringArray(four)) == "koschei_truth,bridge_whole", "win_scenes(wins_before 4, needle, …) = %s" % [four])
	# --- the reward, the haven door: RunDirector._win plays the scenes
	ok = await _wait(func() -> bool: return _d.phase == "reward" or _d.phase == "doors" or _d.phase == "busy", 1800)
	_check(ok, "the lair clears (phase %s)" % _d.phase)
	if _d.phase == "reward" and _d.orb:
		_w.player.position = Vector2(_d.orb.position.x, Tune.f("ground_y"))
		_w.player.velocity = Vector2.ZERO
	for i in 1800:
		if _d.phase == "doors":
			break
		if _d.screen != null and i % 20 == 19:
			_take_screen()
		await get_tree().process_frame
	_check(_d.phase == "doors" and not _d.doors.is_empty() and String(_d.doors[0].info.type) == "haven", "the lair opens the haven door")
	if _d.phase != "doors":
		return _finish()
	_d.enter_door(0)
	var truth_seen := false
	var fin: Finale = null
	for i in 6000:
		fin = _finale()
		if fin != null:
			break
		var sc := _d.scene
		if sc is StoryScene and is_instance_valid(sc) and String(sc.name) == "StoryScene_koschei_truth" and not truth_seen:
			truth_seen = true
			await _frames(40)
			await _shot("needle-07-koschei-truth.png")
		if sc != null and is_instance_valid(sc) and i % 30 == 29:
			await _press(KEY_ENTER)
		await get_tree().process_frame
	_check(truth_seen or meta.story.flags.has("koschei_truth_seen"), "koschei_truth played before the finale")
	_check(fin != null, "the Finale (bridge_whole) starts after the needle win with meta.wins = 4")
	if fin != null:
		await _frames(60)
		await _shot("needle-08-finale.png")
	_finish()

## The fight: walk to goal_rect(), swing at it; hurt him only by Hit when he can
## take it (phases 1 and 3, the needle window), never touching the chain.
func _fight(boss: KoscheiBoss) -> void:
	var p := _w.player
	p.scripted = true
	var seen: Dictionary = {}
	var stuck := 0
	var last_stage := ""
	var frames := 0
	var killed_needle := false
	var assists := 0
	while is_instance_valid(boss) and frames < FIGHT_FRAMES:
		frames += 1
		p.hp = maxf(p.hp, Legacy.max_hp() * 0.8)
		p.inv = maxf(p.inv, 0.2)
		if boss.dead:
			break
		var stage := String(boss.quest.get("stage", "")) if boss.phase == 2 else ""
		if stage != last_stage:
			if stage != "":
				_note("phase 2 chain: %s (attack log tail %s)" % [stage, boss.attack_log.slice(-3)])
			last_stage = stage
			stuck = 0
		if boss.phase == 2 and stage != "" and not seen.has(stage):
			seen[stage] = true
			var n := { "chest": 2, "hare": 3, "duck": 4, "egg": 5, "needle": 6 }
			await _frames(4)
			await _shot("needle-%02d-%s.png" % [int(n.get(stage, 9)), stage])
		var r: Rect2 = boss.goal_rect()
		var tx := r.get_center().x
		var dx := tx - p.position.x
		stuck += 1
		# the hare and the duck run: after 4 s without reaching it the hero steps up
		if boss.phase == 2 and stage in ["chest", "hare", "duck", "egg"] and stuck > 240:
			p.position.x = tx - 40.0 * signf(dx if dx != 0.0 else 1.0)
			p.velocity = Vector2.ZERO
			stuck = 200
			assists += 1
		var near := absf(dx) < 80.0
		p.fake = { &"move_right": dx > 60.0, &"move_left": dx < -60.0, &"strike": near and frames % 14 < 7 }
		var can_hurt := boss.phase != 2 or boss.mortal_t > 0.0
		if can_hurt and frames % BLOW_GAP == 0 and not boss.in_stage():
			var h := Hit.make(Hit.Kind.STRIKE, boss.max_hp / 50.0, p.position.x, 0.0)
			h.source = p
			boss.hurt(h)
		if boss.needle_broken:
			killed_needle = true
		await get_tree().physics_frame
	p.fake = {}
	_note("hero stepped up to a running chain item %d times (position only; every chain step is a real swing)" % assists)
	_check(killed_needle, "the hero's swings broke the chain to the needle (needle_broken)")
	for s: String in ["chest", "hare", "duck", "egg", "needle"]:
		_check(seen.has(s) or boss.attack_log.has(s), "chain step %s reached (attack log %s)" % [s, boss.attack_log.filter(func(a: String) -> bool: return a in KoscheiBoss.CHAIN)])
	_check(is_instance_valid(boss) and boss.dead, "Кощей fell in %d frames (phase %d)" % [frames, boss.phase if is_instance_valid(boss) else -1])
	if not is_instance_valid(boss):
		return
	await _frames(20)
	await _shot("needle-06b-kneel.png")
	# the finisher: step up and press interact (BossFinisher)
	for i in 600:
		if not is_instance_valid(boss) or not BossFinisher.busy(get_tree()):
			break
		p.position = Vector2(boss.position.x - 150.0, Tune.f("ground_y"))
		p.velocity = Vector2.ZERO
		if i % 30 == 5:
			Input.action_press(&"interact")
		elif i % 30 == 8:
			Input.action_release(&"interact")
		await get_tree().physics_frame
	p.scripted = false

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("needle-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	get_tree().paused = false
	CheckExit.quit(self, 1 if _fail > 0 else 0)
