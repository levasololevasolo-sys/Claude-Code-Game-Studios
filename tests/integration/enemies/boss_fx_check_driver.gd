## Live check of the painted boss effects (user request 2026-11-30 «сами снаряды
## ... от атак боссов», art-requests/boss-redraw/FX_ORDER.md): for each boss with
## strips in assets/art/fx/bosses/boss_fx.json it opens the boss's arena, spawns
## the boss, lays every strip along the floor as a looping burst at its game size
## next to the hero, and saves a shot; the strikes that land (registry
## "impact") again on the floor, shot at the flash and as they break up
## (bfx-<id>-impact-a/b.png). For a boss on the LairBoss hazards (clod,
## pend, wave) it also injects one of each mid-flight and shoots the drawn hazard
## layer. Asserts every strip loads and every burst frees itself after its run.
## Started by world.gd with `-- --boss-fx-check=<dir> [--boss=<id>]`.
## Writes <dir>/bfx-<id>.png, <dir>/bfx-<id>-hazards.png and boss-fx-check-log.txt.
extends Node

var out_dir: String = "user://boss_fx"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[boss-fx] ", s)
	_lines.append(s)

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
		if is_instance_valid(_w.player):
			_w.player.hp = maxf(_w.player.hp, 300.0)
		await get_tree().physics_frame

func _run() -> void:
	var reg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BossFx.JSON_PATH))
	var ids: Array = reg.keys().filter(func(k: String) -> bool: return not k.begins_with("_"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss="):
			ids = [a.trim_prefix("--boss=")]
	for id: String in ids:
		await _one(id, reg.get(id, {}))
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("boss-fx-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

func _one(id: String, strips: Dictionary) -> void:
	_note("--- %s (%d strips)" % [id, strips.size()])
	var mini := not Tune.table("bosses").has(id)
	var lw := Tune.f("lair_room_w") if mini else LairBoss.arena_w(id)
	_w.tier = int(MiniBossRules.row(Tune.table(MiniBossRules.TABLE), id).tier) if mini else int(Tune.row("bosses", id).get("tier", 2))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_w.start_room({ "w": lw, "plats": [], "packs": [], "portal": false, "lair": true }, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = true
	var boss: LairBoss = MiniBoss.make_mb(id) if mini else LairBoss.make(id)
	var g := Tune.f("ground_y")
	_w.spawn_enemy(boss, Vector2(lw * 0.8, g), 0, false, 4242)
	p.position = Vector2(lw * 0.3, g)
	_w.cam.reset_smoothing()
	await _frames(20)
	# her intro (poster, then the dialogue box that pauses the game) plays out
	# first: the bursts below are timed in frames of a running game
	for i in 600:
		if not BossIntro.open_any(get_tree()) and boss.poster_t <= 0.0 and i > 60:
			break
		await _frames(1)
	boss.set_physics_process(false)  # hold the boss still: the shot is about the strips
	# every strip as a looping burst, in a row centred on the hero
	var names: Array = strips.keys()
	var gap := 1150.0 / maxf(names.size(), 1.0)
	var x0 := p.position.x - 575.0 + gap * 0.5
	var bursts: Array = []
	for i in names.size():
		var n := String(names[i])
		_ok(BossFx.has(id, n), "%s/%s: strip loads (%d frames)" % [id, n, int((strips[n] as Dictionary).get("frames", 0))])
		var row := i % 2
		var b := BossFx.spawn(boss._fx, id, n, Vector2(x0 + gap * i, g - 260.0 * row), "", 8.0, -1.0, false)
		if b:
			bursts.append(b)
	await _frames(15)
	await _shot("bfx-%s.png" % id)
	var longest := 0.0
	for b: Variant in bursts:
		if is_instance_valid(b):
			longest = maxf(longest, b.length())
	await _frames(int(60 * (longest + 0.3)))
	_ok(bursts.all(func(b: Variant) -> bool: return not is_instance_valid(b)), "%s: every burst freed itself" % id)
	# the strikes that land (row "impact"): each on the floor by the hero, shot
	# at the flash (0.1 s) and as it breaks up (0.4 s) - flash, light on the
	# ground, sparks or grit, the mark it leaves
	var hits: Array = names.filter(func(n: Variant) -> bool: return not (strips[n] as Dictionary).get("impact", {}).is_empty())
	if not hits.is_empty():
		var hg := 1000.0 / float(hits.size())
		for i in hits.size():
			var n := String(hits[i])
			var ph := "hit" if BossFx.span(BossFx.row(id, n), "hit").y < int((strips[n] as Dictionary).get("frames", 1)) else ""
			BossFx.spawn(boss._fx, id, n, Vector2(p.position.x - 500.0 + hg * (i + 0.5), g + 8.0), ph, 12.0, 160.0)
		await _frames(4)
		await _shot("bfx-%s-impact-a.png" % id)
		await _frames(20)
		await _shot("bfx-%s-impact-b.png" % id)
		await _frames(90)
	# the boss's own hazard layer, one of each painted hazard mid-flight
	var hz := _hazards(id, boss, p.position.x, g)
	if not hz.is_empty():
		boss.hazards.assign(hz)
		boss._fx.queue_redraw()
		await _frames(2)
		await _shot("bfx-%s-hazards.png" % id)
		boss.hazards.clear()
	# the boss's own moves whose body is a painted effect, held mid-blow
	for mv: Dictionary in _moves(id, boss, p.position.x, g):
		boss.st = String(mv.st)
		boss.t = float(mv.get("t", 0.2))
		for k: String in mv:
			if k not in ["st", "t", "shot"]:
				boss.set(k, mv[k])
		boss.queue_redraw()
		boss._fx.queue_redraw()
		await _frames(2)
		await _shot("bfx-%s-%s.png" % [id, String(mv.shot)])
	if id == "gorynych":
		await _gorynych_reel(boss)
	boss.st = "idle"
	boss.queue_free()
	await _frames(2)

## Горыныч's blows played live, shot through wind-up, blow and recoil (user
## 2026-11-30 «анимации атаки»): a breath, a bite. Asserts each reaches its blow.
func _gorynych_reel(boss: LairBoss) -> void:
	boss.set_physics_process(true)
	# the other two heads too (phase 1 shows one): every neck tile and the
	# middle neck that comes down from above, joined to its head in a blow
	var heads: Array = boss.get("heads")
	for sl: Array in [[0, 3], [-1, 2]]:
		if (boss.call("_head", int(sl[0])) as Dictionary).is_empty():
			heads.append(boss.call("_new_head", int(sl[0]), int(sl[1])))
	await _frames(90)
	for plan: Array in [[1, "breath", ["breath_w", "breath", "breath", "down"], [0.55, 0.08, 0.7, 0.05]],
			[1, "bite", ["bite_w", "bite", "down"], [0.6, 0.3, 0.08]],
			[0, "slam", ["slam_w", "slam", "down"], [0.6, 0.02, 0.08]],
			[-1, "bite", ["bite_w", "bite", "down"], [0.6, 0.3, 0.08]]]:
		var hd: Dictionary = boss.call("_head", int(plan[0]))
		if hd.is_empty():
			_ok(false, "gorynych: head %d for the %s reel" % [int(plan[0]), String(plan[1])])
			continue
		var waited := 0
		while String(hd.st) != "rest" and waited < 1200:
			await _frames(1)
			waited += 1
		boss.call("_start", hd, String(plan[1]))
		var states: Array = plan[2]
		var after: Array = plan[3]
		var seen := 0
		for i in states.size():
			var st := String(states[i])
			waited = 0
			while String(hd.st) != st and waited < 400:
				await _frames(1)
				waited += 1
			var hold := float(after[i])
			if st.ends_with("_w"):
				hold = float(hd.get("t0", 0.0)) * hold
			var since := float(hd.get("at", 0.0))
			while float(hd.get("at", 0.0)) - since < hold and String(hd.st) == st:
				await _frames(1)
			if String(hd.st) == st:
				seen += 1
				await _shot("bfx-gorynych-reel-%s%s-%d-%s.png" % [String(plan[1]), "" if int(plan[0]) == 1 else "-side%d" % int(plan[0]), i, st])
		_ok(seen == states.size(), "gorynych: the %s reel shows wind-up, blow and recoil (%d/%d)" % [String(plan[1]), seen, states.size()])
	boss.set_physics_process(false)

## One of each hazard the boss draws with a painted strip, placed round the hero.
func _hazards(id: String, boss: LairBoss, hx: float, g: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match id:
		"kikimora":
			out.append({ "kind": "clod", "p": Vector2(hx + 160.0, g - 200.0), "v": Vector2(300.0, -100.0), "t": 9.0, "b": 0, "spin": 0.0 })
			out.append({ "kind": "pend", "x": hx + 420.0, "t": boss.stat("pend_warn") + boss.stat("pend_act") * 0.6, "hit": true })
			out.append({ "kind": "wave", "x": hx - 260.0, "dir": 1, "t": boss.stat("wave_life") * 0.5, "hit": true })
			out.append({ "kind": "pend", "x": hx - 520.0, "t": boss.stat("pend_warn") * 0.6, "hit": true })
		"morena", "koschei":
			var sw := boss.stat("spear_warn")
			var act := boss.stat("spear_act")
			out.append({ "kind": "spear", "x": hx + 200.0, "t": sw + act * 0.2, "hit": true, "done": true })
			out.append({ "kind": "spear", "x": hx + 380.0, "t": sw + act * 0.7, "hit": true, "done": true })
		"likho":
			var ww := boss.stat("woe_warn")
			out.append({ "kind": "woe", "x": hx + 220.0, "t": ww * 0.6, "hit": true })
			out.append({ "kind": "woe", "x": hx + 450.0, "t": ww + boss.stat("woe_act") * 0.5, "hit": true })
			out.append({ "kind": "wave", "x": hx - 250.0, "dir": -1, "t": 1.0, "hit": true, "v": 300.0 })
		"vodyanoy":
			out.append({ "kind": "mzone", "look": "spout", "x": hx + 300.0, "w": 120.0, "h": 260.0, "t": 1.0 + 0.2, "warn": 1.0, "act": 0.6, "hit": true })
		"viy":
			out.append({ "kind": "mzone", "look": "slam", "x": hx + 300.0, "w": 200.0, "h": 120.0, "t": 1.0 + 0.15, "warn": 1.0, "act": 0.4, "hit": true })
		"gorynych":
			var tw := boss.stat("tail_warn")
			out.append({ "kind": "tail", "x": hx + 260.0, "t": tw + boss.stat("tail_act") * 0.4, "warn": tw, "hit": true })
			var rw := boss.stat("rain_warn")
			out.append({ "kind": "rain", "x": hx - 240.0, "t": rw * 0.85, "warn": rw, "hit": true })
			out.append({ "kind": "rain", "x": hx - 420.0, "t": rw * 0.65, "warn": rw, "hit": true })
		"yaga":
			out.append({ "kind": "flask", "p": Vector2(hx + 150.0, g - 260.0), "v": Vector2(200.0, -50.0), "t": 9.0, "brew": "poison" })
			out.append({ "kind": "flask", "p": Vector2(hx + 300.0, g - 330.0), "v": Vector2(-260.0, 60.0), "t": 9.0, "brew": "slow", "win": true })
			out.append({ "kind": "puddle", "x": hx + 260.0, "t": 2.0, "brew": "poison" })
			out.append({ "kind": "puddle", "x": hx + 470.0, "t": 2.0, "brew": "slow" })
			out.append({ "kind": "crow", "p": Vector2(hx - 200.0, g - 240.0), "side": -1, "t": 2.0, "warn": 0.5, "dir": Vector2(0.9, 0.4).normalized(), "aim": Vector2(hx, g), "hit": true, "life": 9.0 })
			out.append({ "kind": "fire", "x": hx - 420.0, "t": 1.0, "hit": true })
			out.append({ "kind": "wave", "x": hx - 300.0, "dir": -1, "t": 1.0, "hit": true })
	return out

## Poses {st, t, field: value..., shot} that show a painted move body.
func _moves(id: String, boss: LairBoss, hx: float, g: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match id:
		"morena", "koschei":
			boss.position = Vector2(hx + 380.0, g)
			boss.face = -1
			out.append({ "st": "breath", "t": 0.5, "breath_ang": PI + 0.15, "shot": "breath" })
			out.append({ "st": "scythe", "t": boss.stat("scythe_time") * 0.5, "shot": "arc" })
		"likho":
			boss.position = Vector2(hx + 520.0, g)
			boss.face = -1
			out.append({ "st": "gaze", "t": 0.8, "gaze_ang": PI - 0.35, "shot": "gaze" })
	if id == "vodyanoy":
		boss.position = Vector2(hx - 320.0, g)
		out.append({ "st": "pull", "t": 0.8, "shot": "whirl" })
	if id == "viy":
		out.append({ "st": "beam", "t": 0.8, "beam_on": true, "beam_ang": PI - 0.3, "shot": "gaze" })
	if id == "koschei":
		out.append({ "st": "idle", "t": 0.0, "tele_t": boss.stat("p1_tele_warn") * 0.5, "tele_x": hx - 260.0, "shot": "tele" })
	return out
