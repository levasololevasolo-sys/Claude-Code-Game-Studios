## «До третьих петухов» (redesign-plan У-9): a hut stands before the lair door of
## a graph level. The level clock runs from the level start; the rooster crows
## at 1/3, 2/3 and 3/3 of the deadline (tuning "rooster"). Reaching the hut
## before the third crow lays a rich cache (a gold Chest, RunDirector cache
## loot); later, a plain chest. Every crow sends a wave of morning light from
## the hero: the room is revealed for `stun` s (NavLight.reveal_t) and every
## awake Навья creature within wave_r is stunned for `stun` s. For udal_time s
## after a crow Удаль (Б-6) reads udal_mult (udal_mult_now()).
## Drawn in code: a log hut with a lit window and the rooster on the ridge; the
## clock and the crows left show on the HUD; the dawn wave is drawn above the
## darkness.
class_name RoosterHut
extends Node2D

const GROUP: StringName = &"rooster_hut"
const INK: Color = Color("#0e0a08")
const DAWN: Color = Color("#ffd9a0")
const DEFAULTS: Dictionary = {
	"deadline_base": 150.0, "deadline_per_tier": 15.0, "deadline_min": 150.0, "deadline_max": 210.0,
	"hut_dx": -260.0, "reach": 90.0, "stun": 1.5, "wave_r": 2200.0, "wave_speed": 1800.0,
	"udal_mult": 2.0, "udal_time": 6.0,
}

## Emitted at each crow (1..3).
signal crowed(n: int)
## Emitted when the hero reaches the hut (`in_time` = before the third crow).
signal reached(in_time: bool)

var world: World
var cfg: Dictionary = DEFAULTS
## Seconds since the level started (the hut was made).
var t: float = 0.0
## Deadline of this level, s.
var deadline: float = 180.0
## Crows so far (0..3).
var crows: int = 0
## Seconds since the last crow (< 0 = none yet).
var since_crow: float = -1.0
## The hero reached the hut; and whether it was in time.
var was_reached: bool = false
var in_time: bool = false
var chest: Chest
var _hud: Node2D
var _dawn: Node2D

# ---------------- pure rules ----------------

## Deadline of a level of `tier`, s: base + per_tier × (tier − 1), clamped.
static func deadline_for(tier: int, c: Dictionary) -> float:
	var d := float(c.get("deadline_base", 150.0)) + float(c.get("deadline_per_tier", 15.0)) * float(maxi(tier - 1, 0))
	return clampf(d, float(c.get("deadline_min", 150.0)), float(c.get("deadline_max", 210.0)))

## Crows due by `time` for `dl` (0..3): at dl/3, 2dl/3 and dl.
static func crows_due(time: float, dl: float) -> int:
	if dl <= 0.0:
		return 3
	return clampi(int(floor(time * 3.0 / dl + 1.0e-6)), 0, 3)

## True when `time` is before the third crow.
static func is_in_time(time: float, dl: float) -> bool:
	return time < dl

## Удаль multiplier `since` s after a crow (< 0 = no crow yet).
static func udal_mult(since: float, c: Dictionary) -> float:
	return float(c.get("udal_mult", 2.0)) if since >= 0.0 and since < float(c.get("udal_time", 6.0)) else 1.0

## Удаль multiplier now in `tree` (1.0 without a hut). For Б-6.
static func udal_mult_now(tree: SceneTree) -> float:
	if tree == null:
		return 1.0
	var h := tree.get_first_node_in_group(GROUP) as RoosterHut
	return udal_mult(h.since_crow, h.cfg) if h else 1.0

## "2:14" for `s` seconds.
static func clock(s: float) -> String:
	var n := maxi(ceili(s), 0)
	return "%d:%02d" % [n / 60, n % 60]

# ---------------- the node ----------------

func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(&"vfx_lights")
	cfg = DEFAULTS.duplicate(true)
	if Tune.data.get("rooster") is Dictionary:
		cfg.merge(Tune.data.rooster, true)
	deadline = deadline_for(world.tier if world else 1, cfg) * Ash.mult("deadline")  # Пепел «Сжатая Навь»
	_dawn = Node2D.new()
	_dawn.top_level = true
	_dawn.z_as_relative = false
	_dawn.z_index = Darkness.Z + 3
	_dawn.draw.connect(_draw_dawn)
	add_child(_dawn)
	var layer := CanvasLayer.new()
	layer.layer = PostFx.LAYER + 2
	layer.add_to_group("hud_extra")
	_hud = Node2D.new()
	_hud.draw.connect(_draw_hud)
	layer.add_child(_hud)
	add_child(layer)

## UX-2: rooms of the level entered so far (the timer shows from the 2nd).
var _rooms_seen: Dictionary = {}
## UX-2: seconds the timer has shown (the one-time hint line under it).
var _shown_t: float = -1.0

func _physics_process(dt: float) -> void:
	var fl := world.level_flow() if world else null
	if fl and fl.cur_room >= 0:
		_rooms_seen[fl.cur_room] = true
	var p := world.player if world else null
	if p == null or not is_instance_valid(p) or p.dead:
		return
	if world.hitstop <= 0.0:
		t += dt
	if since_crow >= 0.0:
		since_crow += dt
	var due := crows_due(t, deadline)
	while crows < due:
		crows += 1
		_crow()
	if not was_reached and p.position.distance_to(position) < float(cfg.reach) + 40.0 and absf(p.position.y - position.y) < 120.0:
		_reach()
	queue_redraw()
	_hud.queue_redraw()
	_dawn.queue_redraw()

## The rooster crows: the wave of morning light reveals and stuns the Навь.
func _crow() -> void:
	since_crow = 0.0
	var stun := float(cfg.stun)
	if world.nav_light:
		world.nav_light.reveal_t = maxf(world.nav_light.reveal_t, stun)
	var c := world.player.position
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e and not e.dead and not e.asleep and e.is_nav() and e.position.distance_to(c) <= float(cfg.wave_r):
			e.stun = maxf(e.stun, stun * (Tune.f("boss_stun_mult") if e.boss else 1.0))
	world.add_flash(0.25)
	Audio.play(&"bell_ring", -1, 1.6)
	crowed.emit(crows)

## The hero reached the hut: a rich cache in time, a plain chest later.
func _reach() -> void:
	was_reached = true
	in_time = is_in_time(t, deadline)
	chest = Chest.new()
	chest.world = world
	chest.rich = in_time
	chest.position = position + Vector2(70, 0)
	get_parent().add_child(chest)
	reached.emit(in_time)

## The lit window reads through the darkness (Darkness spots, group vfx_lights).
func light_spots() -> Array[Vector4]:
	var lit := not was_reached or in_time
	return [Vector4(global_position.x, global_position.y - 60.0, 150.0 if lit else 60.0, 1.0)]

func _draw() -> void:
	# Log hut: walls, roof, a warm window, the rooster on the ridge.
	var w := 150.0
	var hh := 96.0
	var walls := Rect2(-w / 2.0, -hh, w, hh)
	draw_rect(walls.grow(4.0), INK)
	draw_rect(walls, Color("#4a3426"))
	for i in 6:
		var y := -hh + 8.0 + i * 15.5
		draw_line(Vector2(-w / 2.0, y), Vector2(w / 2.0, y), INK, 3.0)
		draw_circle(Vector2(-w / 2.0, y + 7.0), 6.0, Color("#6b4c36"))
		draw_arc(Vector2(-w / 2.0, y + 7.0), 6.0, 0.0, TAU, 12, INK, 2.0)
	var roof := PackedVector2Array([Vector2(-w / 2.0 - 22.0, -hh), Vector2(0, -hh - 70.0), Vector2(w / 2.0 + 22.0, -hh)])
	draw_colored_polygon(roof, Color("#2e2440"))
	draw_polyline(roof + PackedVector2Array([roof[0]]), INK, 5.0)
	var lit := not was_reached or in_time
	var win := Rect2(-22.0, -hh + 22.0, 44.0, 34.0)
	draw_rect(win.grow(4.0), INK)
	draw_rect(win, Color("#ffc94a") if lit else Color("#3a3550"))
	draw_line(Vector2(0, win.position.y), Vector2(0, win.end.y), INK, 3.0)
	draw_line(Vector2(win.position.x, win.get_center().y), Vector2(win.end.x, win.get_center().y), INK, 3.0)
	# The rooster on the ridge.
	var r := Vector2(0, -hh - 74.0)
	var body := PackedVector2Array([r + Vector2(-16, 0), r + Vector2(-6, -16), r + Vector2(8, -20), r + Vector2(14, -10), r + Vector2(10, 0)])
	draw_colored_polygon(body, Color("#c9b48a"))
	draw_polyline(body + PackedVector2Array([body[0]]), INK, 3.0)
	var tail := PackedVector2Array([r + Vector2(-16, 0), r + Vector2(-30, -22), r + Vector2(-10, -8)])
	draw_colored_polygon(tail, Color("#5b3f8a"))
	draw_polyline(tail, INK, 3.0)
	draw_circle(r + Vector2(10, -24), 4.0, Color("#d8323a"))
	draw_line(r + Vector2(14, -14), r + Vector2(20, -12), Color("#ffc94a"), 3.0)
	if since_crow >= 0.0 and since_crow < 1.0:
		for i in 3:
			draw_arc(r + Vector2(22, -14), 10.0 + i * 9.0 + since_crow * 20.0, -0.6, 0.6, 8, Color(DAWN, 1.0 - since_crow), 3.0)

func _draw_dawn() -> void:
	if since_crow < 0.0 or world == null or world.player == null:
		return
	var life := float(cfg.wave_r) / maxf(float(cfg.wave_speed), 1.0)
	if since_crow > life:
		return
	var k := since_crow / life
	var c := world.player.position - Vector2(0, Player.H / 2.0)
	var rr := float(cfg.wave_r) * k
	_dawn.draw_arc(c, rr, 0.0, TAU, 96, Color(INK, 0.6 * (1.0 - k)), 14.0)
	_dawn.draw_arc(c, rr, 0.0, TAU, 96, Color(DAWN, 0.85 * (1.0 - k)), 8.0)
	_dawn.draw_arc(c, rr * 0.92, 0.0, TAU, 96, Color(Color("#ffb3a0"), 0.35 * (1.0 - k)), 18.0)

## UX-2: the first time the timer shows in a staged run, one line under it for
## timer_hint_s s; the save's flag hint_rooster keeps it to once.
func _draw_timer_hint(font: Font, at: Vector2, hc: Dictionary) -> void:
	if not HudReveal.staged():
		return
	var f := HudReveal.flags()
	if _shown_t < 0.0:
		if f.has("hint_rooster"):
			return
		_shown_t = 0.0
		f["hint_rooster"] = true
	var dur := float(hc.timer_hint_s)
	if _shown_t >= dur:
		return
	_shown_t += get_process_delta_time()
	var a := clampf((dur - _shown_t) * 2.0, 0.0, 1.0)
	var line := Loc.t(String(hc.timer_hint))
	_hud.draw_string_outline(font, at + Vector2(-400, 66), line, HORIZONTAL_ALIGNMENT_CENTER, 800, UiFont.px(22), 6, Color(INK, a))
	_hud.draw_string(font, at + Vector2(-400, 66), line, HORIZONTAL_ALIGNMENT_CENTER, 800, UiFont.px(22), Color(1.0, 0.93, 0.8, a))

## Gap between the weapon panel and the timer text, px at 1080p (room for
## the omen moon drawn left of the timer).
const TIMER_GAP: float = 64.0

## Centre x of the timer text `tw` wide: the screen centre `cx`, pushed right
## so its left edge stays TIMER_GAP past `panel_right` (the weapon panel grows
## with the text scale and reached under the timer at 150 %). Pure.
static func timer_x(cx: float, tw: float, panel_right: float) -> float:
	return maxf(cx, panel_right + TIMER_GAP + tw * 0.5)

## The World above `n` (null when none).
static func world_of(n: Node) -> Node:
	while n != null and not n is World:
		n = n.get_parent()
	return n

## Right edge of the world's weapon panel, 0 without one.
static func panel_right(w: Node) -> float:
	var wh: Variant = w.get("weapon_hud") if w != null and is_instance_valid(w) else null
	return (wh as WeaponHud).right_edge() if wh is WeaponHud and is_instance_valid(wh) else 0.0

func _draw_hud() -> void:
	var font: Font = UiFont.get_font()
	var left := deadline - t
	var text := ("До третьих петухов %s" % clock(left)) if crows < 3 else "Петухи пропели"
	if was_reached:
		text = "Успел до третьих петухов!" if in_time else "Изба: петухи пропели"
		if t > 0.0 and chest and chest.is_open:
			return
	var hc := HudReveal.live()
	if not HudReveal.timer(HudReveal.staged(), _rooms_seen.size(), hc, HudReveal.runs()):
		return
	var at := Vector2(timer_x(960.0, font.get_string_size(Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(30)).x, panel_right(world)), 64)
	_draw_timer_hint(font, at, hc)
	_hud.draw_string_outline(font, at + Vector2(-300, 0), Loc.t(text), HORIZONTAL_ALIGNMENT_CENTER, 600, UiFont.px(30), 8, INK)
	_hud.draw_string(font, at + Vector2(-300, 0), Loc.t(text), HORIZONTAL_ALIGNMENT_CENTER, 600, UiFont.px(30), DAWN if crows < 3 or in_time else Color("#8a7f6c"))
	for i in 3:
		var p := at + Vector2(-36 + i * 36, 22)
		_hud.draw_circle(p, 11.0, INK)
		_hud.draw_circle(p, 8.0, Color("#d8323a") if i >= crows else Color("#3a3550"))
