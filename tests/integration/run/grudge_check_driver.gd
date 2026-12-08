## Scripted check of the Узел гибели and the Рушник забега (redesign-plan Н-8 /
## СВ-5, И-7). Starts a Swamp run (level seed 7007) with a grudge three runs old:
## the Трясинник of section 1 must stand as «Трясинник, что тебя сгубил» with its
## way shown, the knot must refuse the hero while the guard lives, give its
## embers back once the guard falls (grudge_ev "answered"), then the hero is
## killed by a Трясинник: the summary must say the grudge is answered, tie a new
## knot and draw the towel. Saves <out_dir>/grudge-guard.png, grudge-picked.png,
## grudge-summary.png and grudge-check-log.txt.
## Started by world.gd with `-- --grudge-check=<dir>`; run it with
## `--fresh --save=user://grudge_save.json`.
extends Node

const SEED: int = 7007
const EMBERS: int = 23

var out_dir: String = "user://grudge_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	var meta: MetaState = get_node("/root/Game").meta
	meta.runs = 4
	meta.grudge = { "kind": "crawler", "name": "Трясинник", "loc": 1, "section": 1, "embers": EMBERS, "age": 3 }
	RunDirector.level_seed_override = SEED
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[grudge-check] ", s)

func _check(ok: bool, what: String) -> void:
	_note(("OK   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _wait(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _tp(at: Vector2) -> void:
	var p := _w.player
	p.position = at - Vector2(0, 2)
	p.velocity = Vector2.ZERO
	_w.cam.reset_smoothing()

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var ok := await _wait(func() -> bool: return _d.screen is RuneOfferScreen)
	_check(ok, "run starts with a rune offer")
	if ok:
		(_d.screen as RuneOfferScreen).take(0)
	ok = await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null)
	_check(ok, "the Swamp is one graph level")
	if not ok:
		_finish()
		return
	var knots: Array = _w.get_children().filter(func(c: Node) -> bool: return c is SoulKnot)
	_check(knots.size() == 1, "one soul knot is laid (%d)" % knots.size())
	if knots.is_empty():
		_finish()
		return
	var k: SoulKnot = knots[0]
	_check(k.guard != null and k.guard.kind_id == "crawler" and k.guard.mark != "", "the knot is guarded by an elite Трясинник")
	var tag: Node = k.guard.get_children().filter(func(c: Node) -> bool: return c is GrudgeKeeper.Tag).front() if k.guard else null
	_check(tag != null and String(tag.get("text")) == "Трясинник, что тебя сгубил", "the guard is named «Трясинник, что тебя сгубил»")
	_check(tag != null and String(tag.get("rule")) != "", "the guard's way is shown: %s" % (tag.get("rule") if tag else ""))
	_check(_d._toast.begins_with("Доля") or _d._toast.begins_with("Пряха"), "Пряха (Доля) hints after 3 runs: %s" % _d._toast)
	_check(_d.run.grudge_ev == "placed", "run grudge_ev is placed")
	var p := _w.player
	p.scripted = false
	p.inv = 1.0e6
	_tp(k.position + Vector2(-150, 0))
	k.guard.asleep = true
	await _frames(30)
	await _shot("grudge-guard.png")
	# The knot refuses the hero while its guard stands.
	_tp(k.position)
	await _frames(6)
	_check(is_instance_valid(k) and not k.taken, "the knot cannot be taken while the guard lives")
	var before := _d.run.embers
	var kpos := k.position
	k.guard.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, k.guard.position.x, 0.0))
	await _frames(4)
	_tp(kpos + Vector2(-40, 0))
	ok = await _wait(func() -> bool: return _d.run.grudge_ev == "answered", 200)
	_check(ok, "beating the guard and touching the knot answers the grudge")
	_check(_d.run.embers >= before + EMBERS, "embers came back (%d -> %d)" % [before, _d.run.embers])
	_check(_d._toast.begins_with("Баюн"), "Баюн's revenge line: %s" % _d._toast)
	await _frames(10)
	await _shot("grudge-picked.png")
	# Death by a Трясинник: the summary settles the old grudge and ties a new one.
	var killer: Enemy = null
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.dead and e.kind_id == "crawler":
			killer = e
			break
	_check(killer != null, "a Трясинник is left in the level to kill the hero")
	p.inv = 0.0
	p.revives = 0
	p.hp = 1.0
	var h := Hit.make(Hit.Kind.CONTACT, 50.0, p.position.x + 10.0, 0.0)
	h.source = killer
	p.hurt(h)
	ok = await _wait(func() -> bool: return _d.screen is RunSummaryScreen, 900)
	_check(ok, "the run summary opens after death")
	if ok:
		var scr := _d.screen as RunSummaryScreen
		var ls := "\n".join(scr.lines())
		_check(ls.contains("Обида снята"), "the summary says the grudge is answered")
		_check(ls.contains("Совет:"), "the summary gives the killer's advice")
		_check(ls.contains("остался узел"), "the summary says a new knot stays")
		var ids := scr.towel().map(func(m: Dictionary) -> String: return String(m.m))
		_check("grudge_off" in ids and "knot" in ids and ids.back() == "death", "the towel holds grudge_off, knot, death: %s" % [ids])
		var g: Dictionary = get_node("/root/Game").meta.grudge
		_check(String(g.get("kind", "")) == "crawler" and int(g.get("age", -1)) == 0, "the new grudge is the Трясинник, age 0: %s" % g)
		await _frames(10)
		await _shot("grudge-summary.png")
	_finish()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("grudge-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	RunDirector.level_seed_override = -1
	get_tree().paused = false
	CheckExit.quit(self, 1 if _fail > 0 else 0)
