## Look check of the hero's secondary weapons and the hand swap (user
## 2026-12-01 «анимации и снаряды доп оружия все переделать и убрать
## затычки»). Fires each of the 12 kinds of subweapons.json at live crawlers
## and saves screenshots in flight and at the hit: <out_dir>/sub-<id>-<n>.png.
## Then trades the hands (Tab) and saves the swap mid-way: swap-<n>.png.
## Checks: every kind makes its shot / hits, no shot stays drawn by code
## (HeroShot.painted()), the swap swaps. Started by world.gd with
## `-- --sub-fx-check=<dir>`.
extends Node

const HERO_X: float = 1200.0
## [id, enemy distances ahead px, frames to the shots after the press,
## optional { tag: shot name suffix, face: -1 to face left }]
const PLAN: Array = [
	["bow", [420], [5, 14]],
	["crossbow", [420], [4, 12]],
	["javelin", [300, 420], [6, 16]],
	["sling", [380], [5, 16]],
	["axes", [260], [8, 24]],
	["bomb", [360], [14, 40]],
	["beartrap", [200], [6, 40, 48]],
	["spikes", [160], [4, 20]],
	["totem", [380], [20, 50]],
	["boltwand", [180, 320, 460], [2, 5, 9, 13, 18, 28]],
	["boltwand", [], [3, 8, 14, 24], { "tag": "-air" }],
	["boltwand", [-200, -340], [3, 8, 14, 24], { "tag": "-left", "face": -1 }],
	["windflute", [160], [3, 12]],
	["navbell", [140], [3, 12]],
]

var out_dir: String = "user://sub_fx_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[sub-fx-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _frames(n: int, keys: Dictionary = {}) -> void:
	var p: Player = _w.player
	for i in n:
		p.fake = keys
		await p.stepped
	p.fake = {}

func _clear() -> void:
	for n in _w.get_children():
		if n is Enemy or n is EnemyShot or n is HeroShot:
			if n is Enemy:
				n.remove_from_group("enemies")
			n.queue_free()

func _place() -> void:
	var p: Player = _w.player
	p.scripted = true
	p.position = Vector2(HERO_X, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	p.face = 1
	p.hp = 1000.0
	p.sub_cd = 0.0
	_w.cam.reset_smoothing()

func _foe(x: float) -> Enemy:
	var c := _w.spawn_enemy(EnemyRoster.make("crawler"), Vector2(x, Tune.f("ground_y")), -1, false, 3)
	c.max_hp = 100000.0
	c.hp = c.max_hp
	c.asleep = false
	return c

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))

func _code_drawn() -> int:
	var n := 0
	for c in _w.get_children():
		if c is HeroShot and not c.is_queued_for_deletion() and c.has_method("painted") and not bool(c.call("painted")):
			n += 1
	return n

func _run() -> void:
	await _frames(10)
	var p: Player = _w.player
	for row: Array in PLAN:
		var id := String(row[0])
		var opt: Dictionary = row[3] if row.size() > 3 else {}
		var name := id + String(opt.get("tag", ""))
		_clear()
		_place()
		p.face = int(opt.get("face", 1))
		p.equip(Weapon.make(id, Weapon.SUB))
		var foes: Array[Enemy] = []
		for d: Variant in row[1]:
			foes.append(_foe(HERO_X + float(d)))
		var hits := [0]
		for f in foes:
			f.damaged.connect(func(_e: Enemy, _a: float, _h: Hit) -> void: hits[0] += 1)
		await _frames(6)
		await _frames(1, { "sub": true })
		var at := 1
		var k := 0
		for when: Variant in row[2]:
			await _frames(maxi(int(when) - at, 0))
			at = int(when)
			k += 1
			await _shot("sub-%s-%d" % [name, k])
			if k == 1:
				_ok(_code_drawn() == 0, "%s: no shot drawn by code" % name)
		await _frames(50)
		if foes.is_empty():
			_ok(hits[0] == 0, "%s: nothing to hit, nothing hit" % name)
		else:
			_ok(hits[0] >= foes.size() if id == "boltwand" else hits[0] > 0, "%s: hit the crawlers (%d hits)" % [name, hits[0]])
	# The hand swap: a spare in the second hand, Tab, the trade on screen.
	_clear()
	_place()
	p.equip(Weapon.make("blade", Weapon.ARM))
	p.hands.spare = Weapon.make("batog", Weapon.ARM)
	p.hands.cd = 0.0
	await _frames(8)
	await _shot("swap-0")
	await _frames(1, { "swap": true })
	_ok(p.weapon.id == "batog" and p.hands.spare.id == "blade", "Tab trades the hands (now %s, spare %s)" % [p.weapon.id, p.hands.spare.id])
	for i in 3:
		await _frames(3)
		await _shot("swap-%d" % (i + 1))
	await _frames(20)
	await _shot("swap-4")
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("sub-fx-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)
