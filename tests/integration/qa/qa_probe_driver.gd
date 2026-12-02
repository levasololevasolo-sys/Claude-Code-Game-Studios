## QA probe (Integration, tests/integration/qa/): rebuilds one graph level by its
## level seed and tier, puts the hero at a point, holds keys and logs the hero's
## position, velocity and floor state each 10 frames — the repro for a STUCK spot
## of the play bot. With a window it also saves a screenshot.
## Run: godot --path . --fixed-fps 60 res://tests/integration/qa/qa_probe.tscn --
##        --seed=1 --probe-check=<tier>:<level seed>:<x>:<y>:<keys D,A,W,SPACE...>:<frames> --qa-out=<dir>
extends Node

var world: World
var d: RunDirector
var out_dir := "/tmp/qa/probe"
var spec: PackedStringArray
var _f := 0
var _log: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--probe-check="):
			spec = a.trim_prefix("--probe-check=").split(":")
		elif a.begins_with("--qa-out="):
			out_dir = a.trim_prefix("--qa-out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	world = (load("res://scenes/main.tscn") as PackedScene).instantiate() as World
	add_child(world)
	d = world.director

func _key(name: String, on: bool) -> void:
	var codes := { "D": KEY_D, "A": KEY_A, "W": KEY_W, "S": KEY_S, "SPACE": KEY_SPACE, "SHIFT": KEY_SHIFT, "J": KEY_J }
	var e := InputEventKey.new()
	e.keycode = codes.get(name, KEY_D)
	e.physical_keycode = e.keycode
	e.pressed = on
	Input.parse_input_event(e)

func _physics_process(_dt: float) -> void:
	_f += 1
	if _f == 30:
		get_tree().paused = false
		if d.screen:
			d.screen.queue_free()
			d.screen = null
		d.run.tier = int(spec[0])
		d.level_seed_override = int(spec[1])
		d.enter_room()
	if _f < 90:
		if d.screen:
			d.screen.queue_free()
			d.screen = null
		get_tree().paused = false
		return
	var p := world.player
	if _f == 90:
		for e: Enemy in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		p.global_position = Vector2(float(spec[2]), float(spec[3]))
		p.velocity = Vector2.ZERO
		for k in spec[4].split(","):
			if k != "":
				_key(k, true)
	if _f % 10 == 0:
		var cols: PackedStringArray = []
		for i in p.get_slide_collision_count():
			var c := p.get_slide_collision(i)
			var o := c.get_collider() as Node
			cols.append("%s(%s)@%s" % [o.name if o else "?", o.get_parent().name if o and o.get_parent() else "", c.get_normal()])
		_log.append("f%d pos (%.1f,%.1f) v (%.0f,%.0f) floor %s wall %s hit %s" % [_f - 90, p.position.x, p.position.y, p.velocity.x, p.velocity.y, p.is_on_floor(), p.is_on_wall(), ",".join(cols)])
	if _f == 90 + 40 and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join("probe.png"))
	if _f >= 90 + int(spec[5]):
		var f := FileAccess.open(out_dir.path_join("probe.txt"), FileAccess.WRITE)
		f.store_string("\n".join(_log) + "\n")
		f.close()
		print("\n".join(_log))
		CheckExit.quit(self)
