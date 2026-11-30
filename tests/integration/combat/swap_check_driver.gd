## Scripted Перехват check (overhaul plan Б-2, СВ-4): the hero holds a sword
## and a spear, plays the sword's combo into a crawler and taps swap inside the
## finisher window with 60 charge: the spear's swap strike must play, «свежая
## рука» must start, 30 charge must be spent and a small Flare released.
## Screenshot <out_dir>/swap-shot.png (the «Перехват!» word, the small Flare,
## the spare in the HUD). Started by world.gd with `-- --swap-check=<dir>`.
extends Node

const HERO_X: float = 1100.0

var out_dir: String = "user://swap_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[swap-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _frames(n: int, keys: Dictionary = {}) -> void:
	var p: Player = _w.player
	for i in n:
		p.fake = keys
		await p.stepped
	p.fake = {}

func _flares() -> int:
	var n := 0
	for c in _w.get_children():
		if c is Flare and not c.is_queued_for_deletion():
			n += 1
	return n

func _run() -> void:
	await _frames(10)
	for n in _w.get_children():
		if n is Enemy:
			n.remove_from_group("enemies")
			n.queue_free()
	var p: Player = _w.player
	p.scripted = true
	p.position = Vector2(HERO_X, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	p.face = 1
	p.hp = 1000.0
	p.weapon = Weapon.make("blade")
	p.hands.spare = Weapon.make("spear")
	p.hands.cfg["intercept"] = true  # Перехват ships off (ТЗ «Что вырезать»); this check drives the flag-on rule
	_w.cam.reset_smoothing()
	var e := _w.spawn_enemy(EnemyRoster.make("crawler"), Vector2(HERO_X + 70, Tune.f("ground_y")), -1, false, 3)
	e.hp = 5000.0
	e.max_hp = 5000.0
	await _frames(2)
	# the sword combo up to its finisher
	for i in 3:
		await _frames(1, { "strike": true })
		await _frames(int(p.atk_dur * 60.0 * 0.6) + 1)
	_ok(p.hands.in_window(), "finisher window open after the 3rd swing (combo %d)" % p.combo)
	p.amulet.charge = 60.0
	var flares0 := _flares()
	await _frames(1, { "swap": true })
	# the finisher's hitstop freezes the hero a few frames first
	await _frames(12)
	_ok(p.weapon.id == "spear" and p.hands.spare.id == "blade", "hands traded (%s / %s)" % [p.weapon.id, p.hands.spare.id])
	_ok(p.swap_now, "the spear plays its swap strike")
	_ok(p.hands.fresh(), "«свежая рука» runs (%.2f s)" % p.hands.fresh_t)
	_ok(p.amulet.charge < 60.0, "the tap spent 30 charge (%.1f left after the strike refilled some)" % p.amulet.charge)
	_ok(_flares() > flares0, "a small Flare released")
	await _frames(2)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("swap-shot.png"))
	_note("screenshot swap-shot.png")
	# Crit by condition (Б-3): the Булава crits a stunned enemy, «Крит!» shows.
	await _frames(90)
	p.weapon = Weapon.make("hammer")
	p.combo = 0
	p.combo_t = 0.0
	p.position = Vector2(e.position.x - 70.0, Tune.f("ground_y"))
	p.face = 1
	e.kb = 0.0
	e.stun = 2.0
	var hp0 := e.hp
	await _frames(1, { "strike": true })
	await _frames(26)
	_ok(e.hp < hp0 and e.numbers.any(func(n: Dictionary) -> bool: return bool(n.get("crit", false))), "the hammer crits the stunned crawler (hp %.0f -> %.0f)" % [hp0, e.hp])
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("crit-shot.png"))
	_note("screenshot crit-shot.png")
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("swap-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)
