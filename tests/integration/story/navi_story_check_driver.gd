## Scripted check of the story-layer scenes (design/narrative/story-layers.md
## §6): sets a save on win 6 / виток 6, enters the base «Застава» and plays
## «Не сейчас» (nv_s06_ne_seichas) through, confirming every box and card;
## then forces the flags of «Деды» (nv_true_dedy) and plays it up to the
## «[E] Посмотреть вниз» prompt. Saves <out_dir>/story-s06-cue.png (the first
## staging tint), story-s06-potap.png, story-s06-morena.png, story-s06-card.png,
## story-dedy-prompt.png and navi-story-check-log.txt. Started by world.gd with
## `-- --navi-story-check=<dir>`; run with `--fresh --save=user://navi_story_check.json`.
extends Node

var out_dir: String = "user://navi_story_check"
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
	print("[navi-story-check] ", s)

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

## Plays `sc` through: each box / card is closed after a moment, `shots` maps a
## step text fragment to a screenshot file; stops at a prompt when `stop_at_prompt`.
func _play(sc: StoryScene, shots: Dictionary, stop_at_prompt: bool) -> Array:
	var seen: Array = []
	var cue_shot := String(shots.get("@cue", ""))
	sc.step_started.connect(func(_i: int, st: Dictionary) -> void: seen.append(st))
	for i in 20000:
		if not is_instance_valid(sc):
			break
		if cue_shot != "" and not seen.is_empty() and (seen.back() as Dictionary).has("cue"):
			await _frames(30)
			if sc.caption != null and is_instance_valid(sc.caption):
				_note("  caption «%s» at %s size %s alpha %.2f" % [sc.caption.text, sc.caption.position, sc.caption.size, sc.caption.modulate.a])
			await _shot(cue_shot)
			cue_shot = ""
		var o := sc.current
		if o == null or not is_instance_valid(o):
			await get_tree().process_frame
			continue
		await _frames(20)
		var txt := ""
		if o is DialogueBox:
			txt = (o as DialogueBox).speaker + ": " + (o as DialogueBox).text
		elif o is StoryCard:
			txt = "card " + (o as StoryCard).text
		elif o is StoryPrompt:
			txt = "prompt " + (o as StoryPrompt).label
		_note("  " + txt + ("   [hero %s, paused %s]" % [_w.player.position if _w.player else Vector2.ZERO, get_tree().paused]))
		for frag: String in shots:
			if frag != "@cue" and txt.contains(frag):
				await _shot(String(shots[frag]))
				shots.erase(frag)
				break
		if o is StoryPrompt and stop_at_prompt:
			return seen
		if not is_instance_valid(o):
			continue
		if o is DialogueBox:
			(o as DialogueBox).confirm()
		elif o is StoryCard:
			(o as StoryCard).close()
		elif o is StoryPrompt:
			(o as StoryPrompt).press()
		await _frames(3)
	return seen

func _run() -> void:
	_d = _w.director
	var game: Node = get_node("/root/Game")
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
	await _frames(5)
	# Arrange: a veteran on win 6, виток 6
	var m: MetaState = game.meta
	m.wins = 6
	m.runs = 28
	m.bosses = { "kikimora": 6, "likho": 6, "yaga": 6, "morena": 6, "gorynych": 6, "koschei": 6 }
	m.extra["navi"] = { "max": 6, "pick": 6 }
	for f: String in ["prologue_seen", "first_win_seen", "hero_named", "finale_seen", "ending_stayed"]:
		m.story.flags[f] = true
	m.story["visits"] = 30
	# «Дальше» (first in the file since review2 logic B11) already played
	m.story.flags["nv_s05_seen"] = true
	m.story["navi_scenes"] = { "nv_s05_dalshe": true }
	_d.enter_base()
	ok = await _wait(func() -> bool: return _d.base != null and _d.base.story != null, 300)
	_check(ok, "the base visit on win 6 plays a navi scene")
	if not ok:
		return _finish()
	var sc: StoryScene = _d.base.story
	_check(sc.scene_id == "nv_s06_ne_seichas", "it is «Не сейчас» (%s)" % sc.scene_id)
	# review3 logic N2: the visit's lines are picked after the scene, not before
	_check(not _d.base.planned and _d.base.picked.is_empty(), "no line is picked while the scene plays")
	var seen := await _play(sc, { "@cue": "story-s06-cue.png", "Сядь.": "story-s06-potap.png",
		"Не сейчас. Тебя ждут": "story-s06-morena.png", "card Не сейчас": "story-s06-card.png" }, false)
	await _frames(60)
	await _shot("story-s06-after.png")
	_check(m.story.flags.has("nv_s06_seen"), "scene flags set")
	_check((m.story.get("navi_scenes", {}) as Dictionary).has("nv_s06_ne_seichas"), "scene marked seen")
	_check(_d.base.story == null, "the base is free to talk again")
	_check(_d.base.planned and not _d.base.picked.is_empty(), "the lines are picked once the scene finished (%d NPCs)" % _d.base.picked.size())
	var s06_follow: Array = (_d.base.picked.values() + _d.base.leads.values().reduce(func(a: Array, b: Array) -> Array: return a + b, [])).filter(func(l: Dictionary) -> bool: return String(l.get("id", "")).ends_with("_s06") or String(l.get("id", "")).ends_with("_s06b"))
	_check(not s06_follow.is_empty(), "a follow-up of «Не сейчас» can play on the same visit (%s)" % ", ".join(s06_follow.map(func(l: Dictionary) -> String: return String(l.id))))
	var skipped := seen.filter(func(st: Dictionary) -> bool: return String(st.get("ru", "")).begins_with("Один раз донёс"))
	_check(skipped.is_empty(), "the potap_forgiven branch is skipped without the flag")
	var sd := SaveFile.read(game.save_path)
	_check(sd.get("meta") is Dictionary and ((sd.meta.story as Dictionary).get("navi_scenes", {}) as Dictionary).has("nv_s06_ne_seichas"), "the save holds the seen scene")
	# one scene per visit: «Не сейчас» is done, «Лица» waits for win 7 (only the
	# post-finale hook nv_s05_dalshe may be next)
	var nxt := NaviStory.next_scene(Tune.table("navi_scenes"), "base_visit", m)
	_check(nxt in ["", "nv_s05_dalshe"], "one scene per visit: the next is not s06/s07 (%s)" % nxt)
	# Деды: force the flags, play to the prompt
	m.wins = 19  # the 20th clear is being scored
	m.extra["navi"] = { "max": 19, "pick": 19 }
	for f: String in ["nv_b19_seen", "nv_v15_ready", "nv_girl_found", "nv_koschei_named"]:
		m.story.flags[f] = true
	var id := NaviStory.next_scene(Tune.table("navi_scenes"), "win", m)
	_check(id == "nv_true_dedy", "the 20th clear on виток 19 with the flags gives «Деды» (%s)" % id)
	var dd := StoryScene.navi(_w, m, "nv_true_dedy")
	_w.add_child(dd)
	await _play(dd, { "@cue": "storyfix-cue-dedy.png", "card Деды": "story-dedy-card.png", "prompt Пустить": "story-dedy-pustit.png" }, true)
	_check(is_instance_valid(dd) and dd.current is StoryPrompt and (dd.current as StoryPrompt).label == "Пустить", "«Деды» waits on [E] Пустить (review3 engagement B3)")
	if is_instance_valid(dd):
		await _frames(60)
		_check(dd.current is StoryPrompt, "the prompt still waits after 60 frames")
		(dd.current as StoryPrompt).press()
		await _frames(10)
		_check(not (dd.current is StoryPrompt), "the press moves the scene on")
		# the cue steps after the prompt now show their text (review: cues were invisible)
		var cues := [0]
		dd.step_started.connect(func(_i: int, st: Dictionary) -> void:
			if st.has("cue"):
				cues[0] += 1)
		await _play(dd, { "@cue": "storyfix-cue-caption.png", "Тулуп мой нашёлся": "story-dedy-spoon.png", "Позвали-таки": "story-dedy-yaga.png",
			"prompt Посмотреть вниз": "story-dedy-prompt.png", "И ложку держи": "story-dedy-girl.png", "card Каша остыла": "story-dedy-end.png" }, false)
		_check(cues[0] > 0, "the rest of «Деды» played %d cue captions" % cues[0])
	get_tree().paused = false
	await _frames(5)
	# review2 engagement B3: a tap of [E] moves a caption on before its time
	var cs := StoryScene.new()
	cs.world = _w
	cs.meta = m
	cs.hold = true
	cs.steps = [{ "cue": "Лица на перилах открывают глаза, одно за другим. Двенадцатое не открывает.", "t": 1.0 }]
	var cdone := [false]
	cs.finished.connect(func() -> void: cdone[0] = true)
	var t0 := Time.get_ticks_msec()
	_w.add_child(cs)
	await _wait(func() -> bool: return not is_instance_valid(cs) or cs.caption != null, 120)
	# review3 engagement B8: a habitual tap right after the caption opens does not end it
	await _frames(2)
	var cap: StoryCaption = cs.caption if is_instance_valid(cs) else null
	var t_press := cap._t if cap != null else -1.0
	Input.action_press(&"interact")
	await _frames(1)
	Input.action_release(&"interact")
	await _frames(2)
	_check(cap != null and not cdone[0] and t_press < cap.grace(), "a tap %.2f s into the caption (grace %.1f s) does not end it" % [t_press, cap.grace() if cap != null else -1.0])
	var full := cap.time if cap != null else 0.0
	_note("  tap check: caption %.1f s, scene alive %s after %d ms" % [full, is_instance_valid(cs), Time.get_ticks_msec() - t0])
	await _wait(func() -> bool: return cap == null or not is_instance_valid(cap) or cap._t >= cap.grace() + 0.1, 600)
	Input.action_press(&"interact")
	await _frames(3)
	Input.action_release(&"interact")
	var tapped := await _wait(func() -> bool: return cdone[0], 30)
	_check(full >= 5.0 and tapped and Time.get_ticks_msec() - t0 < int(full * 1000.0), "a tap of [E] ends a %.1f s caption early (%d ms)" % [full, Time.get_ticks_msec() - t0])
	get_tree().paused = false
	await _frames(5)
	# The Горыныч choice (review canon #1): due once won_4 is scored and neither flag is set.
	for s in get_tree().root.find_children("*", "StoryCaption", true, false):
		s.queue_free()
	m.story.flags.erase("gorynych_freed")
	m.story.flags.erase("gorynych_killed")
	m.story.said.erase("choice:gor_choice")
	m.story.said.erase("gor_choice")
	m.story.flags["won_4"] = true
	var offer := StoryRules.gor_choice_offer(m, StoryRules.boss_bank(), 3)
	_check(String(offer.get("id", "")) == "gor_choice", "the Змей's choice is due after win 4 (%s)" % offer.get("id", ""))
	_d.call("_gor_choice", offer)
	# r4 ТЗ-WR-01: the heads speak one box each first; read them through
	# (close each line box), the two buttons come with the last part.
	var heads := [0]
	var box_ok := await _wait(func() -> bool:
		var b := _d.screen as DialogueBox
		if b != null and b.options.is_empty() and b.is_inside_tree() and not b.is_queued_for_deletion():
			heads[0] += 1
			b.close()
		return b != null and b.options.size() == 2, 600)
	_note("  chorus: %d head line(s) before the choice" % heads[0])
	_check(box_ok, "the choice shows two buttons")
	if box_ok:
		await _frames(20)
		_note("  choice: %s / %s" % [(_d.screen as DialogueBox).text, ", ".join((_d.screen as DialogueBox).options)])
		await _shot("storyfix-gor-choice.png")
		(_d.screen as DialogueBox).confirm()
		await _frames(10)
		_check(m.story.flags.has("gorynych_freed"), "«Порвать цепь» sets gorynych_freed")
		_check(StoryRules.gor_choice_offer(m, StoryRules.boss_bank(), 3).is_empty(), "the choice is not offered again")
	get_tree().paused = false
	_finish()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("navi-story-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)
