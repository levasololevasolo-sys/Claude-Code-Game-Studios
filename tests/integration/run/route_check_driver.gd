## Route choice check (TZ GD-01 + LD-4, src/run/run_route.gd): two real runs on
## a save where the choice is open (runs = route_from_runs, Кикимора beaten).
## Each run: the haven after Л1 shows two next_loc doors (Тёмный бор, Царство
## Морены) with boss, resource and enemy icons; run A takes Морена, run B the
## Бор. Every tier 2..4 is entered for real (graph level, then its lair): the
## level's lib and the packs come from the chosen location (no kind of the other
## swap location), the lair boss is that location's (hp off its home tier scaled
## by boss_route_k), the mini-boss is the one of its land, the haven after Л2
## shows one door to the other location, and both orders reach tier 4 (bridge).
## Saves <out_dir>/route-haven-two-doors.png, route-a-tier2.png, route-b-tier2.png
## and route-check-log.txt. Started by world.gd with `-- --route-check=<dir>`;
## run it with `--fresh --save=user://route_save.json`.
extends Node

var out_dir: String = "user://route_check"
var _w: World
var _d: RunDirector
var _log: PackedStringArray = []
var _fail: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	var game: Node = get_node("/root/Game")
	game.meta.runs = int(Tune.f("route_from_runs"))
	game.meta.bosses["kikimora"] = maxi(int(Tune.f("route_min_bosses")), 1)
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[route-check] ", s)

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
		if _w.player:
			_w.player.inv = 99.0
		await get_tree().physics_frame
	return cond.call()

func _frames(n: int) -> void:
	for i in n:
		if _w.player:
			_w.player.inv = 99.0
		await get_tree().physics_frame

func _finish() -> void:
	_note("DONE: %d failed checks" % _fail)
	var f := FileAccess.open(out_dir.path_join("route-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fail > 0 else 0)

func _close_screens() -> void:
	for i in 6:
		if _d.screen == null:
			return
		if _d.screen is RuneOfferScreen:
			(_d.screen as RuneOfferScreen).take(0)
		elif _d.screen.has_method("take"):
			_d.screen.call("take", 0)
		else:
			_d.screen.queue_free()
			_d.screen = null
		await _frames(3)

func _run() -> void:
	_d = _w.director
	_d.noted.connect(func(s: String) -> void: _log.append("  " + s))
	var ok := await _wait(func() -> bool: return _d.screen != null)
	await _close_screens()
	ok = await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null)
	_check(ok and _d.run.tier == 1, "run A starts in the Swamp level")
	await _play_order("3", "a")
	# run B: a fresh run on the same save
	_d.new_run(4242)
	await _frames(3)
	await _close_screens()
	ok = await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null)
	_check(ok and _d.run.tier == 1 and _d.run.route.is_empty(), "run B starts linear in the Swamp (route %s)" % [_d.run.route])
	await _play_order("2", "b")
	_finish()

## Plays one order: at the haven of tier 1 picks location `first` ("2" / "3").
func _play_order(first: String, tag: String) -> void:
	var other := "2" if first == "3" else "3"
	var locs := Tune.table("locations")
	await _to_haven()
	var nxt: Array[Door] = []
	for d in _d.doors:
		if String(d.info.get("type", "")) == "next_loc":
			nxt.append(d)
	_check(nxt.size() == 2, "[%s] haven after Л1: two next_loc doors (%s)" % [tag, ", ".join(PackedStringArray(nxt.map(func(d: Door) -> String: return d.label())))])
	var pick: Door = null
	for d in nxt:
		var k := String(d.info.get("loc", ""))
		var row: Dictionary = locs.get(k, {})
		var lines: Array = d.info.get("lines", [])
		_check(d.label() == "Дальше: " + String(row.get("name", "?")) and lines.size() == 2 and String(lines[1]).ends_with(String(row.res_name))
			and (d.info.get("icons", []) as Array).size() == int(Tune.f("route_door_icons")),
			"[%s] door %s: «%s» %s icons %s" % [tag, k, d.label(), lines, d.info.get("icons")])
		if k == first:
			pick = d
	if tag == "a":
		_w.player.position = Vector2(nxt[0].position.x - 140.0, Tune.f("ground_y"))
		_w.player.velocity = Vector2.ZERO
		_w.cam.reset_smoothing()
		await _frames(20)
		await _shot("route-haven-two-doors.png")
	if pick == null:
		_check(false, "[%s] no door to location %s" % [tag, first])
		return
	_d.enter_door(_d.doors.find(pick))
	var want := ["1", first, other, "4", "5"]
	_check(_d.run.route == want and _d.run.tier == 2, "[%s] route after the choice %s (tier %d)" % [tag, _d.run.route, _d.run.tier])
	_check(RunState.from_dict(JSON.parse_string(JSON.stringify(_d.run.to_dict()))).route == want, "[%s] the route survives the save round trip" % tag)
	await _check_tier(first, other, tag)
	await _to_haven()
	var one := _d.doors.filter(func(d: Door) -> bool: return String(d.info.get("type", "")) == "next_loc")
	_check(one.size() == 1 and String(one[0].info.get("loc", "")) == other, "[%s] haven after Л2: one door to %s (%s)" % [tag, other, (one[0] as Door).label() if not one.is_empty() else "-"])
	if one.is_empty():
		return
	_d.enter_door(_d.doors.find(one[0]))
	await _check_tier(other, first, tag)
	await _to_haven()
	var last := _d.doors.filter(func(d: Door) -> bool: return String(d.info.get("type", "")) == "next_loc")
	_check(last.size() == 1 and String(last[0].info.get("loc", "")) == "4", "[%s] haven after Л3: the bridge door" % tag)
	if last.is_empty():
		return
	_d.enter_door(_d.doors.find(last[0]))
	await _check_tier("4", "", tag)

## Jumps to the haven of the current tier (heals, saves, opens its doors).
func _to_haven() -> void:
	await _close_screens()
	_d.run.stage = "haven"
	_d.phase = "busy"
	_d.enter_room()
	await _wait(func() -> bool: return _d.phase == "doors", 300)
	await _frames(3)

## In the level of the current tier: content of location `k`, none of `other`.
func _check_tier(k: String, other: String, tag: String) -> void:
	var locs := Tune.table("locations")
	var row: Dictionary = locs.get(k, {})
	await _frames(3)
	await _close_screens()
	var ok := await _wait(func() -> bool: return _d.phase == "level" and _d.flow != null, 600)
	var t := _d.run.tier
	_check(ok and RunRoute.key(t) == k and String(_d.loc_row().get("land", "")) == String(row.land), "[%s] tier %d plays location %s «%s»" % [tag, t, k, row.get("name", "")])
	var ros := EnemyRoster.for_tier(t, locs, Tune.data)
	_check(ros.roster == row.roster, "[%s] tier %d roster = %s's %s" % [tag, t, k, row.roster])
	var bad: Array = []
	var seen := {}
	var foreign: Array = (locs.get(other, {}) as Dictionary).get("roster", []) if other != "" else []
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		seen[en.kind_id] = true
		if foreign.has(en.kind_id):
			bad.append(en.kind_id)
	_check(not seen.is_empty() and bad.is_empty(), "[%s] tier %d packs %s, none of location %s" % [tag, t, seen.keys(), other])
	if tag == "a" and t == 2:
		_w.cam.reset_smoothing()
		await _frames(10)
		await _shot("route-a-tier2.png")
	if tag == "b" and t == 2:
		await _frames(10)
		await _shot("route-b-tier2.png")
	var mb := MiniBoss.new()
	mb.tier = t
	mb._load_stats()
	var want_mb := MiniBossRules.id_for_land(Tune.table(MiniBossRules.TABLE), String(row.land))
	_check(want_mb != "" and mb.mb_id == want_mb, "[%s] tier %d mini-boss %s (land %s)" % [tag, t, mb.mb_id, row.land])
	mb.free()
	# the lair of this tier
	_d.run.stage = "lair"
	_d.phase = "busy"
	_d.enter_room()
	ok = await _wait(func() -> bool: return _lair_boss() != null, 300)
	var b := _lair_boss()
	var boss_id := String(_d.loc_row().get("boss", ""))
	_check(ok and b.boss_id == boss_id and boss_id in [String(row.boss), String((row.get("alt_boss", {}) as Dictionary).get("boss", ""))], "[%s] tier %d lair boss %s" % [tag, t, b.boss_id if b else "-"])
	if b:
		var brow: Dictionary = Tune.table("bosses").get(b.boss_id, {})
		var k_hp := RunRoute.boss_k(int(brow.get("home_tier", 0)), t, Tune.f("boss_route_k"))
		var want_base := float(brow.hp) * k_hp * Enemy.tier_mult(t, Tune.f("tier_hp"))
		_check(absf(b.hp_base - want_base) < 1.0, "[%s] tier %d %s hp_base %.0f = %d x %.2f (route) x tier_hp" % [tag, t, b.boss_id, b.hp_base, int(brow.hp), k_hp])
	await _frames(3)

func _lair_boss() -> LairBoss:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is LairBoss and not e is MiniBoss and not (e as Enemy).dead:
			return e
	return null
