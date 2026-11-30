## Real-launch check of «Казнь средой» (redesign plan СВ-3, Б-11). Starts the
## run flow, then for each environment (thorns, fire, bog) puts a broken knight
## next to it and kills him: saves <out_dir>/exec-<type>-0.png (the throw / the
## impaling, mid-animation) and exec-<type>-1.png (the burst, ring or ripples
## with the title), plus exec-check-log.txt. A bog execution needs bog water in
## the first level; without it the bog shot is taken on a plain floor by forcing
## the effect (noted in the log). Started by world.gd with
## `-- --execution-check=<dir>`; run it with `--fresh --save=user://x.json`.
extends Node

var out_dir: String = "user://execution_check"
var _w: World
var _log: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 1
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[execution-check] ", s)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _img() -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	for i in 600:
		var sc: Variant = _w.director.screen
		if sc is RuneOfferScreen:
			await _frames(10)
			(sc as RuneOfferScreen).take(0)
			break
		await get_tree().process_frame
	await _frames(40)
	var p := _w.player
	p.scripted = true
	p.hp = 9999.0
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		e.remove_from_group("enemies")
		e.queue_free()
	await _frames(5)
	for type: String in ["thorns", "fire", "bog"]:
		await _one(type)
	var f := FileAccess.open(out_dir.path_join("exec-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log))
	f.close()
	CheckExit.quit(self)

func _one(type: String) -> void:
	var p := _w.player
	var at := p.position + Vector2(220, 0)
	at.y = World.floor_at(_w, at)
	var props: Array[Node] = []
	match type:
		"thorns":
			var tr := Trap.new()
			tr.world = _w
			tr.kind = "thorns"
			tr.width = 120.0
			tr.position = at + Vector2(-60, 0)
			_w.add_child(tr)
			props.append(tr)
		"fire":
			var bz := Brazier.new()
			bz.world = _w
			bz.position = at + Vector2(90, 0)
			_w.add_child(bz)
			props.append(bz)
		"bog":
			var lr := _w.level_room
			var found := false
			if lr:
				for y in lr.rows:
					for x in lr.cols:
						if lr.at(Vector2i(x, y)) == "~":
							at = lr.cell_floor(Vector2i(x, y)) - Vector2(0, lr.cell - 6)
							p.position = at - Vector2(220, 0)
							found = true
							break
					if found:
						break
			_note("bog water in the level: %s" % found)
	await _frames(20)
	var kn := Knight.new()
	_w.spawn_enemy(kn, at, 980, false, 11)
	await _frames(3)
	for n in props:
		if n is Brazier:
			n.position = kn.position + Vector2(90, 0)
	kn.add_break(1.0)
	_note("%s: knight at %s, near %s" % [type, kn.position, EnvExecution.gather(kn, EnvExecution.config()).map(func(c: Dictionary) -> String: return "%s %.0f" % [c.type, c.d])])
	Engine.time_scale = 0.12
	var h := Hit.make(Hit.Kind.STRIKE, 99999.0, p.position.x, 0.0)
	kn.hurt(h)
	var got := ""
	for c in _w.get_children():
		if c is EnvExecution:
			got = (c as EnvExecution).type
	if got == "" and type == "bog":
		# No bog water here: force the drowning effect to look at it.
		var fx := EnvExecution.new()
		fx.type = "bog"
		fx.cfg = EnvExecution.config()
		fx.row = (fx.cfg.types as Dictionary).bog
		fx.enemy = kn
		fx.world = _w
		fx.from = kn.position
		fx.to = kn.position + Vector2(0, float(fx.row.sink))
		fx.position = kn.position
		_w.add_child(fx)
		got = "bog (forced)"
	_note("%s: executed as '%s', knight dead %s, hitstop %.2f, ember_mult %.1f" % [type, got, kn.dead, _w.hitstop, EnvExecution.ember_mult(kn)])
	for i in 2:
		for w in 400:
			var fxt := -1.0
			for c in _w.get_children():
				if c is EnvExecution:
					fxt = (c as EnvExecution).t
			if fxt < 0.0 or fxt >= (0.2 if i == 0 else 0.8):
				break
			await _frames(1)
		for c in _w.get_children():
			if c is EnvExecution:
				_note("fx %s t %.2f screen %s visible %s paused %s" % [c.type, c.t, c.get_global_transform_with_canvas().origin, c.is_visible_in_tree(), get_tree().paused])
		_note("hero screen %s" % _w.player.get_global_transform_with_canvas().origin)
		var img := await _img()
		img.save_png(out_dir.path_join("exec-%s-%d.png" % [type, i]))
		_note("screenshot exec-%s-%d.png" % [type, i])
	Engine.time_scale = 1.0
	await _frames(60)
	for n in props:
		n.queue_free()
	await _frames(5)
