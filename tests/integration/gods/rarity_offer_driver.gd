## Evidence for redesign-plan С-3 and С-4 (Visual/UI): the rune offer with one
## card of each rarity (Простая, Светлая, Золотая, Былинная frames) and the
## paid third reforge of Горн Сварога with its «Уйти» card. Loads main.tscn with
## `--rune-offer=perun:wide`, restyles that screen, saves two screenshots.
## Run: xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3
##        --rendering-method gl_compatibility res://tests/integration/gods/rarity_offer.tscn
##        -- --rune-offer=perun:wide --rarity-out=<dir>
extends Node

var out_dir: String = "res://production/qa/evidence/redesign-c3-c4"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rarity-out="):
			out_dir = a.trim_prefix("--rarity-out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _find() -> RuneOfferScreen:
	for n in get_tree().root.find_children("*", "RuneOfferScreen", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			return n
	return null

func _run() -> void:
	await _frames(6)
	var scr := _find()
	if scr == null:
		print("[rarity] FAIL no rune offer open")
		CheckExit.quit(self, 1)
		return
	scr.ids.assign(["perun_s", "perun_d", "perun_f", "perun_p"])
	scr.rarity = { "perun_s": "simple", "perun_d": "light", "perun_f": "gold", "perun_p": "epic" }
	scr.selected = 3
	scr.queue_redraw()
	await _frames(4)
	var f1 := out_dir.path_join("rune-offer-rarity.png")
	get_viewport().get_texture().get_image().save_png(f1)
	print("[rarity] shot ", f1)
	var world: Node = scr.get_parent().get_parent()
	var b: RunBuild = scr.build
	scr.queue_free()
	await _frames(2)
	var ids: Array[String] = []
	for id: String in b.forge_table:
		if ids.size() < 2:
			ids.append(id)
	var f := RuneOfferScreen.new()
	f.mode = "forge"
	f.build = b
	f.god = "svarog"
	f.hp_cost = DoorRules.svarog_third_cost(Tune.f("player_hp"), Tune.data)
	ids.append(RuneOfferScreen.LEAVE)
	f.ids.assign(ids)
	f.selected = 2
	world.call("show_screen", f)
	await _frames(5)
	var f2 := out_dir.path_join("forge-third.png")
	get_viewport().get_texture().get_image().save_png(f2)
	print("[rarity] shot ", f2)
	CheckExit.quit(self, 0)
