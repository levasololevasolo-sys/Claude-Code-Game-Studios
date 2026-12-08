## «До третьих петухов» (redesign-plan У-9): a hut stands before the lair door of
## a graph level. The level clock runs from the level start; the rooster crows
## at 1/3, 2/3 and 3/3 of the deadline (tuning "rooster"). Reaching the hut
## before the third crow lays a rich cache (a gold Chest, RunDirector cache
## loot); later, a plain chest. Every crow sends a wave of morning light from
## the hero: the room is revealed for `stun` s (NavLight.reveal_t) and every
## awake Навья creature within wave_r is stunned for `stun` s.
## Look: the location's painted izba facade (izba_art.json, the same art as
## IzbaHouse), art_h px tall, its windows lit while the cache is still to win,
## an iron rooster weathervane on the ridge that turns at a crow; a drawn log
## hut only when no facade art is in. The clock and the crows left show on the
## HUD; the dawn wave is drawn above the room layer.
class_name RoosterHut
extends Node2D

const GROUP: StringName = &"rooster_hut"
const INK: Color = Color("#0e0a08")
const DAWN: Color = Color("#ffd9a0")
const DEFAULTS: Dictionary = {
	"deadline_base": 150.0, "deadline_per_tier": 15.0, "deadline_min": 150.0, "deadline_max": 210.0,
	"hut_dx": -260.0, "reach": 90.0, "stun": 1.5, "wave_r": 2200.0, "wave_speed": 1800.0,
	"from_run": 1, "art_h": 210.0,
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
## The facade art and its izba_art.json entry (windows), null without art.
var _facade: Texture2D
var _facade_row: Dictionary = {}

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

## True when the hut stands in a run of a save with `n_runs` finished runs:
## from c.from_run on (1 = never in the first run). Pure.
static func stands(n_runs: int, c: Dictionary) -> bool:
	return n_runs >= int(c.get("from_run", 1))

## True when `time` is before the third crow.
static func is_in_time(time: float, dl: float) -> bool:
	return time < dl

## "2:14" for `s` seconds.
static func clock(s: float) -> String:
	var n := maxi(ceili(s), 0)
	return "%d:%02d" % [n / 60, n % 60]

# ---------------- the node ----------------

func _ready() -> void:
	add_to_group(GROUP)
	# A background house like IzbaHouse (owner bug 2026-12-02: the hut was drawn
	# over the hero and its chest): behind the actors and the chests (Chest.Z).
	z_index = Chest.Z - 1
	cfg = DEFAULTS.duplicate(true)
	if Tune.data.get("rooster") is Dictionary:
		cfg.merge(Tune.data.rooster, true)
	deadline = deadline_for(world.tier if world else 1, cfg) * Ash.mult("deadline")  # Пепел «Сжатая Навь»
	_load_facade()
	_dawn = Node2D.new()
	_dawn.top_level = true
	_dawn.z_as_relative = false
	_dawn.z_index = Ward.Z + 3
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
	chest.position = position + Vector2(door_dx(), 0)
	get_parent().add_child(chest)
	reached.emit(in_time)

## Picks the facade of the run's location (izba_art.json look.loc_art by the
## first two letters of the location's chunk lib) and loads it now, not in
## _draw (a texture first loaded in _draw stays blank on the compatibility renderer).
## The painted cut-iron weathervane (navart/props_cut.py), VANE_H px tall
## from the ridge; null draws the procedural rooster.
var _vane: Texture2D
const VANE_ART: String = "res://assets/art/props/rooster_vane.webp"
const VANE_H: float = 78.0

## X of the hut's door from its middle, px: the facade's drawn door (izba_art
## `door`, a fraction of the art width) at art_h tall; 0 without art. The
## chest stands there, on the doorstep in front of the hut, not hidden by it.
func door_dx() -> float:
	if _facade == null:
		return 0.0
	var w := _facade.get_width() * float(cfg.get("art_h", 230.0)) / _facade.get_height()
	return door_dx_of(w, float(_facade_row.get("door", 0.5)))

## X of a door at fraction `door` of a facade `w` px wide, from its middle. Pure.
static func door_dx_of(w: float, door: float) -> float:
	return (door - 0.5) * w

func _load_facade() -> void:
	_vane = load(VANE_ART) as Texture2D if ResourceLoader.exists(VANE_ART) else null
	var tier := world.tier if world else 1
	var lib := String(RunRoute.row(tier).get("lib", "swamp"))  # bug 3: the route's location, not tier N
	var d := IzbaHouse.load_data()
	var key := String(((d.get("look", {}) as Dictionary).get("loc_art", {}) as Dictionary).get(lib.substr(0, 2), "swamp/facade"))
	_facade_row = d.get(key, {})
	var p := String(_facade_row.get("tex", ""))
	_facade = load(p) as Texture2D if p != "" and ResourceLoader.exists(p) else null

func _draw() -> void:
	var lit := not was_reached or in_time
	if _facade:
		var h := float(cfg.get("art_h", 230.0))
		var sz := _facade.get_size() * (h / _facade.get_height())
		draw_texture_rect(_facade, Rect2(Vector2(-sz.x * 0.5, -sz.y), sz), false)
		# the windows: a warm glow while the cache can still be won
		for wn: Array in _facade_row.get("windows", []):
			var c := Vector2(-sz.x * 0.5 + float(wn[0]) * sz.x, -sz.y + float(wn[1]) * sz.y)
			var ws := Vector2(float(wn[2]) * sz.x, float(wn[3]) * sz.y)
			var r := maxf(ws.x, ws.y) * 0.5
			if lit:
				for i in 5:
					draw_circle(c, r * (2.6 - i * 0.4), Color(1.0, 0.72, 0.35, 0.04 + i * 0.03))
			else:
				draw_rect(Rect2(c - ws * 0.5, ws), Color(0.05, 0.05, 0.1, 0.6))
		_draw_vane(Vector2(0, -sz.y + 4.0))
		return
	# No facade art: a drawn log hut with a warm window and the vane.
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
	var win := Rect2(-22.0, -hh + 22.0, 44.0, 34.0)
	draw_rect(win.grow(4.0), INK)
	draw_rect(win, Color("#ffc94a") if lit else Color("#3a3550"))
	draw_line(Vector2(0, win.position.y), Vector2(0, win.end.y), INK, 3.0)
	draw_line(Vector2(win.position.x, win.get_center().y), Vector2(win.end.x, win.get_center().y), INK, 3.0)
	_draw_vane(Vector2(0, -hh - 70.0))

## The rooster weathervane on the ridge: an iron rod, a cut-iron rooster
## silhouette with a red comb; it swings round at a crow, crow arcs from its beak.
func _draw_vane(base: Vector2) -> void:
	var iron := Color("#2a2630")
	var rod_top := base + Vector2(0, -38)
	if _vane:
		var vs := 1.0
		if since_crow >= 0.0 and since_crow < 0.6:
			vs = cos(since_crow / 0.6 * TAU)
		var sz := _vane.get_size() * (VANE_H / _vane.get_height())
		draw_set_transform(base + Vector2(0, 14), 0.0, Vector2(vs, 1.0))  # the rod stands in the ridge
		draw_texture_rect(_vane, Rect2(Vector2(-sz.x * 0.5, -sz.y), sz), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if since_crow >= 0.0 and since_crow < 1.0:
			for i in 3:
				draw_arc(base + Vector2(30, -VANE_H * 0.8), 10.0 + i * 9.0 + since_crow * 20.0, -0.6, 0.6, 8, Color(DAWN, 1.0 - since_crow), 3.0)
		return
	draw_line(base, rod_top, INK, 5.0, true)
	draw_line(base, rod_top, iron.lightened(0.2), 2.5, true)
	draw_line(base + Vector2(-12, -14), base + Vector2(12, -14), INK, 3.0, true)
	draw_circle(base + Vector2(0, -14), 3.0, INK)
	# a crow turns the vane: a quick swing (x scale through -1 and back)
	var sx := 1.0
	if since_crow >= 0.0 and since_crow < 0.6:
		sx = cos(since_crow / 0.6 * TAU)
	draw_set_transform(rod_top, 0.0, Vector2(sx, 1.0))
	var body := PackedVector2Array([Vector2(-14, 0), Vector2(-20, -10), Vector2(-26, -30), Vector2(-16, -22),
		Vector2(-12, -34), Vector2(-6, -20), Vector2(4, -16), Vector2(8, -28), Vector2(12, -34), Vector2(18, -30),
		Vector2(24, -26), Vector2(18, -22), Vector2(16, -12), Vector2(10, -4), Vector2(4, 0)])
	draw_colored_polygon(body, iron)
	draw_polyline(body + PackedVector2Array([body[0]]), INK, 2.5, true)
	draw_colored_polygon(PackedVector2Array([Vector2(9, -33), Vector2(12, -40), Vector2(15, -35), Vector2(18, -39), Vector2(19, -32)]), Color("#c8302a"))
	draw_circle(Vector2(15, -29), 1.6, Color("#ffc94a"))
	draw_line(Vector2(-4, 0), Vector2(-6, 6), INK, 2.0)
	draw_line(Vector2(4, 0), Vector2(6, 6), INK, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if since_crow >= 0.0 and since_crow < 1.0:
		for i in 3:
			draw_arc(rod_top + Vector2(30, -28), 10.0 + i * 9.0 + since_crow * 20.0, -0.6, 0.6, 8, Color(DAWN, 1.0 - since_crow), 3.0)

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
