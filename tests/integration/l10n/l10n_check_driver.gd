## `--l10n-check=<dir>` with `--lang=en` (QA-05, redesign-plan Т-12 / И-12):
## walks the screens — main menu, save slots, every settings tab, the run HUD,
## a rune offer, a god choice, pause, «Сборка», «Приёмы», every codex tab,
## the run summary (death and victory) — and on each one
##   1. scans every visible Label / Button / RichTextLabel / tab title (as the
##      player sees it: Control.atr, the TranslationServer auto-translation) for
##      Cyrillic: `FAIL cyrillic <screen> <node path> "<text>"`;
##   2. reports every Loc.t() call that came back Cyrillic while the screen was
##      up (custom-drawn text): `FAIL cyrillic <screen> draw "<text>"`.
## Then (QA-05 part 2) the run screens — Доли, a meeting, the artifact award,
## the difficulty choice, «Нить дня», a story card, a dialogue box, the death
## pull, the full map, a door sign, a boss bar and its finisher — the base
## «Застава» with every station menu (Капище, Сова, Потап, Офеня, Пророк, his
## gods list, Витки Нави, Родовое древо), and the prologue and finale scenes.
## With `--text-scale=1.5` (UX-1 acceptance) every visible Label must also
## show all its lines: `FAIL clip <screen> <node path> lines a/b` when
## get_visible_line_count() < get_line_count().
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
var _labels: int = 0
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
	if n is Label and GameSettings.text_mult > 1.0:
		var lb := n as Label
		var key := "clip:%s" % lb.get_path()
		if lb.get_visible_line_count() < lb.get_line_count() and not _seen.has(key):
			_seen[key] = true
			_fail += 1
			_note("FAIL clip %s %s lines %d/%d \"%s\"" % [screen, lb.get_path(), lb.get_visible_line_count(), lb.get_line_count(), lb.text.replace("\n", "\\n")])
		_labels += 1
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
		await _screen("settings-%s" % ["sound", "graphics", "effects", "controls", "access", "difficulty"][i])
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
	for oc: String in ["dead", "win", "home", "quit"]:
		var sum := RunSummaryScreen.new()
		sum.build = world.get("build")
		sum.summary = _summary(oc)
		var l4 := _layer(sum)
		await _screen("summary-%s" % oc)
		await _drop(l4)
	await _more(world)
	Loc.track_misses = false
	if GameSettings.text_mult > 1.0:
		_note("text scale %.2f: %d visible Label checks" % [GameSettings.text_mult, _labels])
	_note("%d FAIL" % _fail)
	var f := FileAccess.open(out_dir.path_join("l10n-check-log.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
		f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)

func _wait(cond: Callable, max_frames: int = 600) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

## One Control screen on its own layer: shown, scanned, dropped.
func _solo(c: Control, screen: String) -> void:
	var l := _layer(c)
	await _screen(screen)
	await _drop(l)

func _more(world: Node) -> void:
	var w := world as World
	var d: RunDirector = w.director
	var game: Node = get_node("/root/Game")
	# run screens
	var fs := FateScreen.new()
	fs.tbl = FateRules.table()
	fs.ids = FateRules.deal(RandomNumberGenerator.new(), fs.tbl)
	await _solo(fs, "fate")
	var mt: Dictionary = Tune.table("meetings").get("events", {})
	for id: String in mt.keys():
		var ms := MeetingScreen.new()
		ms.event = mt[id]
		ms.embers = 120
		await _solo(ms, "meeting-%s" % id)
	var aw := ArtifactAwardScreen.new()
	var atbl := Tune.table("artifacts")
	for r: Dictionary in Artifacts.rows(atbl).slice(0, 6):
		aw.rows.append(r)
	await _solo(aw, "artifact-award")
	await _solo(DifficultyChoiceScreen.new(), "difficulty-choice")
	var ds := DailyScreen.new()
	ds.day = 20261130
	var res := DailyRules.result_of(d.run.to_dict()) if d.run else {}
	ds.res = res
	ds.best = res
	ds.new_best = true
	await _solo(ds, "daily")
	var sc := StoryCard.new()
	for st: Variant in (Tune.table("scenes").get("prologue", {}) as Dictionary).get("after", []):
		if st is Dictionary and (st as Dictionary).has("card"):
			sc.text = String(st.card)
			sc.sub = String(st.get("sub", ""))
			break
	sc.time = 999.0
	await _solo(sc, "story-card")
	var db := DialogueBox.new()
	db.speaker = "Пряха"
	db.text = String((Tune.table("dialogue").get("death_pull_lines", [{}]) as Array)[0].get("ru", "Нить не рвётся."))
	db.options = PackedStringArray(["Уйти"])
	db.pause = false
	await _solo(db, "dialogue-box")
	if w.player:
		var dl: Dictionary = Tune.table("dialogue")
		var l := StoryRules.death_pull_line(dl.get("death_pull_lines", []), "", "crawler", 3)
		var dp := DeathPull.new()
		dp.hero = w.player
		dp.line = String(l.get("ru", ""))
		dp.npc = String(l.get("npc", ""))
		dp.speaker = String((dl.get("names", {}) as Dictionary).get(dp.npc, ""))
		dp.time = 99.0
		w.add_child(dp)
		await _frames(30)
		await _screen("death-pull")
		dp.queue_free()
		await _frames(3)
		w.player.position.y = Tune.f("ground_y")
		Loc.misses.clear()
	var fl := w.level_flow()
	if fl:
		var mp := fl.open_full_map()
		await _screen("full-map")
		mp.close()
		await _frames(3)
		Loc.misses.clear()
	else:
		_note("skip full-map: not a graph level")
	var doors := get_tree().get_nodes_in_group(Door.GROUP)
	if not doors.is_empty() and w.player:
		var dr := doors[0] as Door
		w.player.position = Vector2(dr.global_position.x - 40.0, dr.global_position.y)
		w.cam.reset_smoothing()
		await _frames(20)
		await _screen("door-sign")
	else:
		_note("skip door-sign: no door in this room")
	await _boss(w)
	await _base(w, d, game)
	await _story(w, game)

## Boss bar and the kneeling finisher (Кикимора, the first lair).
func _boss(w: World) -> void:
	var id := "kikimora"
	var lw := Tune.f("lair_room_w")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	w.start_room({ "w": lw, "plats": LairBoss.arena_plats(id), "packs": [], "portal": false, "lair": true }, rng)
	await _frames(3)
	var p := w.player
	p.hp = 500.0
	var boss := LairBoss.make(id)
	boss.title = String(Tune.row("locations", "1").get("boss_name", id))
	w.spawn_enemy(boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, false, 777)
	p.position = Vector2(boss.position.x - 520.0, Tune.f("ground_y"))
	w.cam.reset_smoothing()
	await _frames(40)
	await _screen("boss-bar")
	boss.gate_off = true
	for frac: float in [0.45, 0.15]:
		p.hp = 500.0
		p.inv = 99.0
		boss.hurt(Hit.make(Hit.Kind.STRIKE, boss.hp - boss.max_hp * frac, boss.position.x, 0.0))
		await _frames(20)
	await _screen("finisher-hint")
	await _frames(90)
	p.inv = 99.0
	boss.hurt(Hit.make(Hit.Kind.STRIKE, boss.hp + 10.0, boss.position.x, 0.0))
	await _frames(40)
	if boss.finisher:
		p.position = Vector2(boss.position.x - 120.0, Tune.f("ground_y"))
		await _frames(10)
		await _screen("finisher")
	else:
		_note("skip finisher: the boss did not kneel")

## The base «Застава» and every station menu.
func _base(w: World, d: RunDirector, game: Node) -> void:
	if is_instance_valid(d.screen) and d.screen is RuneOfferScreen:
		(d.screen as RuneOfferScreen).take(0)
		await _frames(5)
	d.run.killer_id = "crawler"
	d.finish("dead")
	if not await _wait(func() -> bool: return d.screen is RunSummaryScreen, 300):
		_note("FAIL base: no summary")
		_fail += 1
		return
	await _frames(30)
	(d.screen as RunSummaryScreen).close()
	if not await _wait(func() -> bool: return d.phase == "base" and d.base != null, 300):
		_note("FAIL base: the base did not open")
		_fail += 1
		return
	Loc.misses.clear()
	var b := d.base
	await _frames(30)
	await _screen("base")
	b.use("dolya")
	if await _wait(func() -> bool: return b.screen is DialogueBox, 60):
		await _screen("base-dialogue")
		(b.screen as DialogueBox).close()
		await _frames(5)
	game.meta.embers = 50000
	game.meta.wins = 2
	game.meta.res = { "gears": 1000, "bronze": 1000, "pearls": 1000, "cores": 40 }
	for kind: String in ["kapishe", "amulet", "armor", "trade", "prophet", "gods", "navi", "legacy"]:
		while b.screen != null:
			b.screen.call("close")
			await _frames(3)
		b._open_menu(kind)
		if not await _wait(func() -> bool: return b.screen != null, 60):
			_note("skip base-%s: no menu" % kind)
			continue
		await _screen("base-%s" % kind)
		if kind == "armor" and b.screen is ShopScreen:
			(b.screen as ShopScreen).pick((Tune.table("armor").slots as Dictionary).size())
			if await _wait(func() -> bool: return b.screen is ShopScreen and (b.screen as ShopScreen).title.ends_with("Оружие"), 60):
				await _screen("base-weapons")
	while b.screen != null:
		b.screen.call("close")
		await _frames(3)
	game.meta.wins = 0

## The prologue and the finale scenes, a while into each.
func _story(w: World, game: Node) -> void:
	var pr := Prologue.new()
	pr.world = w
	pr.meta = game.meta
	w.scene_node = pr
	w.add_child(pr)
	await _frames(240)
	await _screen("prologue")
	pr.queue_free()
	await _frames(5)
	Loc.misses.clear()
	var fin := Finale.new()
	fin.world = w
	fin.meta = game.meta
	w.scene_node = fin
	w.add_child(fin)
	await _frames(240)
	await _screen("finale")
	fin.queue_free()
	await _frames(5)
