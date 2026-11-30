## «Явь и Навь» (overhaul plan СВ-1, Б-4, Б-10, У-15): light is a combat rule.
## Навьи creatures (enemies.json "nav": true, from location 2, never in the
## first run) are «явлены» only inside light: the hero's amulet circle, a
## parry spark, a lit brazier, or the whole room for reveal_time s after a
## Flare. Unrevealed, they take nav_dark_mult damage, lose no limbs and are
## not caught by a parry; they show as a dim silhouette and their telegraph.
## This node keeps the room's extra lights (sparks and braziers) and feeds them
## to the Darkness as spots (group vfx_lights). Data: tuning.json "nav_light".
class_name NavLight
extends Node2D

const GROUP: StringName = &"vfx_lights"
const DEFAULTS: Dictionary = {
	"dark_mult": 0.5, "reveal_time": 4.0, "spark_r": 160.0, "spark_time": 1.2,
	"brazier_r": 230.0, "silhouette": "#4a5872", "silhouette_a": 0.55, "fade": 6.0, "parry_reveals": true,
}

var world: World
var cfg: Dictionary = DEFAULTS
## Seconds the whole room stays revealed (after a Flare).
var reveal_t: float = 0.0
## Short lights: {p: Vector2, r: float, t: float, life: float}.
var sparks: Array[Dictionary] = []

func _ready() -> void:
	add_to_group(GROUP)
	cfg = DEFAULTS.duplicate(true)
	cfg.merge(Tune.data.get("nav_light", {}) if Tune.data.get("nav_light") is Dictionary else {}, true)
	if Navi.level > 0:
		# Витки law 9 (Закон Тьмы): smaller brazier light, a shorter Flare reveal.
		cfg["brazier_r"] = float(cfg.brazier_r) * NaviRunLaws.world_mult("brazier_r_mult")
		cfg["reveal_time"] = float(cfg.reveal_time) * NaviRunLaws.world_mult("nav_reveal_mult")
	Events.flare_fired.connect(_on_flare)

func _exit_tree() -> void:
	if Events.flare_fired.is_connected(_on_flare):
		Events.flare_fired.disconnect(_on_flare)

func _on_flare(_shape: String, _power: float) -> void:
	reveal_t = float(cfg.reveal_time)

## A short light at `p` (a parry in the dark, Б-10).
func spark(p: Vector2, r: float = -1.0) -> void:
	var life := float(cfg.spark_time)
	sparks.append({ "p": p, "r": float(cfg.spark_r) if r < 0.0 else r, "t": life, "life": life })

func _process(dt: float) -> void:
	reveal_t = maxf(0.0, reveal_t - dt)
	for s in sparks:
		s.t = float(s.t) - dt
	sparks.assign(sparks.filter(func(s: Dictionary) -> bool: return float(s.t) > 0.0))

## Lit light circles now: Vector3(x, y, r) of sparks and lit braziers.
func circles() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s in sparks:
		out.append(Vector3((s.p as Vector2).x, (s.p as Vector2).y, float(s.r) * clampf(float(s.t) / float(s.life) * 2.0, 0.0, 1.0)))
	for b in get_tree().get_nodes_in_group(Brazier.GROUP):
		var bz := b as Brazier
		if bz and bz.lit:
			out.append(Vector3(bz.position.x, bz.position.y - 30.0, bz.light_r if bz.light_r > 0.0 else float(cfg.brazier_r)))
	return out

## Spots for the Darkness shader.
func light_spots() -> Array[Vector4]:
	var out: Array[Vector4] = []
	for c in circles():
		out.append(Vector4(c.x, c.y, c.z, 1.0))
	return out

## True when `pos` is in any of the lights. Pure.
static func in_light(pos: Vector2, hero_c: Vector2, hero_r: float, extra: Array[Vector3]) -> bool:
	if pos.distance_to(hero_c) <= hero_r:
		return true
	for c in extra:
		if pos.distance_to(Vector2(c.x, c.y)) <= c.z:
			return true
	return false

## True when `pos` is lit by a Flare's reveal or a parry spark (CD-4), not
## by the hero's own circle or a brazier.
func lit_by_flare_or_spark(pos: Vector2) -> bool:
	if reveal_t > 0.0:
		return true
	for s in sparks:
		if pos.distance_to(s.p as Vector2) <= float(s.r):
			return true
	return false

## True when a nav creature at `pos` is revealed now.
func revealed(pos: Vector2) -> bool:
	if reveal_t > 0.0 or world == null or world.player == null or not is_instance_valid(world.player):
		return true
	var r := world.darkness.light_r if world.darkness else 0.0
	return in_light(pos, world.player.position - Vector2(0, Player.H / 2.0), r, circles())
