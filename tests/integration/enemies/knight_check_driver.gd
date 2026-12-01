## Live check of the Навий витязь's painted animations (knight_pc.py, the PC
## sheet the user approved): a knight in front of the hero is put through each
## anim (idle, walk, wind, lunge, guard, hurt, death) and the armless walk and
## lunge; the check asserts the anim
## the knight plays (Knight.anim_key via its clock) and saves a shot of each,
## with the frame advancing. Saves <out_dir>/knight-<anim>.png and
## knight-check-log.txt. Started by world.gd with `-- --knight-check=<dir>`.
extends Node

const HERO_X: float = 520.0

var out_dir: String = "user://knight_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[knight-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _tick() -> void:
	var p := _w.player
	p.scripted = true
	p.fake = {}
	await p.stepped

func _ticks(n: int) -> void:
	for i in n:
		await _tick()

func _hero_here() -> void:
	var p := _w.player
	p.position = Vector2(HERO_X, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	p.hp = 1000.0
	p.inv = 99.0
	p.face = 1

## Holds the knight in state `s` for `n` ticks (stun, death set by the caller).
func _hold(k: Knight, s: String, n: int, sleep: bool = false) -> void:
	for i in n:
		_hero_here()
		k.asleep = sleep
		k.st = s
		k.t = 99.0
		k.cd = 99.0
		k.vel.x = 0.0
		k.position.x = HERO_X + 260.0
		await _tick()

func _run() -> void:
	await get_tree().process_frame
	for n in _w.get_children():
		if n is Enemy:
			n.queue_free()
	_hero_here()
	var g := Tune.f("ground_y")
	var k := _w.spawn_enemy(Knight.new(), Vector2(HERO_X + 260.0, g), 0, false, 3) as Knight
	k.asleep = false
	k.face = -1
	_w.cam.reset_smoothing()
	_ok(k._frames.size() >= 7, "the knight loads 7 painted anims (%d)" % k._frames.size())
	for s: String in ["idle", "walk", "wind", "lunge", "guard"]:
		# idle is how he stands asleep, before he wakes (think() turns it to walk)
		await _hold(k, s, 14, s == "idle")
		_ok(k._anim_st == s and k._anim_t > 0.1, "plays «%s» (%s, clock %.2f)" % [s, k._anim_st, k._anim_t])
		await _shot("knight-%s.png" % s)
	# the armless set, shown after the 3rd parry takes his shield arm
	k.arm_off = true
	for s: String in ["walk", "lunge"]:
		await _hold(k, s, 14)
		_ok(k._anim_st == s and k._frames.has(s + "_bare"), "plays «%s» without the arm" % s)
		await _shot("knight-%s-armless.png" % s)
	k.stun = 1.0
	await _hold(k, "walk", 4)
	_ok(k._anim_st == "hurt", "plays «hurt» while stunned (%s)" % k._anim_st)
	await _shot("knight-hurt.png")
	k.stun = 0.0
	k.hurt(Hit.make(Hit.Kind.STRIKE, 99999.0, HERO_X, 1.0))
	_ok(k.dead, "the knight dies")
	await _ticks(12)
	_ok(is_instance_valid(k) and k._anim_st == "death", "plays «death» while the body burns away")
	await _shot("knight-death.png")
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("knight-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	get_tree().quit(1 if _fails > 0 else 0)
