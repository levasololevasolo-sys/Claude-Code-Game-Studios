## Scripted check of ТЗ narrative-director N-1 / N-2 / N-3 / N-6 (round 3):
## 1) the death line with its speaker: a Коробейник stands by the hero (his tag
##    shows), then the red thread pulls with a Вран line of the Кощеево
##    царство — the name «Пряха», her portrait, no tag (death-pull-speaker.png);
## 2) the six death scenes (navi_scenes.json nd_*): the first one through the
##    base visit queue, then each one played, a shot of a line of each;
## 3) «Летопись Нави»: «Нити» with killer threads and «Находки» with an answer.
## Started by world.gd with `-- --death-story-check=<dir>`; run with
## `--fresh --save=user://death_story_check.json`.
extends Node

var out_dir: String = "user://death_story_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[death-story-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

## Plays scene `sc` through, a shot of its step `shot_i` as `file`.
func _play(sc: StoryScene, shot_i: int, file: String) -> int:
	var steps := [0]
	sc.step_started.connect(func(_i: int, _st: Dictionary) -> void: steps[0] += 1)
	var shot := false
	for i in 20000:
		if not is_instance_valid(sc):
			break
		var o := sc.current
		if o == null or not is_instance_valid(o):
			await get_tree().process_frame
			continue
		await _frames(30)
		if not is_instance_valid(o):
			continue
		if not shot and steps[0] - 1 >= shot_i and (o is DialogueBox or o is StoryCard):
			await _shot(file)
			shot = true
		if o is DialogueBox:
			_note("  %s: %s" % [(o as DialogueBox).speaker, (o as DialogueBox).text])
			(o as DialogueBox).confirm()
		elif o is StoryCard:
			_note("  card %s" % (o as StoryCard).text)
			(o as StoryCard).close()
		await _frames(3)
	return steps[0]

func _run() -> void:
	_d = _w.director
	var game: Node = get_node("/root/Game")
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
	await _frames(30)
	var m: MetaState = game.meta
	# 1) N-3: the death line has its speaker; the trader's tag hides
	var pd := Peddler.new()
	pd.world = _w
	pd.position = _w.player.position + Vector2(260, 0)
	_w.player.get_parent().add_child(pd)
	await _frames(20)
	_d.run.tier = 5
	_d.run.killer_id = "vran"
	_d.call("_death_pull")
	ok = await _wait(func() -> bool: return not _w.find_children("*", "DeathPull", true, false).is_empty(), 60)
	var dp: DeathPull = _w.find_children("*", "DeathPull", true, false)[0] as DeathPull if ok else null
	_check(ok, "the death pull shows")
	if ok:
		_check(dp.speaker == "Пряха" and dp.npc == "dolya", "the line has its speaker (%s / %s)" % [dp.speaker, dp.npc])
		_check(dp.line.contains("Ворон") or dp.line.contains("Угли"), "a Вран line: %s" % dp.line)
		_check(DeathPull.showing(), "the run's name tags are hidden")
		await _wait(func() -> bool: return not is_instance_valid(dp) or dp._t >= 1.1, 600)
		_check(is_instance_valid(dp) and dp._face != null, "the portrait is shown")
		_check(is_instance_valid(dp) and dp._name != null and dp._name.modulate.a > 0.9, "the name is shown")
		await _shot("death-pull-speaker.png")
	await _wait(func() -> bool: return not DeathPull.showing(), 400)
	pd.queue_free()
	get_tree().paused = false
	# 2) N-1: six death scenes; the first through the base visit queue
	m.wins = 0
	m.story["deaths"] = 3
	m.story["death_streak"] = 3
	m.story["deaths_by"] = {}
	# the Mokosh offer of this streak counts as made: in the game it waits for
	# the scene to end; here the next scenes are not the base's, so it would
	# hang over them. It is shown on its own below.
	m.story["mokosh_asked"] = 3
	_d.enter_base()
	ok = await _wait(func() -> bool: return _d.base != null and _d.base.story != null, 400)
	_check(ok and _d.base.story.scene_id == "nd_d03_uzel", "3 deaths: the base visit plays «Узел»")
	if ok:
		_check(await _play(_d.base.story, 1, "death-scene-nd_d03_uzel.png") >= 4, "«Узел» played through")
	var setups := {
		"nd_d08_nedolya": { "deaths": 8 },
		"nd_kik3": { "deaths": 9, "deaths_by": { "kikimora": 3 } },
		"nd_mor3": { "deaths": 12, "deaths_by": { "morena": 3 } },
		"nd_streak5": { "deaths": 13, "death_streak": 5 },
		"nd_kos2": { "deaths": 15, "deaths_by": { "koschei": 2 } },
	}
	for id: String in setups:
		for k: String in setups[id]:
			m.story[k] = setups[id][k] if not setups[id][k] is Dictionary else (setups[id][k] as Dictionary).duplicate()
		var nxt := NaviStory.next_scene(Tune.table("navi_scenes"), "base_visit", m)
		_check(nxt == id, "next death scene is %s (%s)" % [id, nxt])
		get_tree().paused = false
		var sc := StoryScene.navi(_w, m, id)
		sc.finished.connect(func() -> void: pass)
		_w.add_child(sc)
		_check(await _play(sc, 1, "death-scene-%s.png" % id) >= 4, "%s played through" % id)
		get_tree().paused = false
		await _frames(10)
	# 2b) Пряха's «Нить Мокоши» offer (base.gd), alone: the buttons sit under
	# the wrapped line (they overlapped it on death-scene-nd_kos2.png)
	m.story["death_streak"] = 3
	m.story["mokosh_asked"] = 0
	var cur_diff := m.difficulty
	_d.base.call("_mokosh_offer")
	ok = await _wait(func() -> bool: return _d.base.screen is DialogueBox and not (_d.base.screen as DialogueBox).options.is_empty(), 600)
	_check(ok, "Пряха offers «Нить Мокоши»")
	if ok:
		var db := _d.base.screen as DialogueBox
		await _frames(30)
		var lab: Label = db.get_child(0) as Label
		var text_r := Rect2(lab.position, Vector2(lab.size.x, lab.get_line_count() * lab.get_line_height()))
		var clear := true
		for r: Rect2 in db.option_rects():
			clear = clear and not r.intersects(text_r) and db.box().encloses(r) and not r.intersects(db.portrait_rect().grow(14))
		_check(clear, "Mokosh buttons clear of the text and the portrait, inside the box (text %s, box %s)" % [text_r, db.box()])
		await _shot("mokosh-offer.png")
		db.selected = 1
		db.confirm()
		await _frames(10)
		_check(m.difficulty == cur_diff, "«Сам дойду» keeps the difficulty")
	get_tree().paused = false
	# 3) N-2 / N-6: the codex
	var data := Tune.table("dialogue")
	for i in 3:
		DialogueRules.record_run(m, "dead", { "tier": 1, "killer_id": "kikimora" }, {}, data)
	DialogueRules.record_run(m, "dead", { "tier": 1, "killer_id": "trap" }, {}, data)
	StoryRules.note_lore(m, "lore_swamp_cradle")
	StoryRules.note_lore(m, "lore_swamp_scythe")
	var layer := CanvasLayer.new()
	layer.layer = 90
	_w.add_child(layer)
	var cx := CodexScreen.new()
	cx.meta = m
	layer.add_child(cx)
	await _frames(4)
	cx.show_tab(CodexScreen.TABS.find("threads"))
	var ti := cx.entries.find_custom(func(e: Dictionary) -> bool: return String(e.title).contains("Кикимора"))
	cx.sel = maxi(ti, 0)
	cx.queue_redraw()
	await _frames(4)
	await _shot("codex-threads-killer.png")
	var c := CodexScreen.counts(cx.entries)
	_check(c.y >= 45 and c.x == 6, "«Нити» %d/%d (swamp 1-3, Кикимора 1-2, Ловушка)" % [c.x, c.y])
	cx.show_tab(CodexScreen.TABS.find("letters"))
	var li := cx.entries.find_custom(func(e: Dictionary) -> bool: return e.known and String(e.text).contains("Пряха: «"))
	_check(li >= 0, "a find shows Пряха's answer")
	cx.sel = maxi(li, 0)
	cx.queue_redraw()
	await _frames(4)
	await _shot("codex-finds-answer.png")
	cx.close()
	_finish()

func _finish() -> void:
	_note("DONE: %d failure(s)" % _fail)
	var f := FileAccess.open(out_dir.path_join("death-story-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log))
	CheckExit.quit(self, 1 if _fail > 0 else 0)
