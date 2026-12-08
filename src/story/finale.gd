## The true end «Мост цел» (design/narrative/prologue-and-endings.md §4-5.1,
## redesign Н-1). Plays on a needle win once meta.wins >= ending threshold
## (StoryRules.win_scenes): the chamber on black (scenes.json bridge_whole
## "chamber"), then the whole Калинов мост on the prologue's bridge look —
## the hero walks left from the far end by himself (walk only, no enemies),
## stops at the dark mark in the middle for mid_stop s, the Змей's back rises
## once if gorynych_freed; at the near end the folk of the outpost (NpcSprite)
## and the sleeping souls with their lights wait, Мирон comes out, «[E]
## Пропустить», Мирон walks the bridge to Морена, the souls follow, then the
## «перейти / остаться» choice (scenes.json "ending") and the outpost epilogue
## (epilogue_base) on black. Sets finale_seen. Shapes are drawn in ink where no
## art exists (Мирон, Морена, the souls, the silver railing).
## Deviation (noted for the designer): after the choice the hero's walk across
## (4.4.3) and the post lantern (4.5.4) are cards, not staged motion.
class_name Finale
extends Node2D

## Everything (chamber, bridge, ending, epilogue) was played.
signal finished
## Beat reached: chamber, walk, mid, near, ask, pass, souls, ending, epilogue.
signal beat(name: String)

const INK: Color = Color("#0e0a08")

var world: World
var meta: MetaState
## Current beat name.
var stage: String = ""
## Running StoryScene, null between spoken parts.
var scene: StoryScene
var miron_x: float = 0.0
var miron_target: float = 0.0
var miron_on: bool = false
## 0..1: how far the souls have walked the bridge.
var souls_k: float = 0.0
## 0..1: the Змей's back above the river (gorynych_freed only).
var serpent: float = 0.0
var _row: Dictionary = {}
var _passed: bool = false
var _stopped: bool = false
var _serp_done: bool = false
var _say: String = ""
var _say_t: float = 0.0
var _done: bool = false
var _folk: Array[NpcSprite] = []
var _post: Texture2D
var _serp: SerpentRise

## True when the hero stands at `x` past the middle mark coming from the far
## end (he walks left). Pure.
static func past_mid(x: float, mid_x: float) -> bool:
	return x <= mid_x

## Souls walking the bridge: x of soul `i` of `n` at progress `k` (0..1), from
## the near end `from` to the far end `to`, spaced `gap` px. Pure.
static func soul_x(i: int, k: float, from: float, to: float, gap: float) -> float:
	return lerpf(from - i * gap, to, clampf(k * 1.6 - i * 0.06, 0.0, 1.0))

func _ready() -> void:
	_row = Tune.table("scenes").get("bridge_whole", {})
	_post = _tex("res://assets/art/dress/bridge/surface_08.webp")
	_serp = SerpentRise.new()
	add_child(_serp)
	_play.call_deferred()

static func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null

func _stage_bridge() -> void:
	world.start_room({ "w": float(_row.get("layout_w", 2600)), "plats": [], "packs": [], "portal": false,
		"look_tier": int(_row.get("look_tier", 4)) })
	world.move_child.call_deferred(self, world.room.get_index() + 1)
	var fx := float(_row.get("folk_x", 120))
	var gap := float(_row.get("folk_gap", 70))
	var i := 0
	for id: String in _row.get("folk", []):
		if NpcSprite.has_art(id):
			var s := NpcSprite.new()
			s.npc = id
			s.face = 1.0
			s.position = Vector2(fx + i * gap, Tune.f("ground_y"))
			s.visible = false
			add_child(s)
			_folk.append(s)
		i += 1
	if world.player:
		world.player.position.x = float(_row.get("far_x", 2380))
		world.player.velocity = Vector2.ZERO

func _play() -> void:
	await _speak("chamber", true)
	_stage_bridge()
	stage = "walk"
	beat.emit("walk")
	get_tree().paused = false
	_say = String(_row.get("hint", ""))
	_say_t = 3.0
	var near := float(_row.get("near_x", 560))
	while world.player and world.player.position.x > near + 4.0:
		await get_tree().physics_frame
	_lock(true)
	stage = "near"
	beat.emit("near")
	for f in _folk:
		f.visible = true
	miron_on = true
	miron_x = float(_row.get("folk_x", 120)) + 200.0
	miron_target = near - 120.0
	while absf(miron_x - miron_target) > 4.0:
		await get_tree().physics_frame
	await _speak("near")
	stage = "ask"
	beat.emit("ask")
	_lock(false)
	while not _passed:
		await get_tree().physics_frame
	_lock(true)
	await _speak("pass")
	stage = "souls"
	beat.emit("souls")
	miron_target = float(_row.get("morena_x", 2480)) - 60.0
	var tw := create_tween()
	tw.tween_property(self, "souls_k", 1.0, float(_row.get("souls_t", 8.0)))
	await tw.finished
	await _speak("near_after")
	stage = "ending"
	beat.emit("ending")
	await _named("ending", false)
	stage = "epilogue"
	beat.emit("epilogue")
	await _named("epilogue_base", true)
	_finish()

func _lock(on: bool) -> void:
	if world.player:
		world.player.scripted = on
		world.player.fake = {}

## Plays the spoken part `part` of bridge_whole.
func _speak(part: String, black: bool = false) -> void:
	stage = part
	beat.emit(part)
	scene = StoryScene.new()
	scene.world = world
	scene.meta = meta
	scene.needle = true
	scene.steps = _row.get(part, [])
	scene.black = black
	add_child(scene)
	await scene.finished
	scene = null

func _named(id: String, black: bool) -> void:
	scene = StoryScene.named(world, meta, id, black, true)
	add_child(scene)
	await scene.finished
	scene = null

func _finish() -> void:
	if _done:
		return
	_done = true
	for f: String in _row.get("sets", ["finale_seen"]):
		meta.story.flags[f] = true
	_lock(false)
	get_tree().paused = false
	finished.emit()
	queue_free()

## Presses «Пропустить» (the interact button while the prompt shows).
func press_pass() -> void:
	if stage == "ask" and not _passed:
		_passed = true

func _physics_process(dt: float) -> void:
	var p := world.player
	if p and stage in ["walk", "ask"]:
		p.position.x = clampf(p.position.x, float(_row.get("near_x", 560)), float(_row.get("far_x", 2380)))
		# §4.2: the hero stops by himself at the dark mark in the middle.
		if stage == "walk" and not _stopped and past_mid(p.position.x, float(_row.get("mid_x", 1400))):
			_stopped = true
			beat.emit("mid")
			_lock(true)
			get_tree().create_timer(float(_row.get("mid_stop", 2.0)), false).timeout.connect(func() -> void:
				if stage == "walk":
					_lock(false))
		if stage == "walk" and not _serp_done and meta.story.flags.has("gorynych_freed") \
				and p.position.x <= float(_row.get("serpent_x", 1700)):
			_serp_done = true
			# Б6: the rise plays on under the mid-stop line (the tree pauses), so it
			# tweens and redraws while paused, as the prologue's fall does.
			var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(self, "serpent", 1.0, 1.0)
			tw.tween_interval(float(_row.get("serpent_t", 3.0)))
			tw.tween_property(self, "serpent", 0.0, 1.2)
			var redraw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_loops(int((2.2 + float(_row.get("serpent_t", 3.0))) * 30.0) + 1)
			redraw.tween_callback(queue_redraw).set_delay(1.0 / 30.0)
			_say = String(_row.get("serpent_line", ""))
			_say_t = float(_row.get("serpent_t", 3.0)) + 1.0
	if stage == "ask" and Input.is_action_just_pressed(&"interact"):
		press_pass()
	if miron_on:
		miron_x = move_toward(miron_x, miron_target, float(_row.get("miron_speed", 120.0)) * dt)
	_say_t -= dt
	queue_redraw()

func _draw() -> void:
	if stage in ["", "chamber"]:
		return
	var g := Tune.f("ground_y")
	var w := float(_row.get("layout_w", 2600))
	var tm := Time.get_ticks_msec() / 1000.0
	var font: Font = UiFont.get_font()
	# §4.2: whole bridge, the railing glows silver, faces on the posts like Чур's.
	var rail := g - 64.0
	draw_line(Vector2(-200, rail), Vector2(w + 200, rail), INK, 10.0)
	draw_line(Vector2(-200, rail), Vector2(w + 200, rail), Color("#C8D4F0", 0.85 + 0.1 * sin(tm * 2.0)), 4.0)
	draw_rect(Rect2(-200, rail - 14, w + 400, 28), Color("#9FB4E8", 0.08))
	var x := 120.0
	while x < w:
		if _post:
			var ph := 120.0
			var pw := _post.get_width() * ph / _post.get_height()
			draw_texture_rect(_post, Rect2(x - pw * 0.5, g - ph + 6.0, pw, ph), false, Color(0.85, 0.9, 1.1))
		else:
			draw_rect(Rect2(x - 12, g - 110, 24, 110), Color("#5B3A24"))
			draw_rect(Rect2(x - 12, g - 110, 24, 110), INK, false, 3.0)
		x += 380.0
	# the dark mark of the blow in the middle
	var mid := float(_row.get("mid_x", 1400))
	draw_set_transform(Vector2(mid, g + 4), 0.0, Vector2(1.0, 0.22))
	draw_circle(Vector2.ZERO, 70.0, Color("#140C0A", 0.85))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# gorynych_freed: his back once out of the river, three heads looking up
	if _serp and _serp.has_art() and meta.story.flags.has("gorynych_freed"):
		# his back over the river (Б6 frames), behind the bridge deck
		_serp.k = serpent
		_serp.foot = Vector2(float(_row.get("serpent_x", 1700)), g + float(_row.get("serpent_water", 0)))
		_serp.h = float(_row.get("serpent_h", 520))
		_serp.sway_fps = float(_row.get("serpent_sway_fps", 3.0))
		_serp.mod = Color(1, 1, 1, minf(1.0, serpent * 4.0))
		_serp.queue_redraw()
	elif not meta.story.flags.has("gorynych_freed"):
		# no Змей: the empty chain hangs into the water
		var cx := float(_row.get("serpent_x", 1700))
		draw_line(Vector2(cx, g + 20), Vector2(cx + 20, g + 260), INK, 8.0)
		draw_line(Vector2(cx, g + 20), Vector2(cx + 20, g + 260), Color("#4E4A52"), 4.0)
	# Морена waits at the far end (white figure)
	var mx := float(_row.get("morena_x", 2480))
	if stage in ["souls", "near_after", "ending", "epilogue"]:
		_figure(Vector2(mx, g), Color("#F4F6FF", 0.9), 1.25, false)
	# the souls with their small lights
	if stage in ["near", "ask", "pass", "souls", "near_after", "ending", "epilogue"]:
		var n := int(_row.get("souls", 9))
		for i in n:
			var sx := soul_x(i, souls_k, float(_row.get("folk_x", 120)) - 40.0, mx - 80.0, 46.0)
			var sy := g - 6.0 + sin(tm * 2.0 + i) * 3.0
			var a := 0.55 * (1.0 - clampf((sx - (mx - 300.0)) / 220.0, 0.0, 1.0))
			if a <= 0.01:
				continue
			_figure(Vector2(sx, sy), Color("#B8C8E8", a), 0.6, true)
	# Мирон: barefoot old man in a shirt, no coat, no lantern
	if miron_on and miron_x < mx - 70.0:
		_figure(Vector2(miron_x, g), Color("#E8E2D4"), 1.0, false, true)
	if _say_t > 0.0 and _say != "":
		var at := (world.player.position if world.player else Vector2(w * 0.5, g)) + Vector2(-300, -260)
		draw_string_outline(font, at, "«%s»" % _say if stage == "walk" and _serp_done else _say, HORIZONTAL_ALIGNMENT_CENTER, 600, UiFont.px(26), 6, Color.BLACK)
		draw_string(font, at, "«%s»" % _say if stage == "walk" and _serp_done else _say, HORIZONTAL_ALIGNMENT_CENTER, 600, UiFont.px(26), Color("#E8DCC0"))
	if stage == "ask" and world.player:
		var hp := world.player.position + Vector2(0, -Player.H - float(_row.get("prompt_lift", 150)))
		var s := String(_row.get("prompt", "Пропустить"))
		var pw := InputGlyph.prompt_w("E", "B", s, 30)
		InputGlyph.draw_prompt(self, hp - Vector2(pw * 0.5, 0.0), "E", "B", s, 30, Color("#FFC94A"), 6)

## A standing figure in ink at `o` (feet): body, head; `soul` adds a light in
## the hand, `beard` a white beard and a stoop (Мирон).
func _figure(o: Vector2, col: Color, k: float, soul: bool, beard: bool = false) -> void:
	var stoop := 10.0 * k if beard else 0.0
	var body := PackedVector2Array([o + Vector2(-26, 0) * k, o + Vector2(-22, -80) * k + Vector2(stoop, 0),
		o + Vector2(-8, -104) * k + Vector2(stoop, 0), o + Vector2(14, -100) * k + Vector2(stoop, 0),
		o + Vector2(24, -64) * k, o + Vector2(24, 0) * k])
	var ink := Color(INK, col.a)
	var closed := body.duplicate()
	closed.append(body[0])
	draw_colored_polygon(body, col)
	draw_polyline(closed, ink, 4.0)
	var head := o + Vector2(4, -118) * k + Vector2(stoop, 0)
	draw_circle(head, 17.0 * k, ink)
	draw_circle(head, 13.0 * k, col.lerp(Color("#D8C4A0", col.a), 0.5 if beard else 0.0))
	if beard:
		draw_colored_polygon(PackedVector2Array([head + Vector2(-10, 6), head + Vector2(12, 6), head + Vector2(2, 34)]), Color("#F4F0E8"))
		# bare feet
		draw_line(o + Vector2(-16, 0), o + Vector2(-4, 0), Color("#D8B898"), 5.0)
		draw_line(o + Vector2(8, 0), o + Vector2(20, 0), Color("#D8B898"), 5.0)
	if soul:
		var l := o + Vector2(30, -50) * k
		draw_circle(l, 26.0 * k, Color("#FFC870", 0.18 * col.a / 0.55))
		draw_circle(l, 6.0 * k, Color("#FFE0A0", col.a))
