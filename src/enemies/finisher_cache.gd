## The finisher's cache in a lair (assets/data/finishers.json, row "cache";
## design/narrative/boss-finishers.md): where the folk weapon of the boss's
## weakness lies in its arena. Кощей's egg in an iron chest, Лихо's aspen stake
## in the coals, the куриный бог on a reed, Морена's straw effigy, Горыныч's
## torch by the fire. The hero walks up and presses interact to take it; only
## then does the kneeling boss's «[E] Добить» work (BossFinisher.has_item()).
## A scripted hero (bot, checks) gets it on its own when the boss kneels.
class_name FinisherCache
extends Node2D

## Group of live caches.
const GROUP: StringName = &"finisher_cache"

## The boss whose weapon lies here.
var boss: LairBoss
## The row's "cache" block (row_for() merged, see place_for()).
var cfg: Dictionary = {}
## True once the hero took the item.
var taken: bool = false
## True while the hero is within reach (the prompt shows).
var near: bool = false

var _world: World
var _tex: Dictionary = {}
var _anim: float = 0.0
## Seconds since the take (the item flies to the hero's hand).
var _fly_t: float = 99.0

# ---------------- pure rules (tests/unit/enemies/boss_finisher_test.gd) ----------------

## X of the cache in a room `room_w` px wide: x_k of the width, kept
## `margin` px from the walls. Pure.
static func cache_x(room_w: float, x_k: float, margin: float) -> float:
	return clampf(room_w * x_k, margin, maxf(margin, room_w - margin))

## True when the hero at `hero` is within `reach` px (x) of the cache at `at`
## and near its floor. Pure.
static func in_reach(hero: Vector2, at: Vector2, reach: float) -> bool:
	return absf(hero.x - at.x) <= reach and absf(hero.y - at.y) <= 120.0

## The cache of boss `b` placed on its floor, or null (no world, finishers off,
## or the boss's finisher row has no "cache").
static func place_for(b: LairBoss) -> FinisherCache:
	if b == null or b.world == null or not b.finisher_on:
		return null
	var row := BossFinisher.row_for(Tune.table(BossFinisher.TABLE), b.boss_id)
	var c: Variant = row.get("cache", null)
	if not (c is Dictionary) or (c as Dictionary).is_empty():
		return null
	var fc := FinisherCache.new()
	fc.boss = b
	fc.cfg = (c as Dictionary).duplicate(true)
	var rw := b.room_w if b.room_w > 0.0 else Tune.f("lair_room_w")
	fc.position = Vector2(cache_x(rw, float(fc.cfg.get("x_k", 0.12)), float(fc.cfg.get("margin", 140.0))), b.ground())
	b.world.add_child(fc)
	return fc

## Takes the item (once): it flies to the hero's hand, the take line shows.
func take() -> void:
	if taken:
		return
	taken = true
	_fly_t = 0.0
	Audio.play(StringName(String(cfg.get("sfx", "ui_confirm_gold"))))
	var line := String(cfg.get("take_line", ""))
	if line != "" and _world:
		var h := BossFinisher.FinisherHint.new()
		h.text = line
		h.life = float(cfg.get("line_time", 3.0))
		h.world = _world
		_world.add_child(h)

## True when the boss calls for its weapon: last phase or kneeling.
func wanted() -> bool:
	return boss != null and is_instance_valid(boss) and (boss.dead or boss.phase >= boss.last_phase())

# ---------------- node ----------------

func _ready() -> void:
	_world = get_parent() as World
	add_to_group(GROUP)
	add_to_group(&"vfx_lights")
	z_index = Darkness.Z + 1
	# Load the art now: a texture first loaded in _draw stays blank on the
	# compatibility renderer (see Chest).
	for k in ["base", "base_open", "item"]:
		_texture(k)

func _hero() -> Player:
	return _world.player if _world and is_instance_valid(_world.player) else null

func _physics_process(dt: float) -> void:
	_anim += dt
	_fly_t += dt
	if boss == null or not is_instance_valid(boss):
		# The boss is gone (finisher over, or the room left): the cache goes too.
		queue_free()
		return
	var p := _hero()
	near = p != null and not p.dead and not taken and in_reach(p.position, position, float(cfg.get("reach", 120.0)))
	if near and not p.scripted and Input.is_action_just_pressed(&"interact"):
		take()
	queue_redraw()

## Light of the cache through the darkness (fire caches glow brighter).
func light_spots() -> Array[Vector4]:
	var out: Array[Vector4] = []
	var lr := float(cfg.get("light_r", 150.0))
	var la := float(cfg.get("light_a", 0.55))
	if wanted() and not taken:
		la = minf(1.0, la + 0.25 + 0.15 * sin(_anim * 4.0))
	out.append(Vector4(position.x, position.y - float(cfg.get("base_h", 120.0)) * 0.5, lr, la))
	return out

# ---------------- drawing ----------------

func _texture(key: String) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	var path := String(cfg.get(key, ""))
	var tx: Texture2D = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null
	_tex[key] = tx
	return tx

func _sprite(key: String, at: Vector2, hgt: float, rot: float = 0.0, a: float = 1.0) -> bool:
	var tx := _texture(key)
	if tx == null or hgt <= 0.0:
		return false
	var s := hgt / maxf(float(tx.get_height()), 1.0)
	var sz := Vector2(tx.get_width(), tx.get_height()) * s
	draw_set_transform(at, rot, Vector2.ONE)
	draw_texture_rect(tx, Rect2(Vector2(-sz.x / 2.0, -sz.y / 2.0), sz), false, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

func _draw() -> void:
	var base_h := float(cfg.get("base_h", 120.0))
	var glow := Color(String(cfg.get("glow", "#ffd27a")))
	var call := wanted() and not taken
	var pulse := 0.5 + 0.5 * sin(_anim * 4.0)
	# Glow under the cache: steady, stronger while the boss calls for it.
	draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.25))
	draw_circle(Vector2.ZERO, 90.0 + (30.0 * pulse if call else 0.0), Color(glow, 0.18 + (0.22 * pulse if call else 0.0)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# The base (chest, fire, reeds); an effigy cache is all item, gone once taken.
	var base_key := "base_open" if taken and _texture("base_open") != null else "base"
	if not (taken and bool(cfg.get("base_is_item", false))):
		if not _sprite(base_key, Vector2(0, -base_h / 2.0), base_h):
			draw_rect(Rect2(-40, -base_h * 0.5, 80, base_h * 0.5), Color("#5a4630"))
	# The item in its place, or flying to the hero's hand.
	var off: Array = cfg.get("item_off", [0, -base_h * 0.6])
	var at := Vector2(float(off[0]), float(off[1]))
	var ih := float(cfg.get("item_h", 60.0))
	var rot := deg_to_rad(float(cfg.get("item_rot", 0.0)))
	var fly := float(cfg.get("fly", 0.45))
	if not taken:
		# A chest hides its item until it is opened.
		if not bool(cfg.get("base_is_item", false)) and String(cfg.get("kind", "")) != "chest":
			var bob := Vector2(0, 3.0 * sin(_anim * 2.0)) if bool(cfg.get("bob", false)) else Vector2.ZERO
			if not _sprite("item", at + bob, ih, rot):
				draw_circle(at, ih * 0.3, glow)
	elif _fly_t < fly:
		var p := _hero()
		var k := clampf(_fly_t / fly, 0.0, 1.0)
		var to := (p.position + Vector2(0, -Player.H * 0.8) - position) if p else at
		var from := at
		if String(cfg.get("kind", "")) == "chest":
			# Out of the open chest first, then to the hand.
			from = Vector2(0, -base_h * 0.4)
		var pos := from.lerp(to, k) + Vector2(0, -80.0 * sin(k * PI))
		_sprite("item", pos, ih * lerpf(1.0, 0.7, k), lerpf(rot, 0.0, k))
		draw_circle(pos, 14.0 + 10.0 * (1.0 - k), Color(glow, 0.5 * (1.0 - k)))
	# A marker over the cache while the boss calls for it.
	var font: Font = ThemeDB.fallback_font
	var top := Vector2(0, -base_h - 30.0 - 6.0 * pulse)
	if call:
		draw_colored_polygon(PackedVector2Array([top + Vector2(-10, -14), top + Vector2(10, -14), top + Vector2(0, 0)]), Color(glow, 0.7 + 0.3 * pulse))
	if near:
		var txt := String(cfg.get("prompt", "[E] Взять"))
		draw_string_outline(font, top + Vector2(-200, -26), txt, HORIZONTAL_ALIGNMENT_CENTER, 400, 24, 6, Color(0, 0, 0, 0.95))
		draw_string(font, top + Vector2(-200, -26), txt, HORIZONTAL_ALIGNMENT_CENTER, 400, 24, Color(1.0, 0.9, 0.6))
