## Scripted feel check (redesign-plan А-3 lite, А-2b, А-6): the hero holds two
## Перун runes and strikes a crawler; the drawn crawler must squash and recoil
## on the hit, its hit box must have grown with its drawn scale, the swing
## trail must be Перун-tinted; then the crawler dies and the swamp's mud burst
## flies. Screenshots <out_dir>/feel-hit.png and feel-death.png. Started by
## world.gd with `-- --feel-check=<dir>`.
extends Node

const HERO_X: float = 1100.0

var out_dir: String = "user://feel_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[feel-check] ", s)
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

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name))
	_note("screenshot " + name)

func _skin(e: Enemy) -> DrawnEnemyVisual:
	return e.get_node_or_null("ArtSkin") as DrawnEnemyVisual

func _run() -> void:
	await _frames(10)
	for n in _w.get_children():
		if n is Enemy:
			n.remove_from_group("enemies")
			n.queue_free()
	var p: Player = _w.player
	p.scripted = true
	p.position = Vector2(HERO_X, Tune.f("ground_y"))
	p.velocity = Vector2.ZERO
	p.face = 1
	p.hp = 1000.0
	p.weapon = Weapon.make("hammer")
	if p.build == null:
		p.build = RunBuild.make()
	p.build.take("perun_s")
	p.build.take("perun_p")
	_w.cam.reset_smoothing()
	var g := BuildTint.dominant(BuildTint.held_gods(p.build))
	_ok(g == "perun", "dominant god of the build is Перун (%s)" % g)
	var tinted := BuildTint.for_hero(p, Color.WHITE, "smear_mix")
	_ok(not tinted.is_equal_approx(Color.WHITE), "the swing trail colour is tinted (%s)" % tinted.to_html())
	var e := _w.spawn_enemy(EnemyRoster.make("crawler"), Vector2(HERO_X + 80, Tune.f("ground_y")), -1, false, 3)
	e.hp = 5000.0
	e.max_hp = 5000.0
	var row: Dictionary = Tune.row("enemies", "crawler")
	_ok(e.vis_scale > 1.0 and is_equal_approx(e.w, float(row.w) * e.vis_scale) and is_equal_approx(e.h, float(row.h) * e.vis_scale),
		"crawler hit box grew with its drawn scale x%.2f (%.0f x %.0f)" % [e.vis_scale, e.w, e.h])
	if _skin(e) == null and DrawnEnemyVisual.has_kind("crawler"):
		# The single-room check mode has no ArtSlice: dress the crawler as it does.
		var dv := DrawnEnemyVisual.new()
		dv.name = "ArtSkin"
		dv.enemy = e
		dv.kind = "crawler"
		e.add_child(dv)
	await _frames(4)
	var skin := _skin(e)
	_ok(skin != null, "the crawler wears its drawn skin")
	var hp0 := e.hp
	var squashed := false
	await _frames(1, { "strike": true })
	for i in 40:
		await _frames(1)
		if e.hp < hp0 and skin and skin.scale.y < 0.97:
			squashed = true
			break
	_ok(e.hp < hp0, "the hammer hits (hp %.0f -> %.0f)" % [hp0, e.hp])
	_ok(squashed, "the drawn body squashes on the hit (scale %s, offset %.1f)" % [skin.scale if skin else Vector2.ZERO, skin.position.x if skin else 0.0])
	await _shot("feel-hit.png")
	await _frames(40)
	e.hp = 1.0
	p.combo = 0
	p.combo_t = 0.0
	p.position = Vector2(e.position.x - 80.0, Tune.f("ground_y"))
	await _frames(1, { "strike": true })
	for i in 40:
		await _frames(1)
		if e.dead:
			break
	_ok(e.dead, "the crawler dies")
	await _frames(5)
	await _shot("feel-death.png")
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("feel-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	CheckExit.quit(self, 1 if _fails > 0 else 0)
