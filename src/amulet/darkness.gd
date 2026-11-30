## The darkness layer of a combat room (GDD amulet-and-flare §3.9, F4, F5): one
## world-space rectangle with assets/shaders/darkness.gdshader, drawn above the
## room, enemies and hero (z_index Z) and below the Flare's light (Flare.Z).
## Each tick it sends the shader the hero's light radius (from the amulet charge,
## never below light_min) and the self-lit spots: every enemy's eyes, wind-ups and
## every enemy shot (Enemy.light_spots(), EnemyShot.light_spots()), which stay
## readable through any darkness. Pure maths in AmuletRules.
class_name Darkness
extends Node2D

const Z: int = 50
## Must match MAX_SPOTS in the shader.
const MAX_SPOTS: int = 64
const SHADER_PATH: String = "res://assets/shaders/darkness.gdshader"
## How far past the room edges the rectangle reaches, px (camera limits are inside).
const MARGIN: float = 1600.0

var world: World
## Calm room (base, rest stop): darkness × darkness_calm.
var calm: bool = false
## Base darkness of the location (locations.json "darkness"; < 0 = tuning "darkness").
var base: float = -1.0
## Night tint the darkness multiplies toward (visuals.json dark_tint); alpha 0 =
## the tuning "darkness_color".
var tint: Color = Color(0, 0, 0, 0)
## Colour of the night past the light (visuals.json night_hue, shader uniform of the
## same name); white = plain multiply. Set before _ready like `tint`.
var night_hue: Color = Color.WHITE
## Night colour on the surface (the look preset's night_hue, else night_hue).
var night_hue_surface: Color = Color.WHITE
## Owner 2026-11-30 «лунный вид на поверхности, тьма только в пещерах»: true while
## the hero is in a surface room (LevelFlow sets it from the room's depth band;
## rooms outside a graph level count as surface). On the surface the darkness is
## × tuning surface_dark_mult; underground it is the full wave-1 rule (CD-1).
var surface: bool = true
## Checks: -1 = follow `surface`, 0 = force underground, 1 = force surface.
var force_surface: int = -1
## 0..1 blend toward the surface look (fades over tuning surface_fade s).
var surf_k: float = -1.0
## Ash level "Навь темнее" open (0/1).
var ash_level: int = 0
## Darkness held at least at this by a room event until it ends (GD-08 lamp
## encounter: the lamp went out), 0 = none.
var hold: float = 0.0
## Last values sent to the shader (read by checks and the HUD).
var light_r: float = 0.0
var dk: float = 0.0
var spot_count: int = 0
## Hero light radius before the Flare wave and the ready pulse (CD-2).
var base_r: float = 0.0
## Seconds since the last Flare fired (the light wave, CD-2); < 0 = no wave.
var wave_t: float = -1.0
## Location outline colour for enemies outside light (CD-3, locations.json look.edge).
var edge: Color = Color("#4f6d5c")
var _wave_cfg: Dictionary = {}
var _clock: float = 0.0
var _mat: ShaderMaterial
## The painted ring of the light wave (src/vfx/flare_wave.gd), above the dark.
var flare_wave: FlareWave

func _ready() -> void:
	z_index = Z
	_mat = ShaderMaterial.new()
	_mat.shader = load(SHADER_PATH) as Shader
	material = _mat
	var c: Variant = Tune.get_value("darkness_color")
	if c is String:
		_mat.set_shader_parameter("dark_color", Color(String(c)))
	if tint.a > 0.0:
		_mat.set_shader_parameter("dark_color", LightRules.tint_k(tint, Tune.f("dark_tint_k") if Tune.data.has("dark_tint_k") else 1.0))
	_mat.set_shader_parameter("night_hue", Vector3(night_hue.r, night_hue.g, night_hue.b))
	_wave_cfg = LightRules.wave_cfg(Tune.data)
	Events.flare_fired.connect(_on_flare)
	flare_wave = FlareWave.new()
	flare_wave.z_index = 1  # relative: over the darkness overlay
	flare_wave.hero_of = func() -> Vector2:
		var pl := world.player if world else null
		return pl.position - Vector2(0, Player.H / 2.0) if pl else Vector2.ZERO
	add_child(flare_wave)

func _exit_tree() -> void:
	if Events.flare_fired.is_connected(_on_flare):
		Events.flare_fired.disconnect(_on_flare)

## CD-2: a Flare starts the light wave.
func _on_flare(_shape: String, _power: float) -> void:
	wave_t = 0.0
	if flare_wave:
		flare_wave.fire(base_r if base_r > 0.0 else Tune.f("light_min") if Tune.data.has("light_min") else 200.0)
	_mat.set_shader_parameter("full_frac", Tune.f("light_full_frac"))
	_mat.set_shader_parameter("mid_frac", Tune.f("light_mid_frac"))
	_mat.set_shader_parameter("mid_level", Tune.f("light_mid_level"))

func _process(dt: float) -> void:
	if world == null or world.player == null:
		return
	_clock += dt
	var p := world.player
	var depth := GameSettings.dark_depth
	var acc := GameSettings.access_table()
	light_r = LightRules.depth_r(p.amulet.light_radius() if p.amulet else AmuletRules.light_radius(0.0, Tune.data), depth, acc)
	base_r = light_r
	dk = LightRules.depth_dk(AmuletRules.darkness(Tune.data, calm, ash_level, world.flash, base), depth, acc, Tune.f("darkness_max"))
	dk *= VisualLook.dk_mult()  # look preset (visuals.json "looks")
	surf_k = surface_blend(surf_k, is_surface(), dt, Tune.f("surface_fade") if Tune.data.has("surface_fade") else 0.8)
	dk *= surface_mult(surf_k, Tune.f("surface_dark_mult") if Tune.data.has("surface_dark_mult") else 1.0)
	var hue := night_hue.lerp(night_hue_surface, surf_k)
	_mat.set_shader_parameter("night_hue", Vector3(hue.r, hue.g, hue.b))
	if p.amulet and p.amulet.is_ready():
		light_r = LightRules.ready_radius(light_r, _clock, _wave_cfg)  # CD-2: the ready pulse
	if p.flare_t > 0.0:
		# CD-2 «вдох»: the circle draws in before the wave.
		dk = minf(Tune.f("darkness_max"), dk + Tune.f("windup_dim"))
		light_r = LightRules.windup_radius(base_r, _wave_cfg)
	if wave_t >= 0.0:
		wave_t += dt
		var wv := LightRules.wave(wave_t, base_r, _wave_cfg)
		light_r = wv.x
		dk *= wv.y
		if wave_t >= LightRules.wave_time(_wave_cfg):
			wave_t = -1.0
	dk = maxf(dk, hold)
	var spots: Array[Vector4] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e and not e.dead:
			spots.append_array(e.light_spots())
			var cap := e.light_cap()
			if cap > 0.0:
				light_r = minf(light_r, cap)
				dk = Tune.f("darkness_max")
	for ch in world.get_children():
		if ch is EnemyShot:
			spots.append_array((ch as EnemyShot).light_spots())
	# Location lamps (src/vfx/vfx_lamps.gd), after enemies and shots so those keep their spots.
	for n in get_tree().get_nodes_in_group(&"vfx_lights"):
		spots.append_array(n.call("light_spots"))
	if spots.size() > MAX_SPOTS:
		spots.resize(MAX_SPOTS)
	spot_count = spots.size()
	var arr: Array = []
	arr.resize(MAX_SPOTS)
	for i in MAX_SPOTS:
		arr[i] = spots[i] if i < spots.size() else Vector4.ZERO
	_mat.set_shader_parameter("dk", dk)
	_mat.set_shader_parameter("hero_pos", p.position - Vector2(0, Player.H / 2.0))
	_mat.set_shader_parameter("light_r", light_r)
	_mat.set_shader_parameter("spots", arr)
	_mat.set_shader_parameter("spot_count", spot_count)
	_mat.set_shader_parameter("light_tint", BuildTint.for_hero(p, Color.WHITE, "light_mix"))
	queue_redraw()

## True when the surface look applies now (force_surface over `surface`).
func is_surface() -> bool:
	return surface if force_surface < 0 else force_surface == 1

## Next surface blend: jumps to the target on the first frame (k < 0), else moves
## toward 1 (surface) or 0 (underground) by dt / fade. Pure.
static func surface_blend(k: float, on: bool, dt: float, fade: float) -> float:
	var target := 1.0 if on else 0.0
	if k < 0.0:
		return target
	return move_toward(k, target, dt / maxf(fade, 0.001))

## Darkness multiplier at surface blend k: 1 underground, `mult` on the surface. Pure.
static func surface_mult(k: float, mult: float) -> float:
	return lerpf(1.0, mult, clampf(k, 0.0, 1.0))

func _draw() -> void:
	var w: float = float(world.room.layout.w) if world and world.room else 4000.0
	draw_rect(Rect2(-MARGIN, -MARGIN - 1000.0, w + MARGIN * 2.0, MARGIN * 2.0 + 2000.0), Color.WHITE)
