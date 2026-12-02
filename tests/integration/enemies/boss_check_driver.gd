## Scripted lair boss check (GDD enemies-and-elites §3.8-3.9): builds the lair
## with its platforms, wakes Кикимора, and a scripted hero (high hp, strikes
## with a heavy hit) fights her through phase 1, the 65% summon, the rage at 50%
## (water rises), the 30% summon, until she dies. Checks the intro / rage / death
## lines, at least 4 different attacks with wind-ups, summons, water, and that
## minions and hazards vanish with her. Saves <out_dir>/boss-kikimora-intro.png,
## -attack.png, -phase2.png, -dead.png and boss-check-log.txt.
## Started by world.gd with `-- --boss-check=<dir>`; with `--navi-stage` too it
## hands over to navi_boss_check_driver.gd (the Навья стадия of `--boss=<id>`).
extends Node

## Damage of one scripted hero blow (the hero's own weapon is too weak to finish
## her inside the check's time budget).
const BLOW: float = 34.0
const BLOW_GAP: int = 30
## Every boss id the check has a script for (QL-03). Must equal the keys of
## bosses.json (boss_check_ids_test.gd); an id outside it is a FAIL, never a
## silent run of another boss's script.
const SCENARIOS: Array[String] = ["kikimora", "likho", "morena", "gorynych", "koschei", "yaga"]

var out_dir: String = "user://boss_check"
## Boss row id: `--boss=<id>` (kikimora default, likho = Лихо Одноглазое on tier 2,
## morena = Морена on tier 3).
var boss_id: String = "kikimora"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []
var _boss: LairBoss

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

## True when `id` (exact case, no normalisation) has a scripted fight here.
static func is_known_id(id: String) -> bool:
	return SCENARIOS.has(id)

func _note(s: String) -> void:
	print("[boss-check] ", s)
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
		await get_tree().physics_frame

## Keeps the hero alive and near her; strikes every BLOW_GAP frames until `cond`.
func _fight(cond: Callable, max_frames: int, blow: float = BLOW) -> bool:
	var p := _w.player
	for i in max_frames:
		if not is_instance_valid(_boss) or cond.call():
			return is_instance_valid(_boss) and cond.call() or not is_instance_valid(_boss)
		p.hp = maxf(p.hp, 500.0)
		var dx := _boss.position.x - p.position.x
		p.fake = { &"move_right": dx > 160.0, &"move_left": dx < -160.0, &"strike": false }
		if blow > 0.0 and i % BLOW_GAP == 0 and absf(dx) < 260.0 and not _boss.dead and _boss.summon_queue.is_empty() and _boss.st != "summon_w":
			var h := Hit.make(Hit.Kind.STRIKE, blow, p.position.x, 0.0)
			h.source = p
			_boss.hurt(h)
		await get_tree().physics_frame
	p.fake = {}
	return is_instance_valid(_boss) and cond.call()

## The intro the boss's dialogue box showed after the poster (BossIntro; the
## box closes itself for a scripted hero): "" if none came in 6 s.
func _intro_text() -> String:
	await _fight(func() -> bool: return BossIntro.shown.has(_boss.boss_id), 360, 0.0)
	return String(BossIntro.shown.get(_boss.boss_id, ""))

## БС-3: the lubok poster is up, she holds still under it, then it goes.
func _poster_check(id: String) -> void:
	# she wakes as the hero walks up; the poster comes first, the box after it
	await _fight(func() -> bool: return _boss.poster_t > 0.0, 120, 0.0)
	await _frames(20)
	var bp: BossPoster = null
	for c in _boss.get_children():
		if c is BossPoster:
			bp = c
	_ok(bp != null and bp.tex != null and _boss.poster_t > 0.0 and _boss.attack_log.is_empty(), "poster of %s up, she waits (%.1f s left)" % [id, _boss.poster_t])
	await _shot("boss-%s-poster.png" % id)
	var pid := bp.get_instance_id() if bp else 0
	await _fight(func() -> bool: return _boss.poster_t <= 0.0 and not is_instance_id_valid(pid), 400, 0.0)
	_ok(not is_instance_id_valid(pid), "poster of %s gone" % id)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss="):
			boss_id = a.trim_prefix("--boss=")
	if "--navi-stage" in OS.get_cmdline_user_args():
		# Навья стадия check (navi_boss_check_driver.gd) instead of the old fight
		var nd: Node = (load("res://tests/integration/enemies/navi_boss_check_driver.gd") as GDScript).new()
		nd.set("out_dir", out_dir)
		_w.add_child(nd)
		queue_free()
		return
	if not is_known_id(boss_id):
		_ok(false, "unknown boss id '%s': no scripted fight" % boss_id)
		_finish()
		return
	if boss_id == "yaga":
		# Yaga's three modes have their own live check (boss_fight_check_driver.gd,
		# the `fight-yaga` log); the generic path below is Kikimora's script only.
		var fd: Node = (load("res://tests/integration/enemies/boss_fight_check_driver.gd") as GDScript).new()
		fd.set("out_dir", out_dir)
		fd.set("boss_id", "yaga")
		_w.add_child(fd)
		queue_free()
		return
	if boss_id == "likho":
		await _run_likho(boss_id)
		return
	if boss_id == "morena":
		await _run_morena(boss_id)
		return
	if boss_id == "gorynych" or boss_id == "koschei":  # own scripts since the three-phase fights
		await _run_phases(boss_id)
		return
	var lw := Tune.f("lair_room_w")
	var layout := { "w": lw, "plats": LairBoss.arena_plats(), "packs": [], "portal": false, "lair": true }
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_w.start_room(layout, rng)
	await _frames(2)
	var p := _w.player
	p.scripted = true
	p.hp = 500.0
	_boss = LairBoss.make("kikimora")  # her own script (phases under, kudel)
	_boss.title = String(Tune.row("locations", "1").get("boss_name", "Кикимора Болотная"))
	_boss.poster_on = true  # БС-3
	_w.spawn_enemy(_boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, true, 12345)
	await _frames(3)
	# Balance pass 4: a first run's first boss carries the novice discount.
	var nb := ThreatBudget.novice_boss(int(Game.meta.runs), 1, ThreatBudget.config())
	_ok(_boss.asleep and is_equal_approx(_boss.max_hp, float(Tune.row("bosses", "kikimora").hp) * nb), "she sleeps, hp %d (novice x%.2f)" % [_boss.max_hp, nb])
	p.position = Vector2(_boss.position.x - 420.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _poster_check("kikimora")
	var intro := await _intro_text()
	var ok := intro != ""
	_ok(ok, "intro in the dialogue box: %s" % intro)
	await _shot("boss-kikimora-intro.png")
	# The pendulums' warning: her wind-up glow, then glowing columns over the hero.
	ok = await _fight(func() -> bool: return _boss.hazards.any(func(hz: Dictionary) -> bool: return hz.kind == "pend" and float(hz.t) > 0.5), 1800, 0.0)
	await _shot("boss-kikimora-attack.png")
	_ok(ok, "attack wind-up seen: %s" % [_boss.attack_log])
	ok = await _fight(func() -> bool: return _boss.minions.size() > 0, 1800)
	_ok(ok, "summon at 65%%: %d minions (hp %d)" % [_boss.minions.size(), _boss.hp])
	ok = await _fight(func() -> bool: return _boss.phase >= 2, 1800)
	_ok(ok and _boss.st == "roar", "rage below 50%%: phase %d, line «%s»" % [_boss.phase, _boss.line])
	var marks := 0
	ok = await _fight(func() -> bool: return _boss.water >= float(Tune.row("bosses", "kikimora").water_h) - 0.5, 400, 0.0)
	_ok(ok, "water rose to %d px" % _boss.water)
	p.position.x = _boss.position.x - 300.0
	await _frames(2)
	await _shot("boss-kikimora-phase2.png")
	# Her drawn phase-2 sheet (w4 art): surfacing from the bog. Picture only,
	# no verdict; no blows, so she stays in phase 2 while she hunts.
	if await _fight(func() -> bool: return _boss.dead or _boss.st == "surface", 1200, 0.0) and not _boss.dead:
		await _frames(4)
		await _shot("boss-kikimora-surface.png")
	# Let her show the phase-2 pattern (the wave) before finishing her.
	ok = await _fight(func() -> bool: return _distinct(_boss.attack_log) >= 4, 2400, 0.0)
	_ok(ok, "4 different attacks: %s" % [_boss.attack_log])
	ok = await _fight(func() -> bool: return _boss.summons_done >= 2, 1800)
	_ok(ok, "second summon at 30%%: summons %d" % _boss.summons_done)
	for m in _boss.minions:
		if is_instance_valid(m) and not m.dead:
			marks += 1
	# Her drawn sheet of phase 3 (w4 art): hanging from the ceiling thread.
	# Reach phase 3 with blows, then wait without them so she lives to hang.
	await _fight(func() -> bool: return _boss.dead or _boss.phase >= 3, 2400)
	await _fight(func() -> bool: return _boss.dead or _boss.st == "hang", 1200, 0.0)
	if is_instance_valid(_boss) and not _boss.dead and _boss.st == "hang":
		await _frames(20)
		await _shot("boss-kikimora-hang.png")
	ok = await _fight(func() -> bool: return _boss.dead, 3000, BLOW * 2.0)
	_ok(ok, "she dies")
	await _frames(30)
	await _shot("boss-kikimora-dead.png")
	# She kneels for her finisher (BossFinisher): the kneel line shows, and the
	# scene clears line_t when it starts (boss_finisher.gd), its defeat line ends it.
	var dl := _boss.finisher.defeat_line if _boss.finisher else _boss.line
	_ok(dl != "" and _boss.line != "" and (_boss.line_t > 0.0 or _boss.finisher != null), "death line: %s (kneel line: %s)" % [dl, _boss.line])
	var left := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e as Enemy).dead:
			left += 1
	_ok(left == 0 and _boss.hazards.is_empty() and _boss.water == 0.0, "minions (%d alive before) and hazards vanished: %d enemies left" % [marks, left])
	_finish()

func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("boss-check-log.txt" if boss_id == "kikimora" else "boss-check-%s-log.txt" % boss_id), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

func _distinct(a: Array) -> int:
	var seen := {}
	for x: Variant in a:
		seen[x] = true
	return seen.size()

## Лихо Одноглазое (enemies-and-elites §3.10): tier 2 (forest look), intro line,
## the gaze beam and the woe zones seen, summons, rage below 50% and the
## «уходит в Навь» phase (the ward at light_min while the eye glows), 4 different attacks,
## death line and cleanup. Saves boss-likho-intro/-phase2/-dead.png.
func _run_likho(id: String = "likho") -> void:
	_w.tier = 2
	await _forest_rooms()
	var row := Tune.row("bosses", id)
	var lw := Tune.f("lair_room_w")
	var layout := { "w": lw, "plats": LairBoss.arena_plats(id), "packs": [], "portal": false, "lair": true }
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_w.start_room(layout, rng)
	await _frames(2)
	var p := _w.player
	p.scripted = true
	p.hp = 500.0
	_boss = LairBoss.make(id)
	_boss.title = String(Tune.row("locations", "2" if id == "likho" else "4").get("boss_name", "Лихо Одноглазое"))
	_boss.poster_on = true  # БС-3
	_w.spawn_enemy(_boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, true, 4242)
	await _frames(3)
	var lk := _boss as LikhoBoss
	_ok(lk != null and _boss.asleep and _boss.max_hp >= float(row.hp), "Лихо sleeps, hp %d, class %s" % [_boss.max_hp, _boss.get_script().resource_path.get_file()])
	p.position = Vector2(_boss.position.x - 420.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _poster_check(id)
	var intro := await _intro_text()
	var ok := intro != ""
	_ok(ok and (intro == String(row.lines.intro_first) or id != "likho" and intro != ""), "intro in the dialogue box: %s" % intro)
	await _shot("boss-%s-intro.png" % id)
	# The gaze is a phase-2 move when its phase-1 weight is 0 (bosses.json
	# weights, boss-fights.md §3.2): then it is checked after the rage.
	var gaze_p1 := float((row.weights as Array)[0][1]) > 0.0
	if gaze_p1:
		ok = await _fight(func() -> bool: return _boss.st == "gaze", 2400, 0.0)
		_ok(ok, "gaze beam tracks: %s" % [_boss.attack_log])
		await _frames(25)
		await _shot("boss-%s-gaze.png" % id)
	ok = await _fight(func() -> bool: return _boss.hazards.any(func(hz: Dictionary) -> bool: return hz.kind == "woe"), 3600, 0.0)
	_ok(ok, "woe zones: %d" % _boss.hazards.size())
	ok = await _fight(func() -> bool: return _boss.minions.size() > 0, 1800)
	_ok(ok, "summon at 65%%: %d minions (hp %d)" % [_boss.minions.size(), _boss.hp])
	ok = await _fight(func() -> bool: return _boss.phase >= 2, 1800)
	_ok(ok and _boss.st == "roar", "rage below 50%%: phase %d, line «%s»" % [_boss.phase, _boss.line])
	if not gaze_p1:
		ok = await _fight(func() -> bool: return _boss.st == "gaze", 3000, 0.0)
		_ok(ok, "gaze beam tracks in phase 2: %s" % [_boss.attack_log])
		await _frames(25)
		await _shot("boss-%s-gaze.png" % id)
	ok = await _fight(func() -> bool: return lk.dark_state == "dark" and lk.dark_left < float(row.dark_time) - float(row.dark_fade) - 0.1, 900, 0.0)
	await _frames(2)
	var lmin := AmuletRules.light_min(Tune.data)
	_ok(ok and absf(_w.ward.light_r - lmin) < 1.0, "Лихо уходит в Навь: ward %d (light_min %d)" % [_w.ward.light_r, lmin])
	p.position.x = _boss.position.x - 320.0
	ok = await _fight(func() -> bool: return lk.dark_state == "dark" and (_boss.is_winding() or not _boss.hazards.is_empty()), 600, 0.0)
	await _shot("boss-%s-phase2.png" % id)
	ok = await _fight(func() -> bool: return _distinct(_boss.attack_log) >= 4, 3000, 0.0)
	_ok(ok, "4 different attacks: %s" % [_boss.attack_log])
	ok = await _fight(func() -> bool: return _boss.summons_done >= 2, 1800)
	_ok(ok, "second summon at 30%%: summons %d" % _boss.summons_done)
	# The blind Лихо's drawn sheets (w4 art). Picture only, no verdict.
	if await _fight(func() -> bool: return lk.blind and _boss.st in ["charge", "stun", "smash"], 2400):
		await _shot("boss-%s-blind.png" % id)
	ok = await _fight(func() -> bool: return _boss.dead, 3000, BLOW * 2.0)
	_ok(ok, "Лихо dies")
	await _frames(30)
	await _shot("boss-%s-dead.png" % id)
	# The boss kneels for its finisher (BossFinisher): it says the kneel line now and
	# the finisher shows the defeat line at the end of the scene.
	var dl := _boss.finisher.defeat_line if _boss.finisher else _boss.line
	_ok((dl == String(row.lines.death_first) or id != "likho" and id != "morena" and dl != "") and _boss.line != "" and (_boss.line_t > 0.0 or _boss.finisher != null), "death line: %s (kneel line: %s)" % [dl, _boss.line])
	var left := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e as Enemy).dead:
			left += 1
	_ok(left == 0 and _boss.hazards.is_empty() and lk.light_cap() == 0.0, "minions and hazards vanished, light back: %d enemies left" % left)
	_finish()

## A forest chunk room of tier 2 (room-generation §3.3, library chunks_forest.json)
## and its roster awake: forest-room.png, then forest-enemies.png with Аука and
## Лешачонок mid-telegraph.
func _forest_rooms() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var t := Tune.data
	var layout := RoomGen.generate(rng, 3, 2, t, true, { "loc": "forest" })
	layout["portal"] = false
	var forest_ids := (layout.chunks as Array).all(func(c: Dictionary) -> bool: return String(c.id).begins_with("forest_"))
	_w.start_room(layout, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = true
	p.hp = 500.0
	var kinds := {}
	for e in get_tree().get_nodes_in_group("enemies"):
		kinds[(e as Enemy).kind_id] = true
	_ok(forest_ids and not kinds.has("crawler"), "forest room: chunks %s, kinds %s" % [(layout.chunks as Array).map(func(c: Dictionary) -> String: return c.id), kinds.keys()])
	# Show the vertical part: put the hero on the first shaft.
	for c: Dictionary in layout.chunks:
		if c.kind == "shaft":
			p.position = Vector2(float(c.x) + 300.0, Tune.f("ground_y"))
			break
	_w.cam.reset_smoothing()
	await _frames(20)
	await _shot("forest-room.png")
	# Awake ringer + rootling next to the hero, caught in their wind-ups.
	for e in get_tree().get_nodes_in_group("enemies"):
		(e as Enemy).remove_from_group("enemies")
		e.queue_free()
	await _frames(1)
	p.position = Vector2(900.0, Tune.f("ground_y"))
	var r := Ringer.new()
	_w.spawn_enemy(r, Vector2(1250.0, Tune.f("ground_y")), -1, false, 5)
	var l := Rootling.new()
	_w.spawn_enemy(l, Vector2(560.0, Tune.f("ground_y")), -1, false, 6)
	var s := Sentry.new()
	_w.spawn_enemy(s, Vector2(1500.0, Tune.f("ground_y")), -1, false, 7)
	await _frames(2)
	r.cd = 0.0
	l.cd = 0.0
	var seen := {}
	for i in 240:
		p.hp = 500.0
		p.position.x = 900.0
		seen[r.st] = true
		seen[l.st] = true
		if r.st == "call" and l.st == "rise_w":
			break
		if l.st == "walk" and l.cd <= 0.0 and absf(l.position.x - p.position.x) > 200.0 and r.st == "call":
			pass
		await get_tree().physics_frame
	_w.cam.reset_smoothing()
	await _frames(1)
	await _shot("forest-enemies.png")
	_ok(seen.has("call") and (seen.has("under") or seen.has("rise_w")), "forest enemies telegraph: %s" % [seen.keys()])
	for e in get_tree().get_nodes_in_group("enemies"):
		(e as Enemy).remove_from_group("enemies")
		e.queue_free()

## Морена (enemies-and-elites §3.11): tier 3 (frost look), intro line with
## Ждан's name, breath cone, ceiling spears, summons, rage below 50% and the
## ice double, 4+ different attacks, a dive into a pillar (stuck longer, ×1.5
## damage), death line and cleanup. Saves boss-morena-intro/-phase2/-dead.png.
func _run_morena(id: String = "morena") -> void:
	_w.tier = 3
	await _frost_rooms()
	var row := Tune.row("bosses", id)
	var lw := Tune.f("lair_room_w")
	var layout := { "w": lw, "plats": LairBoss.arena_plats(id), "packs": [], "portal": false, "lair": true }
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_w.start_room(layout, rng)
	await _frames(2)
	var p := _w.player
	p.scripted = true
	p.hp = 500.0
	_boss = LairBoss.make(id)
	_boss.title = String(Tune.row("locations", "3" if id == "morena" else "5").get("boss_name", "Морена"))
	_boss.poster_on = true  # БС-3
	_w.spawn_enemy(_boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, true, 4343)
	await _frames(3)
	var mb := _boss as MorenaBoss
	_ok(mb != null and _boss.asleep and _boss.max_hp >= float(row.hp), "Морена sleeps, hp %d, class %s" % [_boss.max_hp, _boss.get_script().resource_path.get_file()])
	p.position = Vector2(_boss.position.x - 420.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _poster_check(id)
	var intro := await _intro_text()
	var ok := intro != ""
	_ok(ok and (intro == String(row.lines.intro_first) and intro.contains("Ждан") or id != "morena" and intro != ""), "intro in the dialogue box: %s" % intro)
	await _shot("boss-%s-intro.png" % id)
	ok = await _fight(func() -> bool: return _boss.st == "breath", 2400, 0.0)
	_ok(ok, "frost breath: %s" % [_boss.attack_log])
	ok = await _fight(func() -> bool: return _boss.hazards.any(func(hz: Dictionary) -> bool: return hz.kind == "spear"), 2400, 0.0)
	_ok(ok, "ceiling spears: %d" % _boss.hazards.size())
	ok = await _fight(func() -> bool: return _boss.minions.size() > 0, 1800)
	_ok(ok, "summon at 65%%: %d minions (hp %d)" % [_boss.minions.size(), _boss.hp])
	# The pillar fight (§3.11): a pillar under the dive breaks, she is stuck longer.
	# Phase 1: the three-phase fight has no dive in phase 2 (morena weights).
	ok = await _fight(func() -> bool: return _boss.st == "dive", 3000, 0.0)
	if ok and mb.pillar_near(mb.pillars, mb.dive_x, float(row.pillar_hit_r)) < 0:
		if mb.pillars.size() >= int(row.pillar_max):
			mb.pillars.pop_front()
		mb.pillars.append(mb.dive_x)
	ok = ok and await _fight(func() -> bool: return _boss.st == "stuck", 300, 0.0)
	_ok(ok and mb.pillar_breaks >= 1 and absf(_boss.t - float(row.dive_stuck_pillar)) < 0.2 and mb.stuck_k > 1.0, "dive into a pillar: breaks %d, stuck %.2f s, ×%.1f damage" % [mb.pillar_breaks, _boss.t, mb.stuck_k])
	ok = await _fight(func() -> bool: return _boss.phase >= 2, 1800)
	_ok(ok and _boss.st == "roar", "rage below 50%%: phase %d, line «%s»" % [_boss.phase, _boss.line])
	p.position.x = _boss.position.x - 300.0
	ok = await _fight(func() -> bool: return _boss.hazards.any(func(hz: Dictionary) -> bool: return hz.kind == "clone" and float(hz.t) > 0.5), 3000, 0.0)
	_ok(ok, "ice double in phase 2: %s" % [_boss.attack_log])
	_w.cam.reset_smoothing()
	await _shot("boss-%s-phase2.png" % id)
	ok = await _fight(func() -> bool: return _distinct(_boss.attack_log) >= 5, 3000, 0.0)
	_ok(ok, "5 different attacks: %s" % [_boss.attack_log])
	ok = await _fight(func() -> bool: return _boss.summons_done >= 2, 1800)
	_ok(ok, "second summon at 30%%: summons %d" % _boss.summons_done)
	ok = await _fight(func() -> bool: return _boss.dead, 3000, BLOW * 2.0)
	_ok(ok, "Морена dies")
	await _frames(30)
	await _shot("boss-%s-dead.png" % id)
	# The boss kneels for its finisher (BossFinisher): it says the kneel line now and
	# the finisher shows the defeat line at the end of the scene.
	var dl := _boss.finisher.defeat_line if _boss.finisher else _boss.line
	_ok((dl == String(row.lines.death_first) or id != "likho" and id != "morena" and dl != "") and _boss.line != "" and (_boss.line_t > 0.0 or _boss.finisher != null), "death line: %s (kneel line: %s)" % [dl, _boss.line])
	var left := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e as Enemy).dead:
			left += 1
	_ok(left == 0 and _boss.hazards.is_empty() and mb.pillars.is_empty(), "minions, hazards and pillars vanished: %d enemies left" % left)
	_finish()

## A frost chunk room of tier 3 (library chunks_frost.json) and its roster:
## frost-room.png, then frost-enemies.png with a wolf crouching and a cold
## spirit marking the floor.
func _frost_rooms() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 78
	var layout := RoomGen.generate(rng, 3, 3, Tune.data, true, { "loc": "frost" })
	layout["portal"] = false
	var ids := (layout.chunks as Array).all(func(c: Dictionary) -> bool: return String(c.id).begins_with("frost_"))
	_w.start_room(layout, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = true
	p.hp = 500.0
	var kinds := {}
	for e in get_tree().get_nodes_in_group("enemies"):
		kinds[(e as Enemy).kind_id] = true
	_ok(ids and not kinds.has("bat") and not kinds.has("ringer"), "frost room: chunks %s, kinds %s" % [(layout.chunks as Array).map(func(c: Dictionary) -> String: return c.id), kinds.keys()])
	for c: Dictionary in layout.chunks:
		if c.kind == "arena":
			p.position = Vector2(float(c.x) + 300.0, Tune.f("ground_y"))
			break
	_w.cam.reset_smoothing()
	await _frames(20)
	await _shot("frost-room.png")
	for e in get_tree().get_nodes_in_group("enemies"):
		(e as Enemy).remove_from_group("enemies")
		e.queue_free()
	await _frames(1)
	p.position = Vector2(900.0, Tune.f("ground_y"))
	var wf := Wolf.new()
	_w.spawn_enemy(wf, Vector2(1180.0, Tune.f("ground_y")), -1, false, 5)
	var j := ColdSpirit.new()
	_w.spawn_enemy(j, Vector2(700.0, Tune.f("ground_y") - 240.0), -1, false, 6)
	await _frames(2)
	wf.cd = 0.0
	j.cd = 0.0
	var seen := {}
	for i in 240:
		p.hp = 500.0
		p.position.x = 900.0
		seen[wf.st] = true
		seen[j.st] = true
		if wf.st == "crouch" and j.st == "chill_w" and j.t < 0.4:
			break
		await get_tree().physics_frame
	_w.cam.reset_smoothing()
	await _frames(1)
	await _shot("frost-enemies.png")
	_ok(seen.has("crouch") and seen.has("chill_w"), "frost enemies telegraph: %s" % [seen.keys()])
	for e in get_tree().get_nodes_in_group("enemies"):
		(e as Enemy).remove_from_group("enemies")
		e.queue_free()

## Горыныч and Кощей (own three-phase scripts, boss-fights.md §3.4-3.5; their
## moves are checked by --boss-fight): the lair on the boss's tier, intro line
## and the lubok poster (БС-3), attacks with wind-ups, every phase entered below
## its own hp mark with the roar telegraph and the arena shift (БС-2), death into
## the finisher's kneel and the cleanup. gate_off lets the scripted blows past
## the heads-down / needle gates. Saves boss-<id>-intro/-poster/-p2/-p3/-dead.png.
func _run_phases(id: String) -> void:
	_w.tier = 4 if id == "gorynych" else 5
	var row := Tune.row("bosses", id)
	var lw := LairBoss.arena_w(id)
	var layout := { "w": lw, "plats": LairBoss.arena_plats(id), "packs": [], "portal": false, "lair": true }
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_w.start_room(layout, rng)
	await _frames(2)
	var p := _w.player
	p.scripted = true
	p.hp = 500.0
	_boss = LairBoss.make(id)
	_boss.title = String(row.get("name", id))
	_boss.poster_on = true
	_boss.gate_off = true
	_w.spawn_enemy(_boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, true, 4545)
	await _frames(3)
	_ok(_boss.asleep and _boss.max_hp >= float(row.hp) and _boss.arena != null, "%s sleeps, hp %d, arena %s" % [id, _boss.max_hp, _boss.arena != null])
	p.position = Vector2(_boss.position.x - 420.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _poster_check(id)
	var intro := await _intro_text()
	var ok := intro != ""
	_ok(ok, "intro in the dialogue box: %s" % intro)
	await _shot("boss-%s-intro.png" % id)
	ok = await _fight(func() -> bool: return _distinct(_boss.attack_log) >= 2, 2400, 0.0)
	_ok(ok, "attacks in phase 1: %s" % [_boss.attack_log])
	var marks := BossArena.marks_of(row.phases)
	for ph: int in [2, 3]:
		# boss pace 2026-12-02: Кощей's hp x1.4 (design/balance/boss-pace-2026-12-02.md)
		ok = await _fight(func() -> bool: return _boss.phase >= ph, 4500)
		var hp_k := _boss.hp / maxf(_boss.max_hp, 1.0)
		_ok(ok and _boss.st == "roar" and _boss.arena.phase == ph and hp_k < float(marks[ph - 2]), "phase %d below %.2f (hp %.2f), roar, arena %d" % [ph, float(marks[ph - 2]), hp_k, _boss.arena.phase])
		await _frames(70)
		await _shot("boss-%s-p%d.png" % [id, ph])
	if id == "koschei":
		# Visual audit 2026-12-02: the painted bone walls closed in (phase 3).
		ok = await _fight(func() -> bool: return _boss.wall_st == "hold", 3000)
		_ok(ok and _boss.wall_l > 0.0, "the bone walls close in (l %.0f r %.0f)" % [_boss.wall_l, _boss.wall_r])
		await _shot("boss-koschei-walls.png")
	ok = await _fight(func() -> bool: return _boss.dead, 3000, BLOW * 2.0)
	_ok(ok, "%s dies" % id)
	await _frames(30)
	await _shot("boss-%s-dead.png" % id)
	_ok(_boss.line != "" and _boss.finisher != null, "kneels for the finisher: %s" % _boss.line)
	var left := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e as Enemy).dead:
			left += 1
	_ok(left == 0 and _boss.hazards.is_empty(), "minions and hazards vanished: %d enemies left" % left)
	_finish()
