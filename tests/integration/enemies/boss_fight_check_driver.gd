## Live check of one boss fight's three phases (design/gdd/boss-fights.md §8):
## builds the boss's lair (its own width and platforms), wakes the boss, and a
## scripted hero (kept alive) walks to whatever the boss lets him hit
## (hurt_rect) and strikes. Logs the attacks of every phase, checks that the
## phases use different attacks, and saves screenshots of each phase: a
## telegraph ("warn"), an attack, an opening ("open") as the boss's
## check_moment() reports them, then the death.
## Started by world.gd with `-- --boss-fight=<dir> --boss=<id>`.
## Writes <dir>/fight-<id>-log.txt and fight-<id>-p<phase>-<moment>.png.
extends Node

const BLOW: float = 30.0
const BLOW_GAP: int = 24
## Frames allowed per phase before the check gives up on it.
const PHASE_FRAMES: int = 60 * 75
## Frames the hero holds his blows in a phase that has not attacked twice yet.
const PHASE_HOLD: int = 60 * 12

var out_dir: String = "user://boss_fight"
var boss_id: String = "gorynych"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []
var _boss: LairBoss
var _shots: Dictionary = {}
var _phase_attacks: Dictionary = {}
var _hits_taken: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[boss-fight] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _tier_of(id: String) -> int:
	var locs := Tune.table("locations")
	for k: String in locs.keys():
		if locs[k] is Dictionary and String((locs[k] as Dictionary).get("boss", "")) == id:
			return int(k)
	return int(Tune.row("bosses", id).get("tier", 2))

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss="):
			boss_id = a.trim_prefix("--boss=")
	_w.tier = _tier_of(boss_id)
	var lw := LairBoss.arena_w(boss_id)
	var layout := { "w": lw, "plats": LairBoss.arena_plats(boss_id), "packs": [], "portal": false, "lair": true }
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_w.start_room(layout, rng)
	await get_tree().physics_frame
	var p := _w.player
	p.scripted = true
	p.hp = 400.0
	_boss = LairBoss.make(boss_id)
	_boss.title = String(Tune.row("bosses", boss_id).get("name", boss_id))
	_boss.poster_on = true  # БС-3: the lubok poster on the wake
	_w.spawn_enemy(_boss, Vector2(lw * 0.6, Tune.f("ground_y")), 0, true, 4242)
	p.position = Vector2(lw * 0.25, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await get_tree().physics_frame
	# БС-3: wake her and catch the poster at full opacity, then let it go.
	p.position.x = _boss.position.x - 360.0
	for i in 45:
		await get_tree().physics_frame
	await _shot("fight-%s-poster.png" % boss_id)
	var waited := 0
	while _boss.poster_t > 0.0 and waited < 300:
		waited += 1
		await get_tree().physics_frame
	_ok(_boss.poster_t <= 0.0 and waited < 300, "poster of %s shown and gone (%d frames)" % [boss_id, 45 + waited])
	p.position.x = lw * 0.25
	_ok(_boss.get_script().resource_path.get_file() != "lair_boss.gd" or boss_id == "kikimora", "%s runs %s, hp %d" % [boss_id, _boss.get_script().resource_path.get_file(), _boss.max_hp])
	await _shot("fight-%s-start.png" % boss_id)
	var frames := 0
	var open_only := boss_id == "gorynych"
	var cur := 1
	var hp0 := p.hp
	var phase_frames := 0
	var cur_seen := 1
	var arena_at := 40
	while is_instance_valid(_boss) and not _boss.dead and frames < PHASE_FRAMES * 3:
		frames += 1
		p.hp = maxf(p.hp, 300.0)
		if _boss.phase != cur:
			_note("phase %d attacks: %s" % [cur, _phase_attacks.get(cur, [])])
			cur = _boss.phase
			_note("-> phase %d at hp %d (line «%s»)" % [cur, _boss.hp, _boss.line])
			await get_tree().physics_frame
			await _shot("fight-%s-p%d-roar.png" % [boss_id, cur])
			arena_at = frames + 80
		# БС-2: the phase arena once it settled (the banner still up).
		if frames == arena_at:
			await _shot("fight-%s-p%d-arena.png" % [boss_id, cur])
		var log: Array = _phase_attacks.get_or_add(cur, [])
		if _boss.attack_log.size() > 0 and (log.is_empty() or _boss.attack_log.size() > int(_phase_attacks.get("n_%d" % cur, 0))):
			for i in range(int(_phase_attacks.get("n_seen", 0)), _boss.attack_log.size()):
				log.append(_boss.attack_log[i])
			_phase_attacks["n_seen"] = _boss.attack_log.size()
			_phase_attacks["n_%d" % cur] = _boss.attack_log.size()
		var m := String(_boss.call("check_moment")) if _boss.has_method("check_moment") else ""
		var key := "p%d-%s" % [cur, m]
		if m != "" and not _shots.has(key):
			_shots[key] = true
			await _shot("fight-%s-%s.png" % [boss_id, key])
		# walk to what can be hit, strike when it is in reach
		var r: Rect2 = _boss.call("goal_rect") if _boss.has_method("goal_rect") else _boss.hurt_rect()
		var reach := Rect2(p.position.x - 140.0, p.position.y - 160.0, 280.0, 200.0)
		var tx := r.get_center().x if r.position.x > -50000.0 else _boss.position.x
		var dx := tx - p.position.x
		# hold back until the phase has shown two attacks (or a while passed), so
		# every phase is seen at work before it is beaten
		phase_frames = 0 if _boss.phase != cur_seen else phase_frames + 1
		cur_seen = _boss.phase
		var may_hit := log.size() >= 2 or phase_frames > PHASE_HOLD
		p.fake = { &"move_right": dx > 90.0, &"move_left": dx < -90.0, &"strike": may_hit and frames % 20 == 0 }
		if may_hit and frames % BLOW_GAP == 0 and reach.intersects(r) and (open_only or frames % (BLOW_GAP * 3) == 0):
			var h := Hit.make(Hit.Kind.STRIKE, maxf(BLOW, _boss.max_hp / 60.0) if open_only else _boss.max_hp / 60.0, p.position.x, 0.0)
			h.source = p
			_boss.hurt(h)
		await get_tree().physics_frame
	p.fake = {}
	_note("phase %d attacks: %s" % [cur, _phase_attacks.get(cur, [])])
	_ok(is_instance_valid(_boss) and _boss.dead, "%s beaten in %d frames, all 3 phases (reached %d)" % [boss_id, frames, cur])
	_ok(cur >= 3, "three phases reached")
	# the phases must differ: each phase has an attack the previous one did not
	for ph in [2, 3]:
		var a: Array = _phase_attacks.get(ph, [])
		var b: Array = _phase_attacks.get(ph - 1, [])
		var fresh := a.filter(func(x: Variant) -> bool: return not b.has(x))
		_ok(not fresh.is_empty(), "phase %d brings new attacks %s (phase %d had %s)" % [ph, _uniq(fresh), ph - 1, _uniq(b)])
	await get_tree().create_timer(1.0).timeout
	await _shot("fight-%s-dead.png" % boss_id)
	_note("hero hp lost (kept topped up): %d" % roundi(hp0 - p.hp))
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("fight-%s-log.txt" % boss_id), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

func _uniq(a: Array) -> Array:
	var out: Array = []
	for x: Variant in a:
		if not out.has(x):
			out.append(x)
	return out
