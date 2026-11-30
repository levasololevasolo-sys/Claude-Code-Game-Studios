## Balance probe (balance pass 5, design/balance/balance-pass-5-2026-11-29.md):
## measures how much of a steady hero's damage each lair boss lets through — the
## `uptime` of bosses.json that the balance sim and boss_ttk_test use.
##
## Builds the boss's lair (as boss_fight_check_driver.gd), wakes the boss, and a
## scripted hero (hp kept topped up) walks every frame toward what the boss lets
## him hit (goal_rect() or hurt_rect()). Every GAP frames a probe blow of a fixed
## nominal size is due: it lands (Enemy.hurt) only when the hero's reach box meets
## that rect. The hero never dodges, so this is an upper bound for a player who
## always knows where the opening is.
##   reach  = share of due blows the hero was in reach for
##   accept = damage taken / nominal of the blows that were in reach
##   uptime = reach × accept / accept_ref, accept_ref from an ordinary enemy
##            (sentry, hp raised) probed the same way: the plain damage rules
## The nominal blow is max_hp × GAP / (60 × target_s × 0.4): a boss at uptime 0.4
## falls in about target_s s. Per phase too.
## Started by world.gd with `-- --uptime-probe=<dir> --boss=<id>`.
## Writes <dir>/uptime-<id>.json and uptime-<id>-log.txt.
extends Node

const GAP: int = 12
const TARGET_S: float = 90.0
const CAP_S: float = 420.0

var out_dir: String = "user://uptime_probe"
var boss_id: String = "kikimora"
## Pass 6: --probe-seed=N varies the lair and the boss AI (several seeds a boss).
var probe_seed: int = 0
## Pass 6: --probe-dodge: the hero rolls away DODGE_REACT frames after the boss
## starts a wind-up (a human's ~250 ms), so the uptime is measured with the
## dodging in it instead of a flat dodge factor.
var probe_dodge: bool = false
## Pass 6: --probe-dps-mult=K scales the probe blow (a weaker or stronger build):
## two runs give the part of the fight that does not shrink with damage.
var dps_mult: float = 1.0
const DODGE_REACT: int = 15
var _w: World
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[uptime] ", s)
	_lines.append(s)

## Location number whose lair holds `id` (Яга: her own tier row).
static func tier_of(id: String) -> int:
	var locs := Tune.table("locations")
	for k: String in locs.keys():
		if locs[k] is Dictionary and String((locs[k] as Dictionary).get("boss", "")) == id:
			return int(k)
	return int(Tune.row("bosses", id).get("tier", 2))

## Pure: {reach, accept, uptime} from the probe counts; accept_ref <= 0 = 1.
static func summarize(due: int, in_reach: int, nominal: float, dealt: float, accept_ref: float) -> Dictionary:
	var reach := float(in_reach) / float(maxi(due, 1))
	var accept := dealt / maxf(nominal, 0.0001)
	var ref := accept_ref if accept_ref > 0.0 else 1.0
	return { "reach": reach, "accept": accept, "uptime": reach * accept / ref }

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss="):
			boss_id = a.trim_prefix("--boss=")
		elif a.begins_with("--probe-dps-mult="):
			dps_mult = float(a.trim_prefix("--probe-dps-mult="))
		elif a == "--probe-dodge":
			probe_dodge = true
		elif a.begins_with("--probe-seed="):
			probe_seed = int(a.trim_prefix("--probe-seed="))
	Game.meta.runs = maxi(Game.meta.runs, 10)  # no novice discount in a probe
	var ref := await _probe_ref()
	_note("reference crawler accept %.3f" % ref)
	var res := await _probe_boss(ref)
	res["accept_ref"] = ref
	var f := FileAccess.open(out_dir.path_join("uptime-%s%s%s%s.json" % [boss_id, "-dodge" if probe_dodge else "", "" if is_equal_approx(dps_mult, 1.0) else "-m%.2f" % dps_mult, "" if probe_seed == 0 else "-s%d" % probe_seed]), FileAccess.WRITE)
	f.store_string(JSON.stringify(res, "  "))
	f.close()
	var lf := FileAccess.open(out_dir.path_join("uptime-%s%s%s%s-log.txt" % [boss_id, "-dodge" if probe_dodge else "", "" if is_equal_approx(dps_mult, 1.0) else "-m%.2f" % dps_mult, "" if probe_seed == 0 else "-s%d" % probe_seed]), FileAccess.WRITE)
	lf.store_string("\n".join(_lines) + "\n")
	lf.close()
	CheckExit.quit(self, 0 if bool(res.get("dead", false)) else 1)

## The plain-rules acceptance: an awake crawler with a huge hp, probed 20 s.
func _probe_ref() -> float:
	_w.tier = 1
	var layout := { "w": 1800, "plats": [], "packs": [], "portal": false }
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_w.start_room(layout, rng)
	await get_tree().physics_frame
	var p := _w.player
	p.scripted = true
	var e := EnemyRoster.make("crawler")
	_w.spawn_enemy(e, Vector2(1000, Tune.f("ground_y")), 0, false, 99)
	e.max_hp = 1.0e7
	e.hp = 1.0e7
	p.position = Vector2(700, Tune.f("ground_y"))
	var nominal := 0.0
	var dealt := 0.0
	for fr in 60 * 20:
		p.hp = maxf(p.hp, 300.0)
		var r := e.hurt_rect()
		var dx := r.get_center().x - p.position.x
		p.fake = { &"move_right": dx > 90.0, &"move_left": dx < -90.0 }
		if fr % GAP == 0 and _reach(p).intersects(r):
			var h := Hit.make(Hit.Kind.STRIKE, 10.0, p.position.x, 0.0)
			h.source = p
			nominal += 10.0
			dealt += e.hurt(h)
		await get_tree().physics_frame
	p.fake = {}
	e.queue_free()
	await get_tree().physics_frame
	return dealt / maxf(nominal, 0.0001)

func _reach(p: Player) -> Rect2:
	return Rect2(p.position.x - 140.0, p.position.y - 160.0, 280.0, 200.0)

func _probe_boss(ref: float) -> Dictionary:
	_w.tier = tier_of(boss_id)
	var lw := LairBoss.arena_w(boss_id)
	var layout := { "w": lw, "plats": LairBoss.arena_plats(boss_id), "packs": [], "portal": false, "lair": true }
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + probe_seed
	_w.start_room(layout, rng)
	await get_tree().physics_frame
	var p := _w.player
	p.scripted = true
	p.hp = 400.0
	var b := LairBoss.make(boss_id)
	b.title = String(Tune.row("bosses", boss_id).get("name", boss_id))
	_w.spawn_enemy(b, Vector2(lw * 0.6, Tune.f("ground_y")), 0, true, 4242 + 101 * probe_seed)
	p.position = Vector2(b.position.x - 360.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	var waited := 0
	while (b.asleep or b.poster_t > 0.0) and waited < 600:
		waited += 1
		await get_tree().physics_frame
	var blow := b.max_hp * GAP / (60.0 * TARGET_S * 0.4) * dps_mult
	_note("%s hp %d, blow %.1f every %d frames" % [boss_id, b.max_hp, blow, GAP])
	var per: Dictionary = {}  # phase -> [due, in_reach, nominal, dealt, frames]
	var frames := 0
	var wind_f := -1
	var roll_until := -1
	var roll_dir := 0.0
	var rolls := 0
	while is_instance_valid(b) and not b.dead and frames < int(CAP_S * 60.0):
		frames += 1
		p.hp = maxf(p.hp, 300.0)
		var ph := str(b.phase)
		var row: Array = per.get_or_add(ph, [0, 0, 0.0, 0.0, 0])
		row[4] = int(row[4]) + 1
		var r: Rect2 = b.call("goal_rect") if b.has_method("goal_rect") else b.hurt_rect()
		var tx := r.get_center().x if r.position.x > -50000.0 else b.position.x
		var dx := tx - p.position.x
		p.fake = { &"move_right": dx > 90.0, &"move_left": dx < -90.0 }
		if probe_dodge:
			wind_f = (wind_f if wind_f >= 0 else frames) if b.is_winding() else -1
			if wind_f >= 0 and frames - wind_f == DODGE_REACT:
				roll_dir = -signf(dx) if absf(dx) > 1.0 else 1.0
				if (roll_dir < 0.0 and p.position.x < 160.0) or (roll_dir > 0.0 and p.position.x > lw - 160.0):
					roll_dir = -roll_dir
				roll_until = frames + 10
				rolls += 1
			if frames < roll_until:
				p.fake = { &"move_right": roll_dir > 0.0, &"move_left": roll_dir < 0.0, &"dash": frames == roll_until - 10 }
		if frames % GAP == 0:
			row[0] = int(row[0]) + 1
			if r.position.x > -50000.0 and _reach(p).intersects(r):
				row[1] = int(row[1]) + 1
				Events.hero_acted.emit(&"swing", 1.0)  # quest stages (Кощей's chain) answer a swing
				var h := Hit.make(Hit.Kind.STRIKE, blow, p.position.x, 0.0)
				h.source = p
				row[2] = float(row[2]) + blow
				row[3] = float(row[3]) + b.hurt(h)
		await get_tree().physics_frame
	p.fake = {}
	var tot := [0, 0, 0.0, 0.0, 0]
	var phases := {}
	for ph: String in per:
		var row: Array = per[ph]
		for i in 5:
			tot[i] += row[i]
		var s := summarize(int(row[0]), int(row[1]), float(row[2]), float(row[3]), ref)
		s["seconds"] = float(row[4]) / 60.0
		phases[ph] = s
		_note("phase %s: %.1f s, reach %.2f, accept %.2f, uptime %.3f" % [ph, s.seconds, s.reach, s.accept, s.uptime])
	var all := summarize(int(tot[0]), int(tot[1]), float(tot[2]), float(tot[3]), ref)
	var dead := is_instance_valid(b) and b.dead
	_note("%s: %s in %.1f s, reach %.2f, accept %.2f, uptime %.3f" % [boss_id, "beaten" if dead else "NOT beaten", frames / 60.0, all.reach, all.accept, all.uptime])
	return { "boss": boss_id, "hp": b.max_hp if is_instance_valid(b) else 0.0, "seconds": frames / 60.0, "dead": dead,
		"reach": all.reach, "accept": all.accept, "uptime": all.uptime, "phases": phases, "dodge": probe_dodge, "rolls": rolls, "seed": probe_seed, "dps_mult": dps_mult }
