## `--l10n-check=<dir>` (redesign-plan Т-12 / И-12 evidence): with `--lang=en`
## shows the main menu, the settings screen (screen tab, with the language
## option), a rune offer and a run summary over the world and saves one
## screenshot of each to <dir>. Fixture run facts only; nothing is saved.
extends Node

var out_dir: String = "user://l10n-check"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(file: String) -> void:
	await _frames(20)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	print("l10n-check: saved %s (lang %s)" % [file, Loc.lang])

func _layer(c: Control) -> CanvasLayer:
	var l := CanvasLayer.new()
	l.layer = 95
	l.process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color("#0e0a08")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.add_child(bg)
	l.add_child(c)
	get_tree().root.add_child(l)
	return l

func _run() -> void:
	await _frames(30)
	var world: Node = get_parent()
	var mm := MainMenu.new()
	var l1 := _layer(mm)
	await _shot("menu-en.png")
	var st: SettingsScreen = mm.open_settings()
	await _frames(5)
	st.show_tab(2)
	await _shot("settings-en.png")
	l1.queue_free()
	await _frames(2)
	var scr := RuneOfferScreen.new()
	scr.build = world.get("build")
	scr.hero = world.get("player")
	scr.god = "perun"
	scr.ids = RuneOffer.build_offer("perun", scr.build, RandomNumberGenerator.new(), Tune.data, 3, {})
	scr.rarity = RuneRarity.roll_offer(scr.ids, scr.build.slot_of, RandomNumberGenerator.new(), 1, Tune.table("rune_rarity"))
	var l2 := _layer(scr)
	await _shot("rune-offer-en.png")
	l2.queue_free()
	await _frames(2)
	var sum := RunSummaryScreen.new()
	sum.build = world.get("build")
	sum.summary = { "outcome": "dead", "difficulty": "bylina", "ash": 0, "saved": true,
		"bank_before": { "embers": 120, "runs": 4 }, "bank_after": { "embers": 150, "runs": 5 }, "embers_banked": 30, "embers_lost": 20,
		"grudge": {}, "run": { "tier": 1, "stage": "room", "room_k": 4, "rooms_cleared": 3, "kills": 17, "bosses": 0,
			"embers": 50, "killed_by": "Трясинник", "killer_id": "crawler", "res": {}, "trophies": [] } }
	_layer(sum)
	await _shot("run-summary-en.png")
	get_tree().quit()
