## Scripted look check of wave 3 gods (redesign-plan С-13, Н-6, С-11). In a
## single legacy room: Перун's door with his legend «Громовая стрела»
## (legend.png), Перун's jealous line about Велес over the offer (rival.png),
## and Сова's «Гостинцы» menu with a carried gift (gift.png). Started by
## world.gd with `-- --gods3-check=<dir>`.
extends Node

var out_dir: String = "user://gods3_check"
var _main: World
var _lines: PackedStringArray = []
var _fails: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[gods3-check] ", s)
	_lines.append(s)

## QA-03: an OK / FAIL line in gods3-check-log.txt (run_checks.sh reads it).
func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _close(scr: Control) -> void:
	scr.queue_free()
	get_tree().paused = false
	await _frames(2)

func _run() -> void:
	await _frames(3)
	for n in _main.get_children():
		if n is Enemy:
			n.remove_from_group("enemies")
			n.queue_free()
	var p: Player = _main.player
	p.scripted = true
	p.position = Vector2(900.0, Tune.f("ground_y"))
	_main.cam.reset_smoothing()
	var b := _main.build
	for id: String in ["perun_s", "perun_p", "veles_d"]:
		b.take(id)
	var bank: Array = Tune.table("dialogue").get("god_lines", [])
	# 1. The legend at Перун's door.
	var leg := GodLegends.offerable(b, "perun")
	var ro := _main.open_rune_offer("perun")
	ro.ids.assign([leg, "perun_d", "edge"])
	ro.rarity = {}
	ro.voice_god = "perun"
	ro.voice_text = "Два раза меня взял. Третий раз — легенда."
	ro.queue_redraw()
	await _frames(12)
	_note("legend %s offer %s" % [leg, ro.ids])
	_ok(leg != "" and ro.ids.has(leg), "Перун offers his legend after two runes (%s)" % leg)
	await _shot("legend.png")
	await _close(ro)
	# 2. A rival line: Перун sees Велес's rune on the hero.
	var l := StoryRules.family_line(bank, "perun", { "held": b.gods_taken(), "roll": 0.1, "chance": Tune.f("god_family_chance") })
	ro = _main.open_rune_offer("perun")
	ro.voice_god = String(l.get("god", "perun"))
	ro.voice_text = String(l.get("ru", ""))
	ro.queue_redraw()
	await _frames(12)
	_note("rival line %s: %s" % [l.get("id", ""), ro.voice_text])
	_ok(String(l.get("id", "")).contains("rival") and ro.voice_text != "", "Перун's rival line about Велес")
	await _shot("rival.png")
	await _close(ro)
	# 3. Гостинцы at Сова: some errands done, the ball carried.
	var meta := MetaState.new()
	meta.runs = 6
	meta.best_rooms = 9
	meta.bosses = { "kikimora": 1 }
	meta.story["places"] = { "swamp": true }
	meta.story["met"] = { "wisp": 64 }
	meta.story["deaths"] = 5
	var gt := GiftRules.table()
	GiftRules.choose(meta, "bayun_ball", gt)
	var shop := ShopScreen.new()
	shop.title = "Гостинцы — один бери с собой"
	shop.bank_fn = func() -> String: return "С собой: %s (в забеге растёт до ур. 3)" % GiftRules.label(GiftRules.carried(meta, gt), 0, gt)
	shop.rows_fn = func() -> Array: return Base.gift_rows(meta, gt)
	_main.show_screen(shop, 25)
	await _frames(12)
	_note("gifts earned %s carried %s mods@8 %s" % [GiftRules.earned_list(meta, gt), GiftRules.carried(meta, gt), GiftRules.mods(GiftRules.carried(meta, gt), 8, gt)])
	_ok(GiftRules.carried(meta, gt) == "bayun_ball", "the chosen gift is carried")
	await _shot("gift.png")
	await _close(shop)
	var f := FileAccess.open(out_dir.path_join("gods3-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\nDONE: %d failed checks\n" % _fails)
	f.close()
	await _frames(10)  # QA-03: freed screens settle before the exit
	CheckExit.quit(self, 1 if _fails > 0 else 0)
