## Plays a story scene as a list of steps (assets/data/scenes.json; design/
## narrative/prologue-and-endings.md §0: one event per step). Lines go through
## the base DialogueBox (mouse / gamepad / keyboard confirm), hero steps read
## dialogue.json hero_lines, cards are centred text on black. Used by Prologue
## for its spoken parts and on its own for the first-win scene (§2, minimal
## text version). Emits `finished` and frees itself; `sets` flags go to
## meta.story.flags at the end.
## The story-layer scenes (assets/data/navi_scenes.json, design/narrative/
## story-layers.md §6) play through navi(): the same step kinds plus {cue, t}
## (a staging direction: a dusk tint and its text as an italic caption), {prompt: label} (waits for the
## interact key, StoryPrompt), {choice: [{label, ru, sets}]} (two buttons, the
## hero says the picked ru, its flags are set) and an optional `if`
## {flags_all, flags_none} on any step (the step is skipped when it fails).
class_name StoryScene
extends Node

## The last step was played.
signal finished
## A step started (index, step) — the story check listens.
signal step_started(i: int, step: Dictionary)
## Music beat (audio-director AU-01): "*" at the start, "step_<i>" on each step
## played; MusicPlayer.on_beat reads scenes.json <story_id>.music[name].
signal beat(name: String)

var world: Node
var meta: MetaState
var steps: Array = []
var sets: Array = []
## Black backdrop behind the boxes (whole-scene cut, not over the game).
var black: bool = false
## Name of the hero in his lines (the prologue calls him «Страж»).
var hero_name: String = ""
## Open box or card, null when none.
var current: Control
## The needle was broken this run (steps with "if": {"needle": ...}).
var needle: bool = false
## Steps actually played, in order (checks and tests read it).
var played: Array = []
## Id of the navi_scenes.json scene (navi() scenes), "" for the old ones.
var scene_id: String = ""
## scenes.json id of a named() / first_win() scene (its `music` row), "" otherwise.
var story_id: String = ""
## Speaker names / colours: navi_scenes.json first, scenes.json as fallback.
var names: Dictionary = {}
var colours: Dictionary = {}
## True: the tree stays paused for the whole scene (cues and prompts too), so
## the base or the lair does not move between the lines (navi() scenes).
var hold: bool = false
## Seconds the scene waits unpaused before its first step (the new room's
## camera settles); navi() scenes over the base / lair: tuning navi_scene_delay.
var delay: float = 0.0
## Option index of the last choice step (-1 = none yet).
var last_choice: int = -1
var _back: CanvasLayer
var _tint: ColorRect

## Scene `id` of scenes.json (its "steps" and "sets") for `p_world`; `p_black`
## puts it on black. Redesign Н-1: koschei_first, koschei_truth, ending,
## epilogue_base and first_win all go through here.
static func named(p_world: Node, p_meta: MetaState, id: String, p_black: bool = true, p_needle: bool = false) -> StoryScene:
	var row: Dictionary = Tune.table("scenes").get(id, {})
	var s := StoryScene.new()
	s.name = "StoryScene_" + id
	s.story_id = id
	s.world = p_world
	s.meta = p_meta
	s.steps = row.get("steps", [])
	s.sets = row.get("sets", [])
	s.black = p_black
	s.needle = p_needle
	return s

## The first-win scene (§2) for `p_world`, black backdrop.
static func first_win(p_world: Node, p_meta: MetaState) -> StoryScene:
	var row: Dictionary = Tune.table("scenes").get("first_win", {})
	var s := StoryScene.new()
	s.story_id = "first_win"
	s.world = p_world
	s.meta = p_meta
	s.steps = row.get("steps", [])
	s.sets = row.get("sets", [])
	s.black = true
	s.hero_name = "Нитка"
	return s

## Scene `id` of navi_scenes.json for `p_world`. Black backdrop unless it
## plays over the base or the lair (trigger on base_visit / lair). Its `sets`
## are not applied here: the caller runs NaviStory.mark_seen on `finished`.
static func navi(p_world: Node, p_meta: MetaState, id: String) -> StoryScene:
	var t := Tune.table("navi_scenes")
	var row: Dictionary = NaviStory.scenes(t).get(id, {})
	var s := StoryScene.new()
	s.world = p_world
	s.meta = p_meta
	s.scene_id = id
	s.steps = row.get("steps", [])
	var on := String((row.get("trigger", {}) as Dictionary).get("on", "base_visit"))
	s.black = not on in ["base_visit", "lair"]
	s.hold = true
	s.delay = 0.0 if s.black else Tune.f("navi_scene_delay")
	s.names = (Tune.table("scenes").get("names", {}) as Dictionary).merged(t.get("names", {}), true)
	s.colours = (Tune.table("scenes").get("colours", {}) as Dictionary).merged(t.get("colours", {}), true)
	return s

## The next ready navi scene for moment `on` (NaviStory.next_scene: file
## order, one per call), or null when none. Its end marks it seen (mark_seen,
## its `sets` flags); the caller adds it to the tree and writes the save.
static func navi_for(p_world: Node, p_meta: MetaState, on: String, boss: String = "") -> StoryScene:
	var id := NaviStory.next_scene(Tune.table("navi_scenes"), on, p_meta, boss)
	return navi(p_world, p_meta, id) if id != "" else null

## True when the step's `if` {flags_all, flags_none} holds for `flags`
## (a step without `if` always plays). Pure.
static func step_ok(step: Dictionary, flags: Dictionary) -> bool:
	var c: Dictionary = step.get("if", {})
	for f: String in c.get("flags_all", []):
		if not flags.has(f):
			return false
	for f: String in c.get("flags_none", []):
		if flags.has(f):
			return false
	return true

## Kind of a step: wait, card, cue, prompt, choice, hero (hero_lines key) or
## line ({who, ru}). Pure.
static func step_kind(step: Dictionary) -> String:
	for k: String in ["wait", "card", "cue", "prompt", "choice", "hero"]:
		if step.has(k):
			return k
	return "line"

## A choice step was answered with option `i`: sets the option's flags in
## meta.story.flags and returns it ({label, ru, sets}; {} when out of range).
static func apply_choice(step: Dictionary, i: int, p_meta: MetaState) -> Dictionary:
	var opts: Array = step.get("choice", [])
	if i < 0 or i >= opts.size():
		return {}
	var o: Dictionary = opts[i]
	for f: String in o.get("sets", []):
		(p_meta.story.flags as Dictionary)[f] = true
	return o

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if names.is_empty():
		names = Tune.table("scenes").get("names", {})
		colours = Tune.table("scenes").get("colours", {})
	if hold and delay <= 0.0 and is_inside_tree():
		get_tree().paused = true
	if black:
		_back = CanvasLayer.new()
		_back.layer = 24
		var r := ColorRect.new()
		r.color = Color("#05070A")
		r.size = Vector2(1920, 1080)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_back.add_child(r)
		add_child(_back)
	_run.call_deferred()

func _run() -> void:
	beat.emit("*")
	if delay > 0.0:
		await get_tree().create_timer(delay, false).timeout
		if hold:
			get_tree().paused = true
	for i in steps.size():
		# Redesign Н-1: "if" (flags_all / flags_none / needle) skips a step;
		# flags are read live, so a choice earlier in the scene steers later steps.
		if not StoryRules.step_ok(steps[i], meta.story.flags, needle):
			continue
		played.append(steps[i])
		step_started.emit(i, steps[i])
		beat.emit("step_%d" % i)
		await play_step(steps[i])
		# a step's own "sets" land as soon as it played (first_win: Доля names
		# him, so his answer at step 12 is already Ждан's, not Нитка's)
		for f: String in (steps[i] as Dictionary).get("sets", []):
			meta.story.flags[f] = true
		if hold:
			get_tree().paused = true
	for f: String in sets:
		meta.story.flags[f] = true
	if scene_id != "":
		NaviStory.mark_seen(scene_id, NaviStory.scenes(Tune.table("navi_scenes")).get(scene_id, {}), meta)
	if hold:
		get_tree().paused = false
	finished.emit()
	queue_free()

## Plays one step; returns when it is over.
func play_step(step: Dictionary) -> void:
	if step.has("wait"):
		await get_tree().create_timer(float(step.wait), hold).timeout
		return
	if step.has("cue"):
		await _cue(float(step.get("t", 1.0)), String(step.cue))
		return
	if step.has("prompt"):
		var p := StoryPrompt.new()
		p.label = String(step.prompt)
		current = p
		_show(p, 26)
		await p.closed
		current = null
		return
	if step.has("choice") and step.choice is Array:  # navi_scenes: the hero's two buttons
		await _choice(step)
		return
	if step.has("card"):
		var c := StoryCard.new()
		c.text = String(step.card)
		c.sub = String(step.get("sub", ""))
		c.time = float(step.get("t", 3.0))
		current = c
		_show(c, 27)
		await c.closed
		current = null
		return
	var speaker := ""
	var text := ""
	var col := Color("#FFC94A")
	var pid := "hero"  # whose portrait (NpcPortrait id), "" = none
	if step.has("hero"):
		var l := StoryRules.hero_line(StoryRules.hero_bank(), String(step.hero), meta.story.said)
		if l.is_empty():
			return
		StoryRules.note_hero_line(meta, l)
		speaker = hero_speaker(hero_name, meta.story.flags)
		text = String(l.get("ru", ""))
		col = Color("#9FC6E0")
	else:
		var who := String(step.get("who", ""))
		pid = who
		speaker = String(names.get(who, who))
		text = String(step.get("ru", ""))
		var cs := String(colours.get(who, ""))
		if cs != "":
			col = Color(cs)
		elif who == "hero":
			col = Color("#9FC6E0")
		if step.has("head"):  # r4 ТЗ-WR-01: one of Горыныч's heads speaks
			var hp := StoryRules.chorus_parts({ "parts": [{ "head": String(step.head), "ru": text }] }, StoryRules.chorus_cfg())
			speaker = String(hp[0].name)
			col = hp[0].colour
	if step.has("choice"):  # §4.3.11: the one two-button choice («перейти / остаться»)
		var ids: Array = []
		var opts: PackedStringArray = []
		for o: Dictionary in step.get("options", []):
			ids.append(String(o.get("id", "")))
			opts.append(String(o.get("ru", "")))
		var k := await _line(speaker, text, col, opts, pid)
		if k >= 0 and k < ids.size():
			StoryRules.choose(meta, String(step.choice), String(ids[k]))
		return
	await _line(speaker, text, col, PackedStringArray(), pid)

## The hero's name over his line: «Ждан» once hero_named is set (also over a
## scene that started as «Нитка»), else `fixed` (the prologue's «Страж»), else
## «Нитка». Pure.
static func hero_speaker(fixed: String, flags: Dictionary) -> String:
	if flags.has("hero_named") and fixed in ["", "Нитка"]:
		return "Ждан"
	return fixed if fixed != "" else "Нитка"

## One line in the dialogue box; returns when it closed. `who` is the speaker's
## navi_scenes.json id: its painted portrait (NpcPortrait) shows beside the box
## when it has one (NPC portraits thread 2026-11-30: story scenes showed none).
func _line(speaker: String, text: String, col: Color, options: PackedStringArray = [], who: String = "") -> int:
	var box := DialogueBox.new()
	box.speaker = speaker
	if who != "":
		box.portrait = NpcPortrait.for_npc(who)
	box.text = text
	box.speaker_colour = col
	box.options = options
	# UX review 2026-11-29: over the live scene the bottom box hid the speakers.
	box.top = not black
	var pick := [0]
	box.picked.connect(func(i: int) -> void: pick[0] = i)
	current = box
	_show(box, 26)
	await box.closed
	current = null
	if hold:
		get_tree().paused = true
	await get_tree().create_timer(0.05, hold).timeout
	return pick[0]

## A choice step: the hero's two buttons, then the hero says the picked line.
func _choice(step: Dictionary) -> void:
	var labels: PackedStringArray = []
	for o: Dictionary in step.get("choice", []):
		labels.append(String(o.get("label", "")))
	var hero := String(names.get("hero", "Ждан"))
	var i := await _line(hero, "", Color("#9FC6E0"), labels, "hero")
	last_choice = i
	var o := apply_choice(step, i, meta)
	if String(o.get("ru", "")) != "":
		await _line(hero, String(o.ru), Color("#9FC6E0"), PackedStringArray(), "hero")

## The cue caption shown last (checks and tests read it), null before any.
var caption: StoryCaption

## A staging direction: a faint dusk tint over the scene and the cue's `text` as
## an italic narration caption (StoryCaption; review engagement #2: the payoffs
## carried by cues were invisible), for the step's `t` s, stretched to tuning
## navi_cue_min / the reading speed navi_cue_cps when the text is long. The
## scene waits for the caption's `done`: the interact key taps it on early or
## holds it (review2 engagement B3).
func _cue(t: float, text: String = "") -> void:
	if text != "":
		t = StoryCaption.duration(text, t, Tune.f("navi_cue_min"), Tune.f("navi_cue_cps"))
		var cl := CanvasLayer.new()
		cl.layer = 25
		caption = StoryCaption.make(text, t, black)
		caption.grace_max = Tune.f("navi_cue_grace")
		cl.add_child(caption)
		add_child(cl)
		caption.tree_exited.connect(cl.queue_free)
	if _tint == null:
		var cl := CanvasLayer.new()
		cl.layer = 23
		_tint = ColorRect.new()
		_tint.color = Color(0.04, 0.06, 0.12, 0.0)
		_tint.size = Vector2(1920, 1080)
		_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_child(_tint)
		add_child(cl)
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_tint, "color:a", 0.22, minf(t * 0.4, 0.6))
	if text != "" and caption != null:
		await caption.done
	else:
		await get_tree().create_timer(t, hold).timeout
	if tw.is_valid():
		tw.kill()
	var out := create_tween()
	out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	out.tween_property(_tint, "color:a", 0.0, 0.3)

func _show(c: Control, layer: int) -> void:
	if world and world.has_method("show_screen"):
		world.show_screen(c, layer)
	else:
		add_child(c)
