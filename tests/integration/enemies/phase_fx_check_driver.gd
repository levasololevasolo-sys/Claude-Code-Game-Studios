## Live check of the phase change of every lair boss and mini-boss (user request
## 2026-11-30): a blow drives the boss past its first phase mark; the check
## asserts the phase rose, the blow stopped at the mark (LairBoss.shift_hp), the
## boss is immune, a second blow takes no hp, the boss's own motif row
## (assets/data/phase_fx.json) is set, and the immunity ends. Saves a shot in the
## middle of the change for each boss.
## Started by world.gd with `-- --phase-fx-check=<dir> [--boss=<id>]`.
## Writes <dir>/pfx-<id>.png and phase-fx-check-log.txt.
extends Node

const IDS: Array[String] = ["kikimora", "likho", "morena", "gorynych", "koschei", "yaga",
	"vodyanoy", "leshy", "metelitsa", "solovey", "viy"]

var out_dir: String = "user://phase_fx"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[phase-fx] ", s)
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
	var ids := IDS.duplicate()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss="):
			ids.assign([a.trim_prefix("--boss=")])
	var styles: Dictionary = {}
	for id in ids:
		await _one(id, styles)
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("phase-fx-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)

func _one(id: String, styles: Dictionary) -> void:
	_note("--- %s" % id)
	var mini := not Tune.table("bosses").has(id)
	var lw := Tune.f("lair_room_w") if mini else LairBoss.arena_w(id)
	var plats: Array = [] if mini else LairBoss.arena_plats(id)
	_w.tier = int(MiniBossRules.row(Tune.table(MiniBossRules.TABLE), id).tier) if mini else int(Tune.row("bosses", id).get("tier", 2))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_w.start_room({ "w": lw, "plats": plats, "packs": [], "portal": false, "lair": true }, rng)
	await _frames(3)
	var p := _w.player
	p.scripted = true
	var boss: LairBoss = MiniBoss.make_mb(id) if mini else LairBoss.make(id)
	_w.spawn_enemy(boss, Vector2(lw * 0.55, Tune.f("ground_y")), 0, false, 4242)
	p.position = Vector2(boss.position.x - 420.0, Tune.f("ground_y"))
	_w.cam.reset_smoothing()
	await _frames(30)
	var marks: Array = boss.stats.get("phase_marks", [])
	_ok(not marks.is_empty(), "%s: has phase marks %s" % [id, marks])
	if marks.is_empty():
		boss.queue_free()
		return
	var mark := float(marks[0])
	if "gate_off" in boss:
		boss.set("gate_off", true)  # Горыныч: hit the body, not a lying head
	# small blows, so only the first mark is crossed
	var tries := 0
	while boss.phase < 2 and tries < 60 and not boss.dead:
		tries += 1
		boss.hurt(Hit.make(Hit.Kind.STRIKE, boss.max_hp * 0.04, boss.position.x, 0.0))
		await _frames(1)
	_ok(boss.phase == 2, "%s: phase 2 after %d blow(s)" % [id, tries])
	_ok(boss.hp >= mark * boss.max_hp - 1.5, "%s: the blow stopped at the mark (hp %.0f, mark %.0f)" % [id, boss.hp, mark * boss.max_hp])
	_ok(boss.damage_immune(), "%s: immune in the change (%.2f s)" % [id, boss.shift_len])
	var hp1 := boss.hp
	boss.hurt(Hit.make(Hit.Kind.STRIKE, boss.max_hp * 0.2, boss.position.x, 0.0))
	_ok(is_equal_approx(boss.hp, hp1), "%s: a blow in the change takes no hp (%.0f -> %.0f)" % [id, hp1, boss.hp])
	var row := boss.phase_fx_row()
	var style := String(row.get("style", "ring"))
	_ok(style != "ring", "%s: own motif «%s»" % [id, style])
	_ok(not styles.has(style), "%s: motif «%s» not shared with %s" % [id, style, styles.get(style, "")])
	styles[style] = id
	await _frames(int(minf(boss.shift_len * 0.45, 0.8) * 60.0))
	p.position.x = boss.position.x - 420.0
	await _shot("pfx-%s.png" % id)
	var waited := 0
	while boss.damage_immune() and waited < 60 * 6:
		waited += 1
		await _frames(1)
	_ok(not boss.damage_immune(), "%s: immunity over after %.2f s" % [id, (float(waited) / 60.0) + minf(boss.shift_len * 0.45, 0.8) + 1.0 / 60.0])
	boss.queue_free()
	await _frames(2)
