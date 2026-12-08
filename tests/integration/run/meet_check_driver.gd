## Scripted «Встреча» / voice check (redesign-plan У-11, БС-5, Н-5). In a
## single legacy room: a fork with a god door and the meeting door
## (meet-door.png), a bark over the hero (bark.png), then the MeetingScreen of
## a drawn-NPC event, a procedural one and the freed Лихо's deal
## (meet-<id>.png), each option resolved through MeetingRules and logged.
## Started by world.gd with `-- --meet-check=<dir>`.
extends Node

var out_dir: String = "user://meet_check"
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
	print("[meet-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

## Writes meet-check-log.txt, lets freed screens settle, quits (QA-03).
func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("meet-check-log.txt"), FileAccess.WRITE)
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
		await get_tree().process_frame

func _run() -> void:
	await _ticks(2)
	for n in _main.get_children():
		if n is Enemy:
			n.remove_from_group("enemies")
			n.queue_free()
	var p: Player = _main.player
	p.scripted = true
	var x := 900.0
	var doors: Array[Door] = []
	var infos: Array[Dictionary] = [{ "type": "god", "god": "perun" }, { "type": MeetingRules.TYPE, "god": "" }]
	for i in infos.size():
		var d := Door.new()
		d.info = infos[i]
		d.position = Vector2(x + 260.0 + i * 260.0, Tune.f("ground_y"))
		d.near = i == 1
		_main.add_child(d)
		doors.append(d)
	p.position = Vector2(x + 520.0, Tune.f("ground_y"))
	_main.cam.reset_smoothing()
	await _ticks(20)
	_note("door label: %s" % doors[1].label())
	_ok(doors[1].label() != "", "the meeting door has its label")
	await _shot("meet-door.png")
	for d in doors:
		d.queue_free()
	var bank := Tune.table("barks")
	var line := BarkRules.pick(bank, "loc_enter", true, [], 0.9)
	HeroBark.last_ms = -1000000
	var said := HeroBark.say(_main, line, true) != null
	_note("bark: %s -> %s" % [line, said])
	_ok(line != "" and said, "the hero barks on entering")
	await _ticks(20)
	await _shot("bark.png")
	var tbl := Tune.table("meetings")
	for id in ["ofenya", "yaga_hut", "likho_deal", "old_man", "leshy", "rusalka_pool", "sack", "bannik", "kurgan", "kikimora_healer"]:
		var ev: Dictionary = tbl.events[id]
		var scr := MeetingScreen.new()
		scr.event = ev
		scr.embers = 30
		_main.show_screen(scr)
		await _ticks(30)
		await _shot("meet-%s.png" % id)
		for i in (ev.options as Array).size():
			var opt: Dictionary = ev.options[i]
			var r := MeetingRules.resolve(opt, 0.3)
			var dl := MeetingRules.deltas(r.effects, 60.0, 100.0)
			_note("%s / %s: open %s, %s | %s" % [id, opt.label, scr.open(i), dl, r.text])
		get_tree().paused = false
		scr.get_parent().queue_free()
		await _ticks(2)
	_note("freed pool at tier 2: %s" % [MeetingRules.pool(tbl, 2, ["likho"], [])])
	_ok(MeetingRules.pool(tbl, 2, ["likho"], []).has("likho_deal"), "freed Лихо adds its deal to the pool")
	# БС-5: Морена's station (Сова's sheets, icy tint) as it stands in the yard.
	var row: Dictionary = {}
	for r: Dictionary in Tune.table("base").stations:
		if String(r.id) == "morena":
			row = r
	var m := MetaState.new()
	m.story.flags[MeetingRules.freed_flag("morena")] = true
	_note("morena station open when freed: %s, before: %s" % [Base.station_open(row, m), Base.station_open(row, MetaState.new())])
	_ok(Base.station_open(row, m) and not Base.station_open(row, MetaState.new()), "Морена's station opens only when freed")
	var st := Station.new()
	st.row = row
	st.near = true
	st.position = Vector2(p.position.x + 220.0, Tune.f("ground_y"))
	_main.add_child(st)
	await _ticks(20)
	await _shot("morena-yard.png")
	_note("done")
	_finish()
