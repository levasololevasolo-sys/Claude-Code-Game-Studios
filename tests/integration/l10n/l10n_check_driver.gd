## `--l10n-check=<dir>` with `--lang=en` (QA-05, redesign-plan Т-12 / И-12):
## walks the screens — main menu, save slots, every settings tab, the run HUD,
## a rune offer, a god choice, pause, «Сборка», «Приёмы», every codex tab,
## the run summary (death and victory) — and on each one
##   1. scans every visible Label / Button / RichTextLabel / tab title (as the
##      player sees it: Control.atr, the TranslationServer auto-translation) for
##      Cyrillic: `FAIL cyrillic <screen> <node path> "<text>"`;
##   2. reports every Loc.t() call that came back Cyrillic while the screen was
##      up (custom-drawn text): `FAIL cyrillic <screen> draw "<text>"`.
## Each text is reported once (first screen it shows on). WHITELIST holds proper
## names the glossary keeps in Cyrillic (empty by default).
## Saves l10n-en-<screen>.png per screen and l10n-check-log.txt to <dir>.
## Fixture run facts only; nothing is saved.
extends Node

var out_dir: String = "user://l10n-check"
## Texts allowed to stay Cyrillic in English (glossary proper names).
## «Язык / Language» stays bilingual on purpose: a player lost in a foreign
## language must find the switch (strings.csv keeps it as is).
const WHITELIST: Array[String] = ["Язык / Language"]

var _log: PackedStringArray = []
var _fail: int = 0
var _seen: Dictionary = {}
var _cyr: RegEx = RegEx.create_from_string("[А-Яа-яЁё]")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(out_dir)
	Loc.track_misses = true
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[l10n-check] ", s)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Screenshot, then both scans for `screen`.
func _screen(screen: String) -> void:
	await _frames(20)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("l10n-en-%s.png" % screen))
	_scan(get_tree().root, screen)
	for t: String in Loc.misses.keys():
		_report(screen, "draw", t)
	Loc.misses.clear()
	_note("screen %s (lang %s)" % [screen, Loc.lang])

## True when `t` has Cyrillic and is not whitelisted. Pure.
func is_cyrillic(t: String) -> bool:
	return _cyr.search(t) != null and not WHITELIST.has(t.strip_edges())

func _report(screen: String, where: String, t: String) -> void:
	if not is_cyrillic(t) or _seen.has(t):
		return
	_seen[t] = true
	_fail += 1
	_note("FAIL cyrillic %s %s \"%s\"" % [screen, where, t.replace("\n", "\\n")])

func _scan(n: Node, screen: String) -> void:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return
	var shown := ""
	if n is Label:
		shown = n.atr((n as Label).text)
	elif n is RichTextLabel:
		shown = n.atr((n as RichTextLabel).get_parsed_text())
	elif n is Button:
		shown = n.atr((n as Button).text)
	if shown != "":
		_report(screen, str(n.get_path()), shown)
	if n is TabContainer:
		var tc := n as TabContainer
		for i in tc.get_tab_count():
			_report(screen, "%s[tab %d]" % [n.get_path(), i], tc.atr(tc.get_tab_title(i)))
	for c in n.get_children():
		_scan(c, screen)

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

func _drop(l: Node) -> void:
	l.queue_free()
	await _frames(3)
	Loc.misses.clear()

func _summary(outcome: String) -> Dictionary:
	return { "outcome": outcome, "difficulty": "bylina", "ash": 0, "saved": true,
		"bank_before": { "embers": 120, "runs": 4 }, "bank_after": { "embers": 150, "runs": 5 }, "embers_banked": 30, "embers_lost": 20,
		"grudge": {}, "run": { "tier": 1, "stage": "room", "room_k": 4, "rooms_cleared": 3, "kills": 17, "bosses": 0 if outcome == "dead" else 1,
			"embers": 50, "killed_by": "Трясинник" if outcome == "dead" else "", "killer_id": "crawler" if outcome == "dead" else "", "res": {}, "trophies": [] } }

func _run() -> void:
	await _frames(30)
	var world: Node = get_parent()
	Loc.misses.clear()
	await _screen("hud")
	var mm := MainMenu.new()
	var l1 := _layer(mm)
	await _screen("menu")
	mm.show_slots("new")
	await _screen("slots")
	mm.show_main()
	var st: SettingsScreen = mm.open_settings()
	for i in SettingsScreen.TABS.size():
		st.show_tab(i)
		await _screen("settings-%s" % ["controls", "sound", "screen", "access", "difficulty"][i])
	await _drop(l1)
	var scr := RuneOfferScreen.new()
	scr.build = world.get("build")
	scr.hero = world.get("player")
	scr.god = "perun"
	scr.ids = RuneOffer.build_offer("perun", scr.build, RandomNumberGenerator.new(), Tune.data, 3, {})
	scr.rarity = RuneRarity.roll_offer(scr.ids, scr.build.slot_of, RandomNumberGenerator.new(), 1, Tune.table("rune_rarity"))
	var l2 := _layer(scr)
	await _screen("rune-offer")
	await _drop(l2)
	var gc := GodChoiceScreen.new()
	gc.build = world.get("build")
	var gl: Array[String] = ["perun", "kupala"]
	gc.gods = gl
	var l3 := _layer(gc)
	await _screen("god-choice")
	await _drop(l3)
	if world.has_method("open_pause"):
		var pm: PauseMenu = world.call("open_pause")
		await _screen("pause")
		if pm.make_build_page.is_valid():
			pm.open_build()
			await _screen("pause-build")
		if pm.meta:
			pm.open_moves()
			await _screen("pause-moves")
			var cx := pm.open_codex()
			for i in CodexScreen.TABS.size():
				cx.show_tab(i)
				await _screen("codex-%s" % CodexScreen.TABS[i])
		else:
			_note("skip pause-moves / codex: no meta in this run")
		pm.queue_free()
		get_tree().paused = false
		await _frames(3)
		Loc.misses.clear()
	for oc: String in ["dead", "win"]:
		var sum := RunSummaryScreen.new()
		sum.build = world.get("build")
		sum.summary = _summary(oc)
		var l4 := _layer(sum)
		await _screen("summary-%s" % oc)
		await _drop(l4)
	Loc.track_misses = false
	_note("%d FAIL" % _fail)
	var f := FileAccess.open(out_dir.path_join("l10n-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
		f.close()
	get_tree().quit(1 if _fail > 0 else 0)
