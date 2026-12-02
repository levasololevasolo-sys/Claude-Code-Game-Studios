## Launch-flow check (BUG: the game started straight in location 1) and the
## redesign И-3 clock (first launch to first fight under 60 s). Plays a normal
## launch at a player's pace: main menu -> «Новая игра» -> slot 1 -> (no
## difficulty screen: «Былина») -> the prologue, every line held for its reading
## time (READ_CPS, READ_MIN below) -> the base
## «Застава» -> the hero walks to its gate -> a run -> the first enemy within
## FIGHT_R px of the hero. The game-time seconds from the menu to that moment
## are logged and must stay under LIMIT_S. Uses the real slot files
## (user://slot_N.json), so it first deletes all 5: run it only in the cloud
## workspace, never on a player's machine. Started by world.gd with
## `-- --menu-check=<dir>`; writes menu-check-log.txt and screenshots.
extends Node

## Redesign И-3 target, s.
const LIMIT_S: float = 60.0
## A player's reading pace for Russian lines, characters per second, and the
## shortest hold of any box, s (a fast reader; a slower one skims the prologue
## once it was seen, Esc skips it then).
const READ_CPS: float = 22.0
const READ_MIN: float = 1.2
## Menu decision time per screen, s.
const MENU_T: float = 0.8
## «First fight»: an enemy this close to the hero, px.
const FIGHT_R: float = 700.0

var out_dir: String = "user://menu_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []
## Game-time clock of the paced flow, s; runs while `_clock_on`.
var clock: float = 0.0
var _clock_on: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _process(dt: float) -> void:
	if _clock_on:
		clock += dt

func _note(s: String) -> void:
	print("[menu-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Waits `s` seconds of the paced clock (process frames, works while paused).
func _hold(s: float) -> void:
	var end := clock + s
	while clock < end:
		await get_tree().process_frame

func _shot(file: String) -> void:
	var was := _clock_on
	_clock_on = false
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot " + file)
	_clock_on = was

func _find(cls: Variant) -> Node:
	for n in get_tree().root.find_children("*", "", true, false):
		if is_instance_of(n, cls):
			return n
	return null

func _wait(cond: Callable, frames: int = 600) -> bool:
	for i in frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

func _button(menu: Node, text: String) -> Button:
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text):
			return b
	return null

func _press(action_key: Key) -> void:
	var k := InputEventKey.new()
	k.keycode = action_key
	k.pressed = true
	Input.parse_input_event(k)
	await get_tree().process_frame
	var u := InputEventKey.new()
	u.keycode = action_key
	Input.parse_input_event(u)

func _interact() -> void:
	var a := InputEventAction.new()
	a.action = &"interact"
	a.pressed = true
	Input.parse_input_event(a)
	await _frames(3)
	var b := InputEventAction.new()
	b.action = &"interact"
	Input.parse_input_event(b)

## Seconds a player holds a box with `text` open.
static func read_time(text: String) -> float:
	return maxf(READ_MIN, text.length() / READ_CPS)

## Plays the prologue at the reading pace; returns when it is over.
func _play_prologue(pr: Prologue) -> void:
	var shot := false
	for i in 20000:
		if not is_instance_valid(pr):
			return
		var o: Control = pr.scene.current if pr.scene and is_instance_valid(pr.scene.current) else null
		if o != null:
			if not shot:
				await _frames(10)
				await _shot("menu-prologue.png")
				shot = true
			var txt := (o as DialogueBox).text if o is DialogueBox else ""
			await _hold(read_time(txt))
			if is_instance_valid(o):
				await _press(KEY_ENTER)
			await _frames(2)
			continue
		if pr.stage == "ask" and not pr.get("_passed"):
			await _hold(1.0)
			await _interact()
			await _frames(5)
			if is_instance_valid(pr) and pr.stage == "ask":
				pr.press_pass()
		await get_tree().process_frame

## The nearest live enemy's distance to the hero, INF when none.
func _enemy_dist() -> float:
	var p := _w.player
	if p == null or not is_instance_valid(p):
		return INF
	var best := INF
	for n in _w.find_children("*", "", true, false):
		if n is Enemy and (n as Enemy).visible:
			best = minf(best, (n as Node2D).global_position.distance_to(p.global_position))
	return best

func _run() -> void:
	var ok := await _wait(func() -> bool: return _find(MainMenu) != null)
	_ok(ok, "a normal launch opens the main menu")
	_ok(_w.director == null, "no run and no level behind the menu")
	var mm := _find(MainMenu) as MainMenu
	for i in range(1, SaveSlots.SLOTS + 1):
		SaveSlots.delete_slot(i)
	mm.last = 0
	mm.show_main()
	await _frames(5)
	_ok(_button(mm, "Продолжить") == null and _button(mm, "Новая игра") != null, "no save: no «Продолжить», «Новая игра» is there")
	await _shot("menu-main-empty.png")
	_clock_on = true
	await _hold(MENU_T)
	_button(mm, "Новая игра").pressed.emit()
	await _frames(5)
	var slots := 0
	for b in mm.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("Слот"):
			slots += 1
	_ok(slots == SaveSlots.SLOTS, "«Новая игра» lists %d slots" % slots)
	await _shot("menu-slots.png")
	await _hold(MENU_T)
	_button(mm, "Слот 1").pressed.emit()
	ok = await _wait(func() -> bool: return _find(Prologue) != null)
	_ok(ok and _find(DifficultyChoiceScreen) == null, "a new slot goes straight to the prologue, no difficulty screen (И-3)")
	_ok(Difficulty.current == String(Difficulty.table().get("default", Difficulty.DEFAULT)), "the new save plays on «%s»" % Difficulty.current)
	var t_prologue := clock
	if ok:
		await _play_prologue(_find(Prologue) as Prologue)
	_note("prologue at the reading pace: %.1f s" % (clock - t_prologue))
	ok = await _wait(func() -> bool: return _w.director != null and _w.director.phase == "base")
	_ok(ok, "after the prologue the hero is in the base «Застава», not in location 1")
	var game: Node = get_node("/root/Game")
	_ok(game.run == null, "no run is going on in the base")
	await _frames(40)
	await _shot("menu-base.png")
	_ok(not SaveSlots.slot_summary(1).is_empty(), "slot 1 is saved")
	_ok(SaveSlots.last_slot() == 1, "slot 1 is remembered as the last one")
	_clock_on = false
	var mm2 := MainMenu.new()
	_w.show_screen(mm2, 45)
	await _frames(5)
	_ok(_button(mm2, "Продолжить") != null, "with a save the menu offers «Продолжить»")
	await _shot("menu-main-continue.png")
	mm2.queue_free()
	await _frames(3)
	_clock_on = true
	var t_base := clock
	var p := _w.player
	var gate_x := 0.0
	for s in _w.director.base.stations:
		if s.id() == "gate":
			gate_x = s.position.x
	p.scripted = true
	p.fake = { "move_right": true }
	for i in 3000:
		if absf(p.position.x - gate_x) < 60.0 or p.position.x > gate_x:
			break
		await get_tree().process_frame
	p.fake = {}
	_w.director.base.use("gate")
	_note("base walk to the gate: %.1f s" % (clock - t_base))
	ok = await _wait(func() -> bool: return _w.director.run != null and _w.director.phase != "base")
	_ok(ok, "the base gate starts a run")
	var t_run := clock
	var d := INF
	# A player runs right and jumps over what stops him (a step, the slope's
	# lip of the level rework): stuck for 20 frames -> hold jump for 18.
	var last_x := -INF
	var still := 0
	var jump_left := 0
	for i in 6000:
		if not get_tree().get_nodes_in_group("modal_screens").is_empty():
			await _hold(MENU_T)
			await _press(KEY_ENTER)
			await _frames(3)
			continue
		p = _w.player
		if p and is_instance_valid(p):
			p.scripted = true
			if absf(p.position.x - last_x) < 1.0:
				still += 1
			else:
				still = 0
			last_x = p.position.x
			if still >= 20 and jump_left <= 0:
				jump_left = 18
				still = 0
			p.fake = { "move_right": true, "jump": jump_left > 0 }
			jump_left -= 1
		d = _enemy_dist()
		if d < FIGHT_R:
			break
		await get_tree().process_frame
	if p and is_instance_valid(p):
		p.fake = {}
	_clock_on = false
	_note("run start to the first enemy: %.1f s" % (clock - t_run))
	_ok(d < FIGHT_R, "an enemy is within %d px of the hero" % int(FIGHT_R))
	_ok(clock < LIMIT_S, "first launch to first fight: %.1f s (limit %d s, redesign И-3)" % [clock, int(LIMIT_S)])
	await _frames(10)
	await _shot("menu-run.png")
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("menu-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)
