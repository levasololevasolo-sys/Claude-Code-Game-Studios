## Real-launch look check (the developer's report of 2026-11-28: font, hood,
## club, amulet sign, HUD bars, loot line). Starts the normal run flow, takes the
## start offer, lets the hero stand in the first room, then kills the nearest
## pack so embers drop. Saves <out_dir>/look-start.png, look-hero.png (the hero
## cropped and scaled x3), look-hud.png (the top-left HUD x2), look-swing-0/1.png (the weapon smear mid-swing x2), look-dissolve.png (an enemy burning away x2), look-break-fill/open.png (the Надлом bar on a knight), look-console.png (the dev console), look-nav-dark/lit.png (a Навья creature out of and in the light, a fire), look-loot.png and
## look-god-gift.png (the lair god screen with one god) and look-check-log.txt. Started by world.gd with `-- --look-check=<dir>`; run it
## with `--fresh --save=user://look_save.json`.
extends Node

var out_dir: String = "user://look_check"
var _w: World
var _log: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_node("/root/Game").meta.runs = 1
	_run.call_deferred()

func _note(s: String) -> void:
	_log.append(s)
	print("[look-check] ", s)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _img() -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img

func _save(img: Image, file: String) -> void:
	img.save_png(out_dir.path_join(file))
	_note("screenshot " + file)

## Region `r` (viewport px) of `img`, scaled `k` times (nearest).
func _crop(img: Image, r: Rect2, k: int) -> Image:
	var vs := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
	var ri := Rect2i(Vector2i(r.position * vs), Vector2i(r.size * vs)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var reg := img.get_region(ri)
	reg.resize(reg.get_width() * k, reg.get_height() * k, Image.INTERPOLATE_NEAREST)
	return reg

func _run() -> void:
	for i in 900:
		if _w.director and _w.room != null and _w.player != null and is_instance_valid(_w.player):
			break
		await get_tree().process_frame
	for i in 600:
		var sc: Variant = _w.director.screen
		if sc is RuneOfferScreen:
			await _frames(20)
			_save(await _img(), "look-offer.png")
			(sc as RuneOfferScreen).take(0)
			break
		await get_tree().process_frame
	await _frames(40)
	var p := _w.player
	p.scripted = true
	p.fake = { "move_right": true }
	await _frames(30)
	p.fake = {}
	await _frames(40)
	_note("hero hp %d / %d at %s" % [int(p.hp), int(Tune.f("player_hp")), p.position])
	var img := await _img()
	_save(img, "look-start.png")
	var at := p.get_global_transform_with_canvas().origin
	_save(_crop(img, Rect2(at - Vector2(110, 190), Vector2(220, 230)), 3), "look-hero.png")
	_save(_crop(img, Rect2(0, 0, 760, 330), 2), "look-hud.png")
	# the weapon smear mid-swing (fix-plan P2-6)
	Engine.time_scale = 0.03
	var hidden: Array[Node2D] = []
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if e.visible:
			e.visible = false
			hidden.append(e)
	p.fake = { "strike": true }
	await _frames(1)
	p.fake = {}
	for i in 2:
		# shot 0 at half the swing, shot 1 near its end
		for f in 300:
			if p.atk_t < p.atk_dur * (0.55 - 0.3 * i):
				break
			await _frames(1)
		_note("swing atk_t %.3f / %.3f" % [p.atk_t, p.atk_dur])
		img = await _img()
		at = p.get_global_transform_with_canvas().origin
		_save(_crop(img, Rect2(at - Vector2(160, 200), Vector2(320, 260)), 2), "look-swing-%d.png" % i)
	# Надлом (overhaul plan Б-1): a knight next to the hero, meter half full, then broken.
	var kn := Knight.new()
	_w.spawn_enemy(kn, p.position + Vector2(160, 0), 990, true, 7)
	await _frames(2)
	kn.add_break(0.55)
	await _frames(3)
	img = await _img()
	var kp := kn.get_global_transform_with_canvas().origin
	_save(_crop(img, Rect2(kp - Vector2(140, 230), Vector2(280, 260)), 2), "look-break-fill.png")
	kn.add_break(0.5)
	_note("knight broken %s, mult %.2f" % [kn.break_meter().broken(), kn.break_meter().mult()])
	await _frames(3)
	img = await _img()
	_save(_crop(img, Rect2(kp - Vector2(140, 230), Vector2(280, 260)), 2), "look-break-open.png")
	kn.remove_from_group("enemies")
	kn.queue_free()
	# Developer console (overhaul plan Т-9), debug builds only.
	var dc: DevConsole = null
	for c in _w.get_children():
		if c is DevConsole:
			dc = c
	if dc:
		dc.toggle()
		for line in ["help", "hp", "charge 50"]:
			dc._on_submit(line)
		await _frames(3)
		img = await _img()
		_save(_crop(img, Rect2(0, 0, 1920, 360), 1), "look-console.png")
		dc.toggle()
	# «Явь и Навь» (overhaul plan Б-4, У-15): a Навий Студёный дух out of the light, a cold fire.
	Engine.time_scale = 1.0
	var was_first := _w.first_run
	_w.first_run = false
	var nv := EnemyRoster.make("jelly")  # a flyer: it stays where it is put
	_w.spawn_enemy(nv, p.position + Vector2(760, -140), 991, true, 9)
	var bz := Brazier.new()
	bz.world = _w
	bz.position = Vector2(p.position.x - 220.0, p.position.y)
	_w.add_child(bz)
	await _frames(40)
	var hp0 := nv.hp
	nv.hurt(Hit.make(Hit.Kind.FLARE, 10.0, p.position.x, 0.0))
	_note("nav dark: revealed %s, nav_k %.2f, 10 dmg took %.1f (light_r %.0f, dist %.0f, reveal_t %.1f)" % [nv.revealed(), nv.nav_k, hp0 - nv.hp, _w.darkness.light_r, nv.center().distance_to(p.position), _w.nav_light.reveal_t])
	img = await _img()
	_save(img, "look-nav-dark.png")
	bz.light()
	_w.nav_light.reveal_t = 30.0
	await _frames(40)
	hp0 = nv.hp
	nv.hurt(Hit.make(Hit.Kind.FLARE, 10.0, p.position.x, 0.0))
	_note("nav lit: revealed %s, nav_k %.2f, 10 dmg took %.1f, fire lit %s" % [nv.revealed(), nv.nav_k, hp0 - nv.hp, bz.lit])
	img = await _img()
	_save(img, "look-nav-lit.png")
	_w.nav_light.reveal_t = 0.0
	nv.remove_from_group("enemies")
	nv.queue_free()
	bz.queue_free()
	_w.first_run = was_first
	Engine.time_scale = 1.0
	for e in hidden:
		if is_instance_valid(e):
			e.visible = true
	await _frames(30)
	# kill the pack so the loot line moves
	p.inv = 30.0
	var victim: Enemy = null
	Engine.time_scale = 0.05
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.dead:
			if victim == null or e.position.distance_to(p.position) < victim.position.distance_to(p.position):
				victim = e
			e.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e6, e.position.x, 0.0))
	# the death dissolve half way (fix-plan P2-6)
	for f in 400:
		if victim == null or not is_instance_valid(victim) or victim.dissolve_t >= Tune.f("death_dissolve") * 0.45:
			break
		await _frames(1)
	if victim and is_instance_valid(victim):
		_note("dissolve t %.3f" % victim.dissolve_t)
		img = await _img()
		var vp := victim.get_global_transform_with_canvas().origin
		_save(_crop(img, Rect2(vp - Vector2(160, 200), Vector2(320, 260)), 2), "look-dissolve.png")
	Engine.time_scale = 1.0
	await _frames(20)
	p.fake = { "move_right": true }
	await _frames(90)
	p.fake = {}
	await _frames(30)
	img = await _img()
	_save(img, "look-loot.png")
	_save(_crop(img, Rect2(0, 0, 760, 330), 2), "look-hud-loot.png")
	# the lair god screen with one open god (first run): a gift, not «1 of 1»
	var gc := GodChoiceScreen.new()
	var one: Array[String] = ["kupala"]
	gc.gods = one
	_w.hud_layer.add_child(gc)
	await _frames(10)
	_save(await _img(), "look-god-gift.png")
	gc.queue_free()
	var f := FileAccess.open(out_dir.path_join("look-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	f.close()
	get_tree().quit()
