## Огонь Смородины (LD-1, legend `f`): the fire river on the bottom edge of the
## bridge rooms. Touching it costs fire_dmg_frac of max hp and puts the hero
## back on the last solid ledge he stood on (like a fall onto thorns), so a
## missed jump costs health, never the run. One node per level holds every
## run of `f` and keeps the hero's last safe ledge.
class_name SmorodinaFire
extends Node2D

var world: World
## The level grid (graph mode); null in a chunk room (rooms mode, GD-06).
var lr: LevelRoom
## Fire rectangles (world px).
var rects: Array = []
## Last floor point (feet) on solid ground or plain planks, away from fire.
var safe: Vector2 = Vector2.ZERO
var _cd: float = 0.0
var _t: float = 0.0
var _glow: Node2D

## LD-9 B2 art (PieceArt): a 640 px strip of the fire river, an 8-frame loop,
## tiled along each fire run.
const ART: String = "bridge/fire_river"
const ART_FRAMES: int = 8
const ART_FPS: float = 9.0
## Drawn size per game size of the art (640x45 read as a thin seam over the
## 44 px fire row; evidence ld9-bridge-fire.png).
const ART_SCALE: float = 1.5
## Root of the art (tests point it elsewhere to check the fallback).
var art_root: String = PieceArt.DIR
var tex: Array[Texture2D] = []

## Loads the painted river; false when any frame is missing (procedural fallback).
func load_art() -> bool:
	tex = PieceArt.frames(ART, ART_FRAMES, art_root)
	return not tex.is_empty()

## The river frame shown now (null without art).
func current_tex() -> Texture2D:
	return tex[PieceArt.frame_at(_t, tex.size(), ART_FPS)] if not tex.is_empty() else null

## Damage of one touch for a hero of `max_hp` (pure).
static func touch_damage(max_hp: float, lv: Dictionary) -> float:
	return max_hp * float(lv.get("fire_dmg_frac", 0.15))

## True when the cell under the feet is a safe ledge: solid earth or a plain
## platform (not a crumbling span), with no fire right under it or beside it.
static func safe_floor(at: Callable, c: Vector2i) -> bool:
	var ch: String = at.call(c)
	if ch != "#" and ch != "=":
		return false
	for dx in [-1, 0, 1]:
		if String(at.call(c + Vector2i(dx, 0))) == "f" or String(at.call(c + Vector2i(dx, -1))) == "f":
			return false
	return true

## Rooms mode (no level grid, GD-06): the feet at `feet` are a safe ledge when
## no fire rect grown by `margin` px holds them. Pure.
static func safe_spot(feet: Vector2, fire: Array, margin: float) -> bool:
	for r: Rect2 in fire:
		if r.grow(margin).has_point(feet - Vector2(0, 6)):
			return false
	return true

func _ready() -> void:
	z_index = 2
	load_art()
	_glow = Node2D.new()
	_glow.z_as_relative = false
	_glow.z_index = Darkness.Z + 1
	_glow.draw.connect(_draw_glow)
	add_child(_glow)

func _physics_process(dt: float) -> void:
	_t += dt
	_cd = maxf(0.0, _cd - dt)
	var p := world.player if world else null
	if p == null or not is_instance_valid(p) or p.dead:
		return
	if safe == Vector2.ZERO:
		safe = p.position
	if p.is_on_floor():
		if lr:
			if safe_floor(lr.at, lr.cell_of(p.position + Vector2(0, 4))):
				safe = p.position
		elif safe_spot(p.position, rects, 40.0):
			safe = p.position
	if _cd > 0.0:
		return
	for r: Rect2 in rects:
		if r.grow(-4.0).has_point(p.position - Vector2(0, 6)):
			_burn(p)
			break
	queue_redraw()
	_glow.queue_redraw()

func _burn(p: Player) -> void:
	var lv: Dictionary = Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}
	_cd = float(lv.get("fire_back_cd", 0.6))
	var h := Hit.make(Hit.Kind.CONTACT, touch_damage(Legacy.max_hp(), lv), p.position.x, 0.0)
	h.source = self
	p.inv = 0.0
	p.hurt(h)
	p.position = safe
	p.velocity = Vector2.ZERO
	if world:
		world.add_ring(p.position + Vector2(0, -30), 60.0)

## Player-facing name (the run summary's «killed by»).
func title() -> String:
	return "Огонь Смородины"

func _draw() -> void:
	if current_tex():
		# the river's body; the painted flames burn over it above the darkness
		for r: Rect2 in rects:
			draw_rect(Rect2(r.position.x, r.position.y + r.size.y * 0.35, r.size.x, r.size.y * 0.65), Color("#5a1606"))
		return
	for r: Rect2 in rects:
		draw_rect(r, Color("#7a1e08"))
		var n := int(r.size.x / 10.0)
		for i in n:
			var x := r.position.x + i * 10.0 + 5.0
			var hgt := 10.0 + 8.0 * absf(sin(_t * 4.0 + i * 1.7))
			draw_colored_polygon(PackedVector2Array([Vector2(x - 6, r.end.y), Vector2(x + 6, r.end.y), Vector2(x, r.end.y - r.size.y * 0.4 - hgt)]), Color("#e0662e"))

func _draw_glow() -> void:
	var art := current_tex()
	if art:
		var sz := PieceArt.size_of(art) * ART_SCALE
		for r: Rect2 in rects:
			# strips laid end to end from the run's left edge, the last one cut,
			# standing on the run's bottom (the flames lick a little above it)
			# (one frame for all strips: the strip's ends only meet within a frame)
			var x := r.position.x
			while x < r.end.x - 0.5:
				var w := minf(sz.x, r.end.x - x)
				_glow.draw_texture_rect_region(art, Rect2(x, r.end.y - sz.y, w, sz.y), Rect2(0, 0, w / (PieceArt.PX * ART_SCALE), art.get_height()))
				x += sz.x
		return
	for r: Rect2 in rects:
		_glow.draw_rect(Rect2(r.position.x, r.position.y + r.size.y * 0.5, r.size.x, r.size.y * 0.5), Color(1.0, 0.45, 0.15, 0.35 + 0.1 * sin(_t * 3.0)))
		_glow.draw_line(Vector2(r.position.x, r.position.y + 6), Vector2(r.end.x, r.position.y + 6), Color(1.0, 0.7, 0.3, 0.5), 2.0)
