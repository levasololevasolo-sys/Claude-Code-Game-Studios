## «Оберег богов» (owner 2026-11-30: the darkness mechanic is gone, the picture
## must stay bright). Replaces the old Darkness layer: nothing here dims the
## screen. What stays is the gameplay radius of the amulet's ward around the
## hero, in which Навьи creatures and veiled bosses (Лихо's «уходит в Навь»,
## the snow veil) are «явлены»: shown in full and hurt in full (NavLight,
## Enemy.revealed). The ward shrinks with the room's Навь (omens, the dark path,
## the `dark` mutator, Ash «Навь гуще»: `navi`), is capped by enemies
## (Enemy.light_cap) and drops to light_min while a room event holds it (the lamp
## encounter's lamp went out). A faint golden rune ring marks it, drawn only
## while an awake Навья creature or veiled boss is within ring_near × R.
## Data: tuning.json "ward" (navi_k, ring_*), the amulet's light_radius (F4).
class_name Ward
extends Node2D

## Draw order of the world's «over everything» layer: hit signs, rims, prompts
## sit at Ward.Z + n; the Flare at Flare.Z (60). Kept at the old value so every
## layer keeps its order.
const Z: int = 50
const DEFAULTS: Dictionary = {
	"navi_k": 1.0, "navi_floor": 0.5, "ring_col": "#ffd36a", "ring_a": 0.22, "ring_w": 2.0,
	"ring_runes": 12, "ring_fade": 4.0, "ring_near": 2.5,
}

var world: World
## Навь of the room 0..1 (omen, path, mutator, Ash): the ward is × (1 − navi × navi_k).
var navi: float = 0.0
## Ash vows «Навь гуще» in force (steps, each adds tuning ash_dark to `navi`).
var ash_level: int = 0
## > 0 while a room event holds the ward at light_min (GD-08: the lamp went out).
var hold: float = 0.0
## Location outline colour for enemies (CD-3 rim; locations.json look.edge).
var edge: Color = Color("#4f6d5c")
## Ward radius now, px (read by NavLight, Enemy.in_light, LightAura, Atmosphere).
var light_r: float = 0.0
## 0..1 visibility of the rune ring.
var ring_k: float = 0.0
var cfg: Dictionary = DEFAULTS
var _t: float = 0.0
## Painted ward ring (owner 2026-12-01: no code-drawn shapes over the painted world).
const RING_TEX: String = "res://assets/art/fx/ward_ring.webp"
var _ring_tex: Texture2D
## The painted ring of the Flare light wave (src/vfx/flare_wave.gd), fired on
## Events.flare_fired from the ward radius.
var flare_wave: FlareWave

func _ready() -> void:
	z_index = Z
	cfg = DEFAULTS.duplicate()
	var v: Variant = Tune.data.get("ward", {})
	if v is Dictionary:
		cfg.merge(v as Dictionary, true)
	flare_wave = FlareWave.new()
	flare_wave.z_index = 1  # relative: over the ward ring
	flare_wave.hero_of = func() -> Vector2:
		var pl := world.player if world else null
		return pl.position - Vector2(0, Player.H / 2.0) if pl and is_instance_valid(pl) else Vector2.ZERO
	add_child(flare_wave)
	Events.flare_fired.connect(_on_flare)

func _exit_tree() -> void:
	if Events.flare_fired.is_connected(_on_flare):
		Events.flare_fired.disconnect(_on_flare)

## A Flare starts the painted light wave from the ward radius (light_min before the first tick).
func _on_flare(_shape: String, _power: float) -> void:
	if flare_wave:
		flare_wave.fire(light_r if light_r > 0.0 else AmuletRules.light_min(Tune.data))

## Ward radius `r` under Навь `n` (0..1) and the Ash steps: never below
## `floor_k` × r. Pure. E.g. radius(400, 0.15, 0, 0.08, 1.0, 0.5) == 340.
static func radius(r: float, n: float, ash: int, ash_dark: float, k: float, floor_k: float) -> float:
	var m := 1.0 - clampf(n + ash_dark * float(ash), 0.0, 1.0) * k
	return r * maxf(m, floor_k)

## The smaller of `r` and every positive cap in `caps`. Pure.
static func capped(r: float, caps: Array[float]) -> float:
	var out := r
	for c in caps:
		if c > 0.0:
			out = minf(out, c)
	return out

func _process(dt: float) -> void:
	if world == null or world.player == null or not is_instance_valid(world.player):
		return
	_t += dt
	var p := world.player
	var r0 := p.amulet.light_radius() if p.amulet else AmuletRules.light_radius(0.0, Tune.data)
	var r := radius(r0, navi, ash_level, Tune.f("ash_dark") if Tune.data.has("ash_dark") else 0.08,
		float(cfg.navi_k), float(cfg.navi_floor))
	var caps: Array[float] = []
	var hiders := false
	var near := r * float(cfg.ring_near)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e and not e.dead:
			var cap := e.light_cap()
			caps.append(cap)
			if (cap > 0.0 or e.is_nav()) and not e.asleep and e.position.distance_to(p.position) <= near:
				hiders = true
	if hold > 0.0:
		caps.append(AmuletRules.light_min(Tune.data))
		hiders = true
	light_r = capped(r, caps)
	var revealed_all := world.nav_light != null and world.nav_light.reveal_t > 0.0
	ring_k = move_toward(ring_k, 1.0 if hiders and not revealed_all else 0.0, float(cfg.ring_fade) * dt)
	queue_redraw()

func _draw() -> void:
	if ring_k <= 0.01 or world == null or world.player == null or not is_instance_valid(world.player):
		return
	var c := world.player.position - Vector2(0, Player.H / 2.0)
	var col := Color(String(cfg.ring_col))
	var a := float(cfg.ring_a) * ring_k
	if _ring_tex == null and ResourceLoader.exists(RING_TEX):
		_ring_tex = load(RING_TEX) as Texture2D
	if _ring_tex:
		# Painted rune ring (art order combat-marks/ORDER.md): the image edge is
		# the ward radius; it turns slowly, as the drawn runes did.
		var ta := float(cfg.get("ring_tex_a", 0.38)) * ring_k
		draw_set_transform(c, _t * 0.25)
		draw_texture_rect(_ring_tex, Rect2(-Vector2.ONE * light_r, Vector2.ONE * light_r * 2.0), false, Color(1, 1, 1, ta))
		draw_set_transform(Vector2.ZERO)
		return
	# Fallback while the painted ring is missing (temporary, on the stubs list Н18).
	draw_arc(c, light_r, 0.0, TAU, 96, Color(col, a), float(cfg.ring_w), true)
	var n := int(cfg.ring_runes)
	for i in n:
		var ang := TAU * float(i) / float(n) + _t * 0.25
		var q := c + Vector2.from_angle(ang) * light_r
		var tang := Vector2.from_angle(ang + PI / 2.0) * 5.0
		draw_line(q - tang, q + tang, Color(col, a * 1.6), 2.0, true)
		draw_line(q, q + Vector2.from_angle(ang) * 6.0, Color(col, a * 1.6), 2.0, true)
