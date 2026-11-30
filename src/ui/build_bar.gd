## HUD build bar (redesign-plan И-4, UX-4; data assets/data/build_bar.json):
## a medallion per rune slot of the run with the slot rune's icon (GodGlyph),
## flashing in the god's colour when that slot fires, a cooldown ring on the
## dash slot and the charge ring on the Flare slot. Display only: reads the
## injected hero (its RunBuild, dash_cd, amulet) and listens to Events; never
## calls gameplay. Comic look: ink-outlined medallions. Laid out in 1080p px.
class_name BuildBar
extends Control

const INK: Color = Color("#0e0a08")
const PLATE: Color = Color("#1c1830")

## The hero (null = draw nothing).
var hero: Player
var cfg: Dictionary = {}
## slot -> flash seconds left.
var flashes: Dictionary = {}
## Longest dash cooldown seen since it last started (the ring's full length).
var _dash_full: float = 0.0
var _dash_last: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	cfg = Tune.table("build_bar")
	Events.hero_acted.connect(func(a: StringName, _p: float) -> void: fire(slot_for_act(String(a))))
	Events.flare_fired.connect(func(_s: String, _p: float) -> void: fire("flare"))

## The rune slot an act fires ("" for none): swing -> strike, dash / roll ->
## dash, flare -> flare. Pure.
static func slot_for_act(act: String) -> String:
	match act:
		"swing":
			return "strike"
		"dash", "roll":
			return "dash"
		"flare":
			return "flare"
	return ""

## Fraction of a cooldown still to run, 0..1 (0 = ready). Pure.
static func cd_frac(left: float, full: float) -> float:
	return clampf(left / full, 0.0, 1.0) if full > 0.0 else 0.0

## Flash strength 0..1 of a flash with `left` of `time` s. Pure.
static func flash_k(left: float, time: float) -> float:
	return clampf(left / time, 0.0, 1.0) if time > 0.0 else 0.0

## Starts the flash of `slot` when it holds a rune.
func fire(slot: String) -> void:
	if slot == "" or hero == null or not is_instance_valid(hero) or hero.build == null:
		return
	if String(hero.build.slots.get(slot, "")) == "":
		return
	flashes[slot] = float(cfg.get("flash_time", 0.45))

func _process(dt: float) -> void:
	for k: String in flashes.keys():
		flashes[k] = maxf(0.0, float(flashes[k]) - dt)
	if hero and is_instance_valid(hero):
		if hero.dash_cd > _dash_last + 0.01:
			_dash_full = hero.dash_cd
		_dash_last = maxf(hero.dash_cd, 0.0)
		if hero.build:
			for s: String in hero.build.slots:
				var id := String(hero.build.slots[s])
				if id != "":
					GodGlyph.icon("rune", id)  # load outside _draw (a texture first loaded there stays blank)
	queue_redraw()

func _draw() -> void:
	if hero == null or not is_instance_valid(hero) or hero.build == null:
		return
	var b := hero.build
	if b.slots.values().all(func(v: Variant) -> bool: return String(v) == ""):
		return  # no rune yet: no bar (the first rune brings it)
	var r := float(cfg.get("r", 26.0))
	var gap := float(cfg.get("gap", 22.0))
	var rw := float(cfg.get("ring_w", 5.0))
	var labels: Dictionary = RunBuild.SLOT_LABEL  # r4 ТЗ-UX-12: one name per slot (build_slots.json)
	var font := UiFont.get_font()
	var x := r
	# UX-2: empty slots are not drawn in the first run.
	var empties := HudReveal.empty_slots(HudReveal.staged(), HudReveal.runs(), HudReveal.live())
	var slots_drawn := 0
	# labels drop a line in turn when any is wider than the medallion pitch
	# (font task: «Вспышка» in PT Serif touched «Рывок» at 100 % too)
	var widest := 0.0
	for v: Variant in labels.values():
		widest = maxf(widest, font.get_string_size(Loc.t(String(v)), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(18)).x)
	var stagger := GameSettings.text_mult > 1.0 or widest > r * 2.0 + gap - 8.0
	for slot: String in cfg.get("slots", ["strike", "dash", "flare", "aura"]):
		var id := String(b.slots.get(slot, ""))
		if id == "" and not empties:
			continue
		var c := Vector2(x, r)
		x += r * 2.0 + gap
		var god := b.god_of(id) if id != "" else ""
		var gc := Enemy.god_colour(god) if god != "" else Color(0.6, 0.6, 0.65)
		var fk := flash_k(float(flashes.get(slot, 0.0)), float(cfg.get("flash_time", 0.45)))
		if fk > 0.0:
			var grow := 0.0 if GameSettings.reduce_motion_on else float(cfg.get("flash_grow", 14.0)) * (1.0 - fk)
			draw_circle(c, r + 6.0 + grow, Color(gc, 0.55 * fk))
		draw_circle(c, r + 3.0, INK)
		draw_circle(c, r, Color(PLATE, 0.9 if id != "" else 0.5))
		if id != "":
			if not GodGlyph.draw_icon(self, "rune", id, c, r * 0.82, 1.0):
				GodGlyph.draw(self, god, c, r * 0.7, gc)
			if fk > 0.0:
				draw_circle(c, r, Color(gc.lightened(0.4), 0.45 * fk))
			draw_arc(c, r, 0.0, TAU, 40, Color(gc, 0.9), 2.5)
		else:
			for k in 8:
				var a := k * TAU / 8.0
				draw_arc(c, r * 0.8, a, a + TAU / 16.0, 4, Color(1, 1, 1, 0.25), 2.0)
		# Rings: dash cooldown (dark sweep that shrinks), Flare charge (fills).
		if slot == "dash" and id != "":
			var k := cd_frac(_dash_last, _dash_full)
			if k > 0.0:
				draw_arc(c, r + rw, -PI / 2.0, -PI / 2.0 + TAU * k, 40, Color(INK, 0.9), rw + 3.0)
				draw_arc(c, r + rw, -PI / 2.0, -PI / 2.0 + TAU * k, 40, Color(gc, 0.85), rw)
		if slot == "flare" and id != "" and hero.amulet:
			var ch := clampf(hero.amulet.charge / maxf(hero.amulet.cap, 1.0), 0.0, 1.0)
			draw_arc(c, r + rw, 0.0, TAU, 40, Color(INK, 0.8), rw + 3.0)
			if ch > 0.0:
				draw_arc(c, r + rw, -PI / 2.0, -PI / 2.0 + TAU * ch, 40, Color(gc, 0.95), rw)
		var lab := String(labels.get(slot, slot))
		# UX-1: at larger text (or a wide label), every second label drops a line so neighbours never touch.
		var ly := c.y + r + rw + 22.0 + (float(UiFont.px(18) + 2) if stagger and slots_drawn % 2 == 1 else 0.0)
		slots_drawn += 1
		draw_string_outline(font, Vector2(c.x - 100.0, ly), Loc.t(lab), HORIZONTAL_ALIGNMENT_CENTER, 200, UiFont.px(18), 5, INK)
		draw_string(font, Vector2(c.x - 100.0, ly), Loc.t(lab), HORIZONTAL_ALIGNMENT_CENTER, 200, UiFont.px(18), Color("#d8cfb4") if id != "" else Color(0.6, 0.6, 0.6))
