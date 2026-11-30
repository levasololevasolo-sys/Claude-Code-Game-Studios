## HUD lesson line of the first run (review P0-10): shows TutorialRules' step
## with the key bound now (Settings), ticks it off when the hero does it.
## Display only: it reads the injected World's hero and reports `finished`
## (the RunDirector sets the save flag). Laid out in 1080p screen px.
class_name TutorialHint
extends Control

## Every lesson is done or skipped.
signal finished
## The hero did lesson `id` (UX-6: «Приёмы» ticks it).
signal mastered(id: String)

var world: World
var hero: Player
var rules: TutorialRules
## Step ids to teach this run (И-2, UnlockFlow.lessons); empty = every step.
var only: Array[String] = []
var _sub_cd: float = 0.0
var _done_t: float = 0.0
var _done_text: String = ""
var _done_show: float = 0.9
var _sent: bool = false
## Room counter for «once a room» of the pending lessons (World.room_k).
var _ctx_cd: float = 0.0
var _ctx_range: float = 200.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS  # to hide itself under a pausing screen
	var data: Dictionary = Tune.table("tutorial")
	rules = TutorialRules.make(data, only)
	_done_show = float(data.get("done_show", 0.9))
	_ctx_range = float(data.get("context_range", 200.0))
	Events.hero_acted.connect(func(a: StringName, _p: float) -> void: _act(String(a)))
	Events.limb_cut.connect(func(_e: Node2D, l: String) -> void: _act("sever_" + l))
	Events.flare_fired.connect(func(_s: String, _p: float) -> void: _act("flare"))

## Whether the lesson line may show: no modal screen open, not paused, not at
## the base or between rooms. Pure.
static func shown(screen: Variant, phase: String, paused: bool) -> bool:
	return screen == null and not paused and not phase in ["base", "busy", "dead"]

func _full() -> bool:
	return hero != null and is_instance_valid(hero) and hero.amulet != null and hero.amulet.charge >= hero.amulet.cap * 0.99

func _act(a: String) -> void:
	var s := rules.current()
	var before := rules.mastered.size()
	if rules.on_act(a):
		_done_text = TutorialRules.step_text(s, _key(String(s.get("action", ""))))
		_done_t = _done_show
	for k in range(before, rules.mastered.size()):
		mastered.emit(rules.mastered[k])

## Label of the first binding of `action` on the device in use.
func _key(action: String) -> String:
	var dev := "pad" if not Input.get_connected_joypads().is_empty() else "kbm"
	var st := get_node_or_null("/root/Settings")
	var code := String(st.call("code_at", action, dev, 0)) if st else ""
	if code == "" and dev == "pad" and st:
		code = String(st.call("code_at", action, "kbm", 0))
	return GameSettings.label_of(code)

func _process(dt: float) -> void:
	var p: Player = world.player if world and is_instance_valid(world) else null
	if p != hero and p != null and is_instance_valid(p):
		hero = p
		hero.parry_started.connect(func() -> void: _act("parry"))
	# the sub weapon has no act signal: its cooldown starting is the act
	if hero and is_instance_valid(hero):
		if hero.sub_cd > _sub_cd + 0.01:
			_act("sub")
		_sub_cd = maxf(hero.sub_cd, 0.0)
	# a modal screen (rune offer, summary, shop) or the base hides the lesson
	# (QA: «I в миг удара врага — парирование» hung over the base and «Пал»)
	visible = shown(world.director.screen if world and world.director else null,
		String(world.director.phase) if world and world.director else "", get_tree().paused) and not BossBar.banner_showing() and GameSettings.tutorial_on  # UX-5: the phase banner owns y 200; «Подсказки обучения» (Настройки)
	if get_tree().paused:
		return
	_done_t = maxf(0.0, _done_t - dt)
	rules.tick(dt, _full())
	_watch_context(dt)
	if rules.finished() and _done_t <= 0.0 and not _sent:
		_sent = true
		finished.emit()
		queue_free()
	queue_redraw()

## UX-6: feeds TutorialRules.context the fight situations of the pending
## lessons, 10 times a second and only while one is pending.
func _watch_context(dt: float) -> void:
	_ctx_cd -= dt
	if rules.live_pending().is_empty() or _ctx_cd > 0.0 or hero == null or not is_instance_valid(hero) or world == null:
		return
	_ctx_cd = 0.1
	var room := world.room_k
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en and not en.dead and en.is_winding() and en.position.distance_to(hero.position) < _ctx_range:
			if rules.context("windup_near", room):
				return
			break
	for c: Node in world.get_children():
		var sh := c as EnemyShot
		if sh and not sh.reflected and context_shot_incoming(sh.position, sh.vel, hero.position):
			rules.context("shot_incoming", room)
			return

## True when a shot at `p` flying with `v` heads at `hero` (closing in, within
## 60 degrees of the line to him). Pure.
static func context_shot_incoming(p: Vector2, v: Vector2, hero_p: Vector2) -> bool:
	var to := hero_p - p
	return v.length() > 1.0 and to.length() > 1.0 and v.normalized().dot(to.normalized()) > 0.5

func _draw() -> void:
	var font := UiFont.get_font()
	var txt := ""
	var col := Color("#f4e6c8")
	if _done_t > 0.0:
		txt = "Готово: " + _done_text
		col = Color(0.7, 1.0, 0.6, minf(1.0, _done_t / 0.3))
	elif rules.showing(_full()):
		var s := rules.current()
		txt = TutorialRules.step_text(s, _key(String(s.get("action", ""))))
	if txt == "":
		return
	var w := 900.0
	# UX-6: a lesson may be two lines («Враг замахнулся → бей (J)» / «голова полетит во врагов»).
	var lines := Loc.t(txt).split("\n")
	draw_rect(Rect2(-w / 2.0, -30, w, 56 + 38 * (lines.size() - 1)), Color(0.05, 0.04, 0.03, 0.62))
	for k in lines.size():
		var y := 10.0 + 38.0 * k
		var sz := 30 if k == 0 else 26
		draw_string_outline(font, Vector2(-w / 2.0, y), lines[k], HORIZONTAL_ALIGNMENT_CENTER, w, UiFont.px(sz), 6, Color(0.08, 0.04, 0.02))
		draw_string(font, Vector2(-w / 2.0, y), lines[k], HORIZONTAL_ALIGNMENT_CENTER, w, UiFont.px(sz), col)
