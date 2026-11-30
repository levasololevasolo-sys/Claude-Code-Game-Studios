## Scripted Перекрёсток / Сияние check (redesign-plan С-9, С-5, СВ-6). In a
## single legacy room: shows a fork with a god door and the crossroads door
## (crossroads-door.png), then puts «Купальская ночь» on the amulet, gives the
## hero «Купальское сияние» + Цвет папоротника, spawns Навьи (doubled by
## nav_mult), lets the light pulse and saves kupala-night.png. Logs light
## radius, cap, twins and burning enemies. Started by world.gd with
## `-- --crossroads-check=<dir>`.
extends Node

var out_dir: String = "user://crossroads_check"
var _main: World
## QA-03: OK / FAIL lines for the log run_checks.sh reads.
var _lines: PackedStringArray = []
var _fails: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[crossroads-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

## Writes crossroads-check-log.txt, lets freed screens settle, quits (QA-03).
func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("crossroads-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	for i in 10:
		await get_tree().process_frame
	CheckExit.quit(self, 1 if _fails > 0 else 0)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _run() -> void:
	await _ticks(2)
	for n in _main.get_children():
		if n is Enemy:
			n.remove_from_group("enemies")
			n.queue_free()
	var p: Player = _main.player
	p.scripted = true
	p.hp = 1000.0
	var x := 900.0
	p.position = Vector2(x, Tune.f("ground_y"))
	_main.cam.reset_smoothing()
	# 1. The fork: a god door and Недоля's door.
	var doors: Array[Door] = []
	var infos: Array[Dictionary] = [{ "type": "god", "god": "kupala" }, { "type": CrossroadsRules.TYPE, "god": CrossroadsRules.GOD }]
	for i in infos.size():
		var d := Door.new()
		d.info = infos[i]
		d.position = Vector2(x + 260.0 + i * 260.0, Tune.f("ground_y"))
		d.near = i == 1
		_main.add_child(d)
		doors.append(d)
	p.position.x = x + 520.0
	_main.cam.reset_smoothing()
	await _ticks(20)
	_note("door label: %s" % doors[1].label())
	_ok(doors[1].label() != "", "Недоля's door has its label")
	await _shot("crossroads-door.png")
	for d in doors:
		d.queue_free()
	# 2. Купальская ночь + Сияние.
	var tbl := Tune.table("crossroads")
	var mods := CrossroadsRules.active_mods({ "id": "kupala_night", "left": 3 }, [], tbl)
	var r0 := p.amulet.light_radius()
	p.amulet.set_mods(mods)
	_main.nav_mult = CrossroadsRules.mod(mods, "nav_mult")
	_main.build = RunBuild.from_arg("kupala_a:2,kupala_fern")
	p.build = _main.build
	p.amulet.charge = 120.0
	p.position.x = x
	_main.cam.reset_smoothing()
	_note("light radius %d -> %d, cap %d" % [roundi(r0), roundi(p.amulet.light_radius()), roundi(p.amulet.cap)])
	_ok(p.amulet.light_radius() > r0, "Купальская ночь widens the light")
	var kind := "lesavka"
	for k in 2:
		var e := EnemyRoster.make(kind)
		_main.spawn_enemy(e, Vector2(x + 180.0 + k * 160.0, Tune.f("ground_y")), 500 + k, false, 11 + k)
	await _ticks(4)
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		n += 1
		(e as Enemy).status.add_timer("wet", 4.0)
	_note("enemies after nav_mult %.0f: %d (2 spawned)" % [_main.nav_mult, n])
	_ok(n >= 2, "the spawned enemies stand")
	await _ticks(90)
	var burning := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if (e as Enemy).status.burning():
			burning += 1
	_note("aura pulses %d, burning %d of %d" % [_main.light_aura.pulses, burning, n])
	_ok(_main.light_aura.pulses > 0, "Сияние aura pulses")
	await _shot("kupala-night.png")
	_finish()
