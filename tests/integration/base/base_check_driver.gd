## Scripted base check (GDD economy-and-meta §3.4-3.6, armor-and-hero-progression
## §3.2-3.5, living-world §1.3). Starts a run, ends it by death in the swamp,
## closes the summary, enters the base «Застава», walks the hero to each NPC,
## shows Доля's line, buys armor tiers at Потап (every slot to tier 4, in the
## order the even-growth rule allows) through the menu, an amulet at Сова, a
## rule at the Капище, checks the save (version 2, armor, said lines) and takes
## the gate to a new run in the bought armor. Saves <out_dir>/base-overview.png,
## base-dialogue.png, base-potap-shop.png, base-hero-armored.png and
## base-check-log.txt. Started by world.gd with `-- --base-check=<dir>`; run it
## with `--fresh --save=user://base_check_save.json`.
extends Node

var out_dir: String = "user://base_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[base-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

## Ransom of the captives (ransom-captives.md §8.2): the row at Офеня after a
## win, Горазд ransomed for 20 gold, his scene over the yard, the save, his gift.
func _ransom(b: Base) -> void:
	var game: Node = get_node("/root/Game")
	await _frames(3)
	game.meta.wins = 1
	game.meta.res.gold = 500
	b._open_menu("trade")
	var ok := await _wait(func() -> bool: return b.screen is ShopScreen, 30)
	if not ok:
		_check(false, "Офеня's trade opens")
		return
	var tr := b.screen as ShopScreen
	var last: Dictionary = tr.rows[tr.rows.size() - 1]
	_check(String(last.text) == "Выкуп полонян", "Офеня shows the ransom row after a win")
	tr.pick(tr.rows.size() - 1)
	ok = await _wait(func() -> bool: return b.screen is ShopScreen and (b.screen as ShopScreen).title == "Офеня — выкуп полонян", 30)
	_check(ok, "«Офеня — выкуп полонян» opens")
	if not ok:
		return
	var rs := b.screen as ShopScreen
	rs.sel = 0
	rs.queue_redraw()
	await _frames(4)
	await _shot("base-ransom-menu.png")
	rs.pick(0)
	_check(int(game.meta.res.gold) == 480 and RansomRules.done(game.meta, "gorazd") and game.meta.story.flags.has("ransom_gorazd"), "Горазд ransomed for 20 gold")
	ok = await _wait(func() -> bool: return b.story != null, 120)
	_check(ok, "Горазд's scene starts over the yard")
	await _play_ransom_scene(b, "gorazd", "base-ransom-scene.png")
	_check(b.story == null and (game.meta.story.get("navi_scenes", {}) as Dictionary).has("rs_gorazd"), "the scene ends and is marked seen")
	var sd := SaveFile.read(game.save_path)
	var sm: Dictionary = sd.get("meta", {})
	var sr: Variant = (sm.get("story", {}) as Dictionary).get("ransom", {})
	_check(sr is Dictionary and int(((sr as Dictionary).get("gorazd", {}) as Dictionary).get("paid", 0)) == 20 and int((sm.get("res", {}) as Dictionary).get("gold", 0)) == 480, "the save holds the ransom and 480 gold")
	b._open_menu("gifts")
	ok = await _wait(func() -> bool: return b.screen is ShopScreen, 30)
	if ok:
		var gs := b.screen as ShopScreen
		var gi := gs.rows.find_custom(func(r: Dictionary) -> bool: return String(r.text).contains("Наковаленка Горазда"))
		_check(gi >= 0 and bool(gs.rows[gi].enabled) and String(gs.rows[gi].text).contains("от: Горазд"), "Сова offers «Наковаленка Горазда — от: Горазд»")
		gs.sel = maxi(gi, 0)
		gs._move(0)
		await _frames(4)
		await _shot("base-ransom-gift.png")
		gs.close()
		await _frames(3)
	b._open_menu("codex")
	ok = await _wait(func() -> bool: return b.screen is CodexScreen, 30)
	if ok:
		var cx := b.screen as CodexScreen
		cx.show_tab(cx.tabs.find("polon"))
		await _frames(4)
		_check(cx.tabs.has("polon") and cx.entries.size() == 1, "the «Полоняне» tab shows Горазд")
		await _shot("base-codex-polon.png")
		cx.close()
		await _frames(3)
	# §8.3: every captive's scene plays and reads (one shot of each captive's line).
	for id in ["milava", "ratibor", "budimir", "nezhdan"]:
		var g0 := int(game.meta.res.gold)
		var price := RansomRules.price(game.meta, RansomRules.table())
		_check(RansomRules.pay(game.meta, id, RansomRules.table()) and int(game.meta.res.gold) == g0 - price, "%s ransomed for %d" % [id, price])
		b._ransom_scene(id)
		await _play_ransom_scene(b, id, "")
		_check((game.meta.story.get("navi_scenes", {}) as Dictionary).has("rs_" + id), "rs_%s played" % id)
	_check(RansomRules.count(game.meta) == 5 and int(game.meta.res.gold) == 500 - 150, "all five ransomed for 150 gold")

## Plays the ransom scene of `id` to its end, closing its boxes; shoots the
## first box to `first_shot` (if any) and the captive's first line to
## base-ransom-<id>.png.
func _play_ransom_scene(b: Base, id: String, first_shot: String) -> void:
	await _wait(func() -> bool: return b.story != null, 120)
	var shot := first_shot == ""
	var own := false
	var name := String(RansomRules.captive(id, RansomRules.table()).get("name", id))
	for i in 3000:
		if b.story == null:
			break
		var cur: Variant = b.story.get("current")
		if cur is DialogueBox:
			await _frames(8)
			if not shot:
				await _shot(first_shot)
				shot = true
			if not own and (cur as DialogueBox).speaker == name:
				await _shot("base-ransom-%s.png" % id)
				own = true
			if b.story != null and b.story.get("current") == cur:
				(cur as DialogueBox).close()
		await get_tree().process_frame
	_check(own, "%s speaks in the scene" % name)

## Paid Нити Доли (dolya-late-threads.md AC 15-18): the «Нити» menu after the
## first Горыныч, buying «Смородина» with its scene, a short bank, the codex.
## ТЗ-ED-03 «Сердечная треба»: the Капище row after the Узелок, two lit (1 + 2
## hearts), one put out (2 back), the zero-hearts state; shots of each.
func _treba(b: Base) -> void:
	var game: Node = get_node("/root/Game")
	var tb := HeartTreba.table()
	game.meta.extra.erase(RoadPack.SAVE_KEY)
	b.use("chur")
	await _wait(func() -> bool: return b.screen is DialogueBox or b.screen is ShopScreen, 60)
	if b.screen is DialogueBox:
		(b.screen as DialogueBox).close()
	var ok := await _wait(func() -> bool: return b.screen is ShopScreen, 60)
	_check(ok, "Капище opens again for the treba")
	if not ok:
		return
	var kap := b.screen as ShopScreen
	var row := (Tune.table("base").kapishe as Dictionary).size() + 1
	kap.sel = row
	kap.queue_redraw()
	await _frames(4)
	await _shot("base-kapishe-treba.png")
	kap.pick(row)
	ok = await _wait(func() -> bool: return b.screen is ShopScreen and b.screen != kap, 60)
	_check(ok, "Сердечная треба submenu opens from the Капище")
	if not ok:
		return
	var sub := b.screen as ShopScreen
	game.meta.res["cores"] = 5
	sub.refresh()
	await _frames(4)
	await _shot("base-treba-none.png")
	sub.pick(0)
	sub.pick(3)
	_check(int(game.meta.res.cores) == 2 and (HeartTreba.state(game.meta, tb).lit as Array) == ["boss", "seer"],
		"two trebas lit for 1 + 2 hearts (left %d, lit %s)" % [int(game.meta.res.cores), HeartTreba.state(game.meta, tb).lit])
	sub.sel = 3
	sub.queue_redraw()
	await _frames(4)
	await _shot("base-treba-two.png")
	sub.pick(0)
	_check(int(game.meta.res.cores) == 4 and (HeartTreba.state(game.meta, tb).lit as Array) == ["seer"], "putting one out returns the last step (2)")
	game.meta.res["cores"] = 0
	sub.refresh()
	sub.sel = 1
	sub.queue_redraw()
	await _frames(4)
	await _shot("base-treba-no-hearts.png")
	game.meta.res["cores"] = 40
	print("[base-check] treba: lit %s, paid %d" % [HeartTreba.state(game.meta, tb).lit, int(HeartTreba.state(game.meta, tb).paid)])
	sub.close()
	await _frames(3)

## ТЗ-LO-01 «Кудель Пряхи»: after a run the Пряха has a menu; a beaten
## Кикимора is a done task with «!» over her; taking it pays 80 embers once.
func _kudel(b: Base) -> void:
	var game: Node = get_node("/root/Game")
	var kt := KudelRules.table()
	await _frames(3)
	game.meta.runs = maxi(1, game.meta.runs)
	game.meta.extra.erase(KudelRules.SAVE_KEY)
	game.meta.bosses["kikimora"] = maxi(1, int(game.meta.bosses.get("kikimora", 0)))
	var fresh := KudelRules.evaluate(game.meta, kt)
	_check("boss_kikimora_1" in fresh, "Кикимора beaten: the Кудель task is done (%s)" % [fresh])
	print("[base-check] ", KudelRules.log_line(game.meta, kt))
	_check(Base.station_kind(b._station("dolya").row, game.meta) == "dolya", "after a run the Пряха has her menu")
	await _walk_to(_station_x("dolya"))
	await _frames(3)
	_check(b._station("dolya").spark, "«!» over the Пряха: a Кудель reward waits")
	await _shot("base-kudel-mark.png")
	b.use("dolya")
	var ok := false
	for i in 8:
		ok = await _wait(func() -> bool: return b.screen is ShopScreen or b.screen is DialogueBox, 120)
		if b.screen is DialogueBox:
			await _frames(10)
			(b.screen as DialogueBox).close()
			await _frames(3)
			continue
		break
	ok = b.screen is ShopScreen and not (b.screen as ShopScreen).title.ends_with("Нити")
	_check(ok, "E at the Пряха opens her menu")
	if not ok:
		return
	await _frames(4)
	await _shot("base-dolya-menu.png")
	var pm := b.screen as ShopScreen
	pm.pick(0)
	ok = await _wait(func() -> bool: return b.screen is ShopScreen and b.screen != pm, 60)
	_check(ok and (b.screen as ShopScreen).title == "Кудель Пряхи", "«Кудель» opens from the Пряха's menu")
	if not ok:
		return
	var ku := b.screen as ShopScreen
	await _frames(4)
	await _shot("base-kudel-menu.png")
	var e0: int = game.meta.embers
	var p0 := KudelRules.pending(game.meta, kt)
	ku.pick(0)
	_check(game.meta.embers == e0 + 80 and KudelRules.pending(game.meta, kt) == p0 - 1 and not KudelRules.claimable(game.meta, "boss_kikimora_1"),
		"Кудель: taken 1, embers +80 (%d -> %d), waiting %d -> %d" % [e0, game.meta.embers, p0, KudelRules.pending(game.meta, kt)])
	ku.pick(0)
	_check(game.meta.embers == e0 + 80, "a taken reward is not paid twice")
	print("[base-check] Кудель забрано 1, угли +%d" % (game.meta.embers - e0))
	ku.refresh()
	await _frames(4)
	await _shot("base-kudel-claim.png")
	ku.close()
	await _frames(3)

func _paid_threads(b: Base) -> void:
	var game: Node = get_node("/root/Game")
	var keep := { "embers": game.meta.embers, "cinder": int(game.meta.res.cinder), "gold": int(game.meta.res.gold), "visits": int(game.meta.story.get("visits", 0)) }
	# UX-2: the «⟡» mark shows after base_marks.afford_after_visits visits (Base.afford_on).
	game.meta.story["visits"] = maxi(int(keep.visits), int(UnlockFlow.table().get("base_marks", {}).get("afford_after_visits", 2)) + 1)
	var gor0 := int(game.meta.bosses.get("gorynych", 0))
	var visits0 := int(game.meta.story.get("visits", 0))
	game.meta.story["visits"] = 9  # UX-3: «⟡» shows only after the first visits (afford_after_visits)
	game.meta.bosses["gorynych"] = 1
	game.meta.embers = 1000
	game.meta.res.cinder = 100
	game.meta.story.places["bridge"] = true
	game.meta.story.paid_threads = {}
	_check(Base.station_kind(b._station("dolya").row, game.meta) in ["threads", "dolya"], "Горыныч beaten: the Пряха has the «Нити» menu")
	await _walk_to(_station_x("dolya"))
	await _frames(3)
	_check(b._station("dolya").afford, "«⟡» over the Пряха with a thread affordable")
	b.use("dolya")
	var ok := false
	for i in 8:
		ok = await _wait(func() -> bool: return b.screen is ShopScreen or b.screen is DialogueBox, 120)
		if b.screen is DialogueBox:
			await _frames(10)
			(b.screen as DialogueBox).close()
			await _frames(3)
			continue
		break
	# Кудель (ТЗ-LO-01): after a run the Пряха first shows her menu, «Нити» is its row 1.
	if b.screen is ShopScreen and not (b.screen as ShopScreen).title.ends_with("Нити"):
		var pm := b.screen as ShopScreen
		pm.pick(1)
		await _wait(func() -> bool: return b.screen is ShopScreen and b.screen != pm, 60)
	ok = b.screen is ShopScreen and (b.screen as ShopScreen).title.ends_with("Нити")
	_check(ok, "E at the Пряха opens «Пряха — Нити»")
	if not ok:
		return
	await _frames(4)
	await _shot("base-dolya-threads.png")
	(b.screen as ShopScreen).pick(0)
	_check(game.meta.embers == 800 and int(game.meta.res.cinder) == 60 and DolyaThreads.bought(game.meta, "pt_bridge_smorodina"), "«Смородина» spun for 200 углей и 40 камня")
	var sd: Dictionary = SaveFile.read(game.save_path)
	var sv: Variant = ((sd.get("meta", {}) as Dictionary).get("story", {}) as Dictionary).get("paid_threads", {}) if sd.get("meta") is Dictionary else {}
	_check(sv is Dictionary and (sv as Dictionary).has("pt_bridge_smorodina"), "the purchase is in the save before the scene")
	var boxes := 0
	for i in 6:
		ok = await _wait(func() -> bool: return b.screen is DialogueBox or b.screen is ShopScreen, 240)
		if b.screen is DialogueBox:
			boxes += 1
			if boxes == 1:
				await _frames(10)
				await _shot("base-dolya-thread-scene.png")
			_note("Пряха: " + (b.screen as DialogueBox).text)
			(b.screen as DialogueBox).close()
			await _frames(3)
			continue
		break
	_check(boxes == 3 and b.screen is ShopScreen, "three Пряха boxes, then the menu again (%d)" % boxes)
	if not b.screen is ShopScreen:
		return
	var th := b.screen as ShopScreen
	_check(th.sel == 0 and String(th.rows[0].sub).contains("спрядена"), "the menu reopens on «Смородина», spun")
	await _frames(4)
	await _shot("base-dolya-thread-bought.png")
	game.meta.bosses["gorynych"] = 2
	game.meta.embers = 100
	th.refresh()
	var e0: int = game.meta.embers
	var c0 := int(game.meta.res.cinder)
	th.pick(1)
	_check(game.meta.embers == e0 and int(game.meta.res.cinder) == c0 and th.status.begins_with("Не хватает"), "a short bank buys nothing: «%s»" % th.status)
	await _frames(4)
	await _shot("base-dolya-thread-short.png")
	th.close()
	await _frames(3)
	b._open_menu("codex")
	ok = await _wait(func() -> bool: return b.screen is CodexScreen, 30)
	if ok:
		var cx := b.screen as CodexScreen
		cx.show_tab(CodexScreen.TABS.find("threads"))
		cx.sel = cx.entries.size() - 3
		cx.queue_redraw()
		await _frames(4)
		var paid: Array = cx.entries.filter(func(e: Dictionary) -> bool: return String(e.title).begins_with("Пряжа:"))
		_check(paid.size() == 3 and bool(paid[0].known) and not bool(paid[1].known), "codex: «Пряжа: Смородина» open, the rest «???»")
		await _shot("base-codex-paid-threads.png")
		cx.close()
		await _frames(3)
	game.meta.bosses["gorynych"] = gor0
	game.meta.story["visits"] = visits0
	game.meta.embers = int(keep.embers)
	game.meta.res.cinder = int(keep.cinder)
	game.meta.res.gold = int(keep.gold)
	game.meta.story["visits"] = int(keep.visits)

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Walks the hero (scripted input) to x; teleports if it takes too long.
func _walk_to(x: float) -> void:
	var p := _w.player
	p.scripted = true
	for i in 400:
		var dx := x - p.position.x
		if absf(dx) < 30.0:
			break
		p.fake = { "move_right": dx > 0.0, "move_left": dx < 0.0 }
		await get_tree().physics_frame
	p.fake = {}
	if absf(x - p.position.x) >= 30.0:
		p.position.x = x
	await _frames(8)

func _station_x(id: String) -> float:
	for row: Dictionary in Tune.table("base").stations:
		if row.id == id:
			return float(row.x) - 60.0
	return 0.0

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var game: Node = get_node("/root/Game")
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	(_d.screen as RuneOfferScreen).take(0)
	await _frames(5)
	_d.run.killer_id = "crawler"
	_d.finish("dead")
	ok = await _wait(func() -> bool: return _d.screen is RunSummaryScreen, 200)
	_check(ok, "summary after the run")
	await _frames(30)
	(_d.screen as RunSummaryScreen).close()
	ok = await _wait(func() -> bool: return _d.phase == "base" and _d.base != null, 200)
	_check(ok, "the base opens after the summary")
	var b := _d.base
	_check(b.stations.size() >= 5, "stations: %d" % b.stations.size())
	_check(b.picked.has("dolya") and String(b.picked.dolya.id) == "dolya_first_death", "Доля: first death (80) beats the swamp line (45): %s" % b.picked.get("dolya", {}).get("id", "-"))
	_check(b.picked.has("potap") and String(b.picked.potap.id) == "potap_first", "Потап greets the first visit: %s" % b.picked.get("potap", {}).get("id", "-"))
	_check(b.picked.has("bayun") and String(b.picked.bayun.id) == "bayun_crawler", "Баюн speaks of the crawler: %s" % b.picked.get("bayun", {}).get("id", "-"))
	# overview: zoom the camera out over the whole yard
	await _walk_to(1350.0)
	var zoom := _w.cam.zoom
	_w.cam.zoom = Vector2.ONE * 0.72
	_w.cam.limit_left = -200
	_w.cam.reset_smoothing()
	await _frames(6)
	# a map of the yard, zoomed OUT on purpose: figures look small here only
	await _shot("base-overview.png")
	_w.cam.zoom = zoom
	_w.cam.limit_left = 0
	# the same yard as the player sees it: Доля, Баюн, Чур at play zoom
	await _walk_to((_station_x("dolya") + _station_x("bayun")) / 2.0)
	_w.cam.reset_smoothing()
	await _frames(20)
	await _shot("base-play.png")
	# Доля
	await _walk_to(_station_x("dolya"))
	_check(b.nearest() != null and b.nearest().id() == "dolya", "hero stands at Доля")
	# dolya-late-threads.md AC 19: before Горыныч the Пряха only talks, no «⟡».
	# Кудель (ТЗ-LO-01): after a run she has her menu («dolya»), still no «⟡».
	var dk := Base.station_kind(b._station("dolya").row, game.meta)
	_check(dk in ["talk", "dolya"] and not StationMarks.affordable(dk, game.meta, Tune.table("base"), Tune.table("armor")), "no Горыныч yet: no threads, no «⟡» over the Пряха (%s)" % dk)
	b.use("dolya")
	ok = await _wait(func() -> bool: return b.screen is DialogueBox, 60)
	_check(ok, "Доля's dialogue box opens")
	await _frames(4)
	await _shot("base-dialogue.png")
	_note("Доля: " + (b.screen as DialogueBox).text)
	await _frames(30)
	(b.screen as DialogueBox).close()
	await _frames(3)
	if b.screen is DialogueBox:  # a lead line after the picked one
		(b.screen as DialogueBox).close()
		await _frames(3)
	if await _wait(func() -> bool: return b.screen is ShopScreen, 20):
		(b.screen as ShopScreen).close()  # the Пряха's menu (Кудель) after her line
		await _frames(3)
	# Капище
	(Legacy.state(game.meta).clears as Dictionary)["0"] = true  # ТЗ-ED-01: the Узелок row shows after the first win
	game.meta.embers = 50000
	game.meta.res = { "gears": 1000, "bronze": 1000, "pearls": 1000, "cinder": 500, "gold": 500, "cores": 40 }
	await _walk_to(_station_x("chur"))
	b.use("chur")
	await _wait(func() -> bool: return b.screen is DialogueBox, 60)
	await _frames(30)
	(b.screen as DialogueBox).close()
	ok = await _wait(func() -> bool: return b.screen is ShopScreen, 60)
	_check(ok, "Капище menu opens after Чур's line")
	(b.screen as ShopScreen).pick(0)
	_check(int(game.meta.up.reroll) == 1 and game.meta.embers == 50000 - 60, "Второй взгляд bought: reroll %d, embers %d" % [int(game.meta.up.reroll), game.meta.embers])
	# fix-plan P1-6: «Крепкая сума» and the endless offering to Род.
	var kap := b.screen as ShopScreen
	var kids: Array = (Tune.table("base").kapishe as Dictionary).keys()
	kap.pick(kids.find("purse"))
	_check(int(game.meta.up.purse) == 1, "Крепкая сума level 1")
	var e0: int = game.meta.embers
	var picks: Array = []
	Events.picked.connect(func(what: String, _o: Array, taken: String, price: Dictionary) -> void: picks.append([what, taken, price]))
	kap.pick(kids.size() + 2)
	_check(int(game.meta.up.offer) == 1 and game.meta.embers == e0 - 500, "offering to Род: 500 embers, count 1")
	_check(not picks.is_empty() and picks[-1][0] == "offering" and int(picks[-1][2].embers) == 500, "pick event: offering 500 embers (%s)" % [picks])
	# Economy review 2026-11-30: the same offering paid in Кощеево злато (rows: embers, cinder, gold).
	var au0: int = int(game.meta.res.gold)
	kap.pick(kids.size() + 4)
	_check(int(game.meta.up.offer) == 2 and int(game.meta.res.gold) == au0 - 46, "offering to Род in gold: 46, count 2")
	kap.sel = kids.size() + 2
	kap.queue_redraw()
	await _frames(4)
	await _shot("base-kapishe-offering.png")
	# ТЗ-ED-01 «Узелок в дорогу»: the row above the Подношение opens the bundle submenu.
	var rp := RoadPack.table()
	game.meta.extra.erase(RoadPack.SAVE_KEY)
	kap.pick(kids.size())
	ok = await _wait(func() -> bool: return b.screen is ShopScreen and b.screen != kap, 60)
	_check(ok, "Узелок submenu opens from the Капище")
	if ok:
		var sub := b.screen as ShopScreen
		await _frames(4)
		await _shot("base-kapishe-roadpack-open.png")
		var e1: int = game.meta.embers
		sub.pick(0)
		_check(RoadPack.packed(game.meta) == "flint" and game.meta.embers == e1 - int(rp.p_min), "Огниво packed for %d embers (bank %d -> %d)" % [int(rp.p_min), e1, game.meta.embers])
		_check(picks[-1][0] == "road_pack" and picks[-1][1] == "flint", "pick event: road_pack flint")
		sub.pick(1)
		_check(RoadPack.packed(game.meta) == "amulet" and game.meta.embers == e1 - int(rp.p_min), "swap to Ладанка refunds the Огниво in full")
		sub.sel = 1
		sub.queue_redraw()
		await _frames(4)
		await _shot("base-kapishe-roadpack.png")
		print("[base-check] road pack: packed %s, price %d, embers %d" % [RoadPack.packed(game.meta), RoadPack.price(game.meta, rp), game.meta.embers])
		sub.close()
	await _frames(3)
	await _treba(b)
	# Сова
	await _walk_to(_station_x("sova"))
	b.use("sova")
	await _wait(func() -> bool: return b.screen is DialogueBox, 60)
	await _frames(30)
	(b.screen as DialogueBox).close()
	ok = await _wait(func() -> bool: return b.screen is ShopScreen, 60)
	var amulets: Array = (Tune.table("base").amulets as Dictionary).keys()
	(b.screen as ShopScreen).pick(amulets.find("beam"))
	_check(game.meta.lantern == "beam" and game.meta.lanterns.has("beam") and int(game.meta.res.cores) == 39, "Луч bought and worn at Сова")
	# fix-plan P1-14: «Летопись Нави» behind Сова's last row.
	StoryRules.note_kill(game.meta, "bat")
	StoryRules.note_kill(game.meta, "crawler")
	StoryRules.note_place(game.meta, "swamp")
	StoryRules.note_thread(game.meta, "swamp", 3)
	(b.screen as ShopScreen).pick(amulets.size())
	ok = await _wait(func() -> bool: return b.screen is CodexScreen, 30)
	_check(ok, "Сова opens «Летопись Нави»")
	if ok:
		var cx := b.screen as CodexScreen
		cx.show_tab(CodexScreen.TABS.find("foes"))
		await _frames(4)
		await _shot("base-codex-foes.png")
		cx.show_tab(CodexScreen.TABS.find("threads"))
		await _frames(4)
		await _shot("base-codex-threads.png")
		cx.close()
	await _frames(3)
	# Потап
	await _walk_to(_station_x("potap"))
	b.use("potap")
	await _wait(func() -> bool: return b.screen is DialogueBox, 60)
	await _frames(30)
	(b.screen as DialogueBox).close()
	ok = await _wait(func() -> bool: return b.screen is ShopScreen, 60)
	_check(ok, "Потап's armor menu opens")
	var shop := b.screen as ShopScreen
	var slots: Array = (Tune.table("armor").slots as Dictionary).keys()
	var before: int = game.meta.embers
	shop.pick(slots.find("torso"))
	_check(int(game.meta.armor.torso) == 1 and game.meta.embers == before - _tier1_embers(), "torso tier 1 for %d embers" % _tier1_embers())
	shop.pick(slots.find("torso"))
	shop.pick(slots.find("torso"))
	_check(int(game.meta.armor.torso) == 2 and shop.status.begins_with("Сначала"), "even growth blocks torso 3: «%s»" % shop.status)
	shop.sel = slots.find("torso")
	shop.queue_redraw()
	await _frames(4)
	await _shot("base-potap-shop.png")
	for t in range(1, 5):
		for s: String in slots:
			if int(game.meta.armor[s]) < t:
				shop.pick(slots.find(s))
	_check(DialogueRules.title_of(game.meta.armor) == 4, "every slot at tier 4: %s" % [game.meta.armor])
	# fix-plan P1-6: the weapon rack behind the armor list.
	shop.pick(slots.size())
	ok = await _wait(func() -> bool: return b.screen is ShopScreen and (b.screen as ShopScreen).title.ends_with("Оружие"), 60)
	_check(ok, "Потап's weapon rack opens from the armor list")
	if ok:
		var rack := b.screen as ShopScreen
		var wids := Base.weapon_ids()
		var si := wids.find_custom(func(it: Dictionary) -> bool: return it.id == "spear" and not it.sub)
		rack.pick(si)
		_check(game.meta.weapons.get("spear", false) and game.meta.weapon == "spear", "Рогатина bought and taken to the start")
		rack.sel = si
		rack.queue_redraw()
		await _frames(4)
		await _shot("base-potap-weapons.png")
		rack.sel = wids.size()
		rack._move(0)
		await _frames(3)
		await _shot("base-potap-weapons-scrolled.png")
		# Перековка (late-weapons-prices.md §8.3): Коса Мары, not found yet, then forged.
		var mi := wids.find_custom(func(it: Dictionary) -> bool: return it.id == "marascythe" and not it.sub)
		_check(mi >= 0, "Коса Мары stands on Потап's forge shelf")
		var keep := { "cinder": int(game.meta.res.cinder), "gold": int(game.meta.res.gold), "cores": int(game.meta.res.cores) }
		var kos0 := int(game.meta.bosses.get("koschei", 0))
		rack.sel = mi
		rack._move(0)
		await _frames(4)
		await _shot("base-potap-forge-unknown.png")
		rack.pick(mi)
		_check(game.meta.weapon != "marascythe", "an unfound Коса Мары cannot be forged: «%s»" % rack.status)
		game.meta.story.arms_found["marascythe"] = 1
		game.meta.bosses["koschei"] = maxi(kos0, 1)
		game.meta.res.cinder = 30
		game.meta.res.gold = 45
		game.meta.res.cores = 1
		rack.refresh()
		rack.pick(mi)
		var bank0 := int(game.meta.res.cinder) + int(game.meta.res.gold) + int(game.meta.res.cores)
		_check(game.meta.weapon == "marascythe" and bank0 == 0, "Коса Мары forged for 30 камня, 45 злата, 1 сердце (bank %d)" % bank0)
		rack.sel = Base.weapon_ids().find_custom(func(it: Dictionary) -> bool: return it.id == "marascythe" and not it.sub)
		rack._move(0)
		await _frames(4)
		await _shot("base-potap-forge-bought.png")
		for k: String in keep:
			game.meta.res[k] = keep[k]
		game.meta.bosses["koschei"] = kos0
		rack.close()
		await _frames(3)
		game.meta.weapon = "stick"
	b._open_menu("trade")
	ok = await _wait(func() -> bool: return b.screen is ShopScreen, 30)
	if ok:
		var g0 := int(game.meta.res.gears)
		(b.screen as ShopScreen).pick(0)
		_check(int(game.meta.res.gears) == g0 - 3, "Офеня's barter takes 3 gears")
		# LD-5: with cinder in the bank Офеня also takes it two for one (row 6 = cinder -> gears).
		var c0 := int(game.meta.res.cinder)
		(b.screen as ShopScreen).pick(6)
		_check(int(game.meta.res.cinder) == c0 - 2, "Офеня takes 2 калёный камень for 1 болотное железо")
		await _frames(4)
		await _shot("base-ofenya-trade.png")
		(b.screen as ShopScreen).close()
	await _ransom(b)
	# fix-plan P1-9: Пепел vows at the Пророк.
	game.meta.wins = 2
	b._open_menu("prophet")
	ok = await _wait(func() -> bool: return b.screen is ShopScreen, 30)
	_check(ok, "the Пророк opens the Пепел list")
	if ok:
		var pr := b.screen as ShopScreen
		var vids := Ash.order(Ash.table())
		pr.pick(1 + vids.find("hp"))
		pr.pick(1 + vids.find("hp"))
		pr.pick(1 + vids.find("haven"))
		_check(int(game.meta.story.ash) == 4 and Ash.mult("enemy_hp") > 1.39 and Ash.mult("haven_heal") == 0.0, "vows taken: Пепел %d, hp ×%.2f" % [int(game.meta.story.ash), Ash.mult("enemy_hp")])
		pr.pick(1 + vids.find("dark"))
		pr.pick(1 + vids.find("dark"))
		# БЛ-2: the cap is cap_first_boss + cap_per_win × wins (ash.json), not a fixed 6.
		var capn := Ash.cap(game.meta.wins, Ash.table(), game.meta.bosses_beaten())
		for id in ["swift", "elite", "heal", "thief", "moonless", "stingy", "swarm"]:
			if int(game.meta.story.ash) >= capn:
				break
			pr.pick(1 + vids.find(id))
		_check(int(game.meta.story.ash) == capn, "filled to the cap %d after 2 wins: Пепел %d" % [capn, int(game.meta.story.ash)])
		pr.pick(1 + vids.find("needle"))
		_check(int(game.meta.story.ash) == capn and pr.status != "", "the cap refuses one more point: «%s»" % pr.status)
		pr.sel = 1 + vids.find("dmg")
		pr.queue_redraw()
		await _frames(4)
		await _shot("base-prophet-ash.png")
		pr.close()
		await _frames(3)
		game.meta.story.vows = {}
		game.meta.story.ash = 0
		Ash.vows = {}
		game.meta.wins = 0
	await _paid_threads(b)
	await _kudel(b)
	shop = null
	await _frames(5)
	_check(_look_tier() == 5, "hero look: tier %d" % _look_tier())
	_w.player.position.x = _station_x("potap") - 260.0
	_w.player.face = 1
	_w.cam.zoom = Vector2.ONE * 2.2
	_w.cam.reset_smoothing()
	await _frames(6)
	await _shot("base-hero-armored.png")
	_w.cam.zoom = zoom
	var sd := SaveFile.read(game.save_path)
	_check(int(sd.get("version", 0)) == SaveFile.VERSION and int(sd.meta.armor.head) == 4 and (sd.meta.story.said as Dictionary).has("potap_first"),
		"save v%s holds armor %s and said lines" % [sd.get("version"), sd.meta.get("armor")])
	# gate
	await _walk_to(_station_x("gate") + 60.0)
	b.use("gate")
	ok = await _wait(func() -> bool: return _d.run != null and _d.screen is RuneOfferScreen, 300)
	_check(ok, "the gate starts a new run")
	await _frames(3)
	_check(_look_tier() == 5 and _w.amulet_id == "beam", "new run: armored hero (tier %d), amulet %s" % [_look_tier(), _w.amulet_id])
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("base-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)

## Armour look shown: the drawn hero's whole-body tier, or the rig's helmet and
## torso tier (both must agree), 0 when unknown.
func _look_tier() -> int:
	var vis: Node = _w.player.visual
	if vis is HeroVisual:
		var hv := vis as HeroVisual
		var h := int(hv.tiers.get("helmet", 0))
		return h if h == int(hv.tiers.get("torso_armor", 0)) else 0
	# The redrawn hero (v2) draws one look for every tier for now: the worn tier.
	if vis and bool(vis.get("look_v2")):
		return int(vis.get("worn_tier"))
	return int(vis.get("tier")) if vis and vis.get("tier") != null else 0


## Tier-1 armor price in embers from armor.json: round(e1 × cost_scale).
func _tier1_embers() -> int:
	var t: Dictionary = Tune.table("armor")
	return roundi(float(t.get("e1", 150)) * float(t.get("cost_scale", 1.0)))
