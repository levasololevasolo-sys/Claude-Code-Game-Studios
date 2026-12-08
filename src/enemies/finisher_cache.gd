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
## Seconds the marker still pulses fast (BossFinisher asked without the weapon).
var _ping_t: float = 0.0
var _glow: Node2D
var _ui: Node2D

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
		h.text = Loc.t(line)
		h.life = float(cfg.get("line_time", 3.0))
		h.world = _world
		_world.add_child(h)

## True when the boss calls for its weapon: last phase or kneeling.
func wanted() -> bool:
	return boss != null and is_instance_valid(boss) and (boss.dead or boss.phase >= boss.last_phase())

## Edge arrow to the cache while the kneeling boss waits for its weapon and the
## cache is off screen (OffscreenWarn.GROUP): the point, or null.
func threat_point() -> Variant:
	if taken or boss == null or not is_instance_valid(boss) or not boss.dead:
		return null
	return position + Vector2(0, -_hh() * 0.5)

## Colour of that arrow: the marker's gold.
func threat_color() -> Color:
	return Color(1.0, 0.86, 0.55)

# ---------------- node ----------------

func _ready() -> void:
	_world = get_parent() as World
	add_to_group(GROUP)
	add_to_group(OffscreenWarn.GROUP)
	# The cache is part of the room, behind the hero (z -1):
	# a hero at the fire stands in front of it, never inside the flames (user
	# report 2026-11-28). Its fire glow stays behind him too, lit through the
	# room; only the marker and prompt go over it.
	z_index = -1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_glow = Node2D.new()
	_glow.z_index = 0
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = m
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_ui = Node2D.new()
	_ui.z_as_relative = false
	_ui.z_index = Ward.Z + 2
	_ui.draw.connect(_draw_ui)
	add_child(_ui)
	# Load the art now: a texture first loaded in _draw stays blank on the
	# compatibility renderer (see Chest).
	for k in ["base", "base_open", "item", "extra"]:
		_texture(k)

func _hero() -> Player:
	return _world.player if _world and is_instance_valid(_world.player) else null

func _physics_process(dt: float) -> void:
	_anim += dt
	_fly_t += dt
	_ping_t = maxf(0.0, _ping_t - dt)
	if boss == null or not is_instance_valid(boss):
		# The boss is gone (finisher over, or the room left): the cache goes too.
		queue_free()
		return
	var p := _hero()
	near = p != null and not p.dead and not taken and in_reach(p.position, position, float(cfg.get("reach", 120.0)))
	if near and not p.scripted and Input.is_action_just_pressed(&"interact"):
		take()
	queue_redraw()
	_glow.queue_redraw()
	_ui.queue_redraw()

## The boss was asked for its finisher without the weapon: the marker pulses.
func ping() -> void:
	_ping_t = 1.6

## Drawn height of the hero, world px (the measure of the cache's sizes).
func _hh() -> float:
	var p := _hero()
	return p.drawn_height() if p else 107.0

# ---------------- drawing ----------------

func _texture(key: String) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	var path := String(cfg.get(key, ""))
	var tx: Texture2D = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null
	_tex[key] = tx
	return tx

## Draws `key` with its bottom centre at `at` (local), `hgt` px tall, or false.
func _sprite(key: String, at: Vector2, hgt: float, rot: float = 0.0, a: float = 1.0, flip: bool = false) -> bool:
	var tx := _texture(key)
	if tx == null or hgt <= 0.0:
		return false
	var s := hgt / maxf(float(tx.get_height()), 1.0)
	var sz := Vector2(tx.get_width(), tx.get_height()) * s
	draw_set_transform(at, rot, Vector2(-1.0 if flip else 1.0, 1.0))
	draw_texture_rect(tx, Rect2(Vector2(-sz.x / 2.0, -sz.y), sz), false, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

func _draw() -> void:
	var hh := _hh()
	var flip := boss != null and is_instance_valid(boss) and boss.position.x < position.x
	# A second piece beside the cache (Морена's ritual fire next to her effigy).
	if cfg.has("extra"):
		var ex: Array = cfg.get("extra_at", [hh * 0.5, 0])
		_sprite("extra", Vector2(float(ex[0]), float(ex[1])), hh * float(cfg.get("extra_h_k", 0.6)))
	# The base (chest, fire, reeds); an effigy cache is all item, gone once taken.
	var base_key := "base_open" if taken and _texture("base_open") != null else "base"
	var base_h := hh * float(cfg.get("base_h_k", 0.6))
	if not (taken and bool(cfg.get("base_is_item", false))):
		_sprite(base_key, Vector2.ZERO, base_h, 0.0, 1.0, flip and bool(cfg.get("flip", false)))
	var off: Array = cfg.get("item_at", [0, -0.5])
	var at := Vector2(float(off[0]) * hh, float(off[1]) * hh)
	var ih := hh * float(cfg.get("item_h_k", 0.15))
	var rot := deg_to_rad(float(cfg.get("item_rot", 0.0)))
	if not taken:
		# In its place (a chest keeps it inside until opened).
		if not bool(cfg.get("base_is_item", false)) and String(cfg.get("kind", "")) != "chest":
			var sway := deg_to_rad(4.0) * sin(_anim * 1.7) if bool(cfg.get("sway", false)) else 0.0
			_sprite("item", at + Vector2(0, ih * 0.5), ih, rot + sway)
	elif _fly_t < 0.35:
		# Into the hero's fist, quickly, then out of sight (he carries it).
		var p := _hero()
		var k := clampf(_fly_t / 0.35, 0.0, 1.0)
		var from := Vector2(0, -base_h * 0.45) if String(cfg.get("kind", "")) == "chest" else at
		var to := (p.position + p.weapon_hand() - position) if p else from
		var pos := from.lerp(to, k * k) + Vector2(0, -hh * 0.15 * sin(k * PI))
		_sprite("item", pos + Vector2(0, ih * 0.5), ih * lerpf(1.0, 0.8, k), lerpf(rot, 0.0, k))

## Fire of a fire cache, and the open chest's spill of light (additive).
func _draw_glow() -> void:
	var hh := _hh()
	var d := Atmosphere.dot()
	var fl := 0.85 + 0.15 * sin(_anim * 13.0) + 0.05 * sin(_anim * 29.0)
	# a fire cache with a cold picture (Яга's oven) goes out once the brand is taken
	if float(cfg.get("light_a", 0.0)) > 0.0 and not (taken and _texture("base_open") != null):
		var c := Color(String(cfg.get("glow", "#ff9a3a")))
		var f := Vector2(float(cfg.get("light_dx", 0.0)), -hh * float(cfg.get("light_y_k", 0.22)))
		var r := hh * 0.22 * fl
		_glow.draw_texture_rect(d, Rect2(f - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(c, 0.22))
	# The weapon shines while the kneeling boss waits for it.
	if not taken and boss != null and is_instance_valid(boss) and boss.dead:
		var off: Array = cfg.get("item_at", [0, -0.5])
		var ic := Vector2(float(off[0]) * hh, float(off[1]) * hh)
		var pr := hh * (0.3 + 0.06 * sin(_anim * 4.0))
		_glow.draw_texture_rect(d, Rect2(ic - Vector2(pr, pr), Vector2(pr, pr) * 2.0), false, Color(1.0, 0.86, 0.55, 0.7))
	if taken and String(cfg.get("kind", "")) == "chest" and _fly_t < 1.0:
		var k := 1.0 - _fly_t
		var r2 := hh * 0.25
		_glow.draw_texture_rect(d, Rect2(Vector2(0, -hh * 0.35) - Vector2(r2, r2), Vector2(r2, r2) * 2.0), false, Color(Color(String(cfg.get("glow", "#e8c070"))), 0.35 * k))

## Where the marker and the prompt sit, in this node's own space (its
## children _ui and _glow draw there, so no `position` is added: the prompt
## of a cache at x 330 once landed at x 660 under the floor, off screen).
func prompt_point() -> Vector2:
	return Vector2(0, -_hh() * float(cfg.get("base_h_k", 0.6)) - 26.0)

## The marker while the boss calls for its weapon, and the prompt.
func _draw_ui() -> void:
	var hh := _hh()
	var font: Font = UiFont.get_font()
	var top := prompt_point()
	var pulse := 0.5 + 0.5 * sin(_anim * (9.0 if _ping_t > 0.0 else 4.0))
	if wanted() and not taken:
		var a := 0.45 + 0.35 * pulse + (0.2 if _ping_t > 0.0 else 0.0)
		var tp := top + Vector2(0, -6.0 * pulse)
		var mk := 1.8 if boss.dead else 1.0
		PaintFx.colored_polygon(_ui, PackedVector2Array([tp + Vector2(-9, -13) * mk, tp + Vector2(9, -13) * mk, tp + Vector2(0, 2)]), Color(0, 0, 0, a * 0.7))
		PaintFx.colored_polygon(_ui, PackedVector2Array([tp + Vector2(-7, -10) * mk, tp + Vector2(7, -10) * mk, tp]), Color(1.0, 0.86, 0.55, a))
	if near:
		var txt := String(cfg.get("prompt", "[E] Взять"))
		_ui.draw_string_outline(font, top + Vector2(-200, -22), Loc.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 400, UiFont.px(22), 6, Color(0, 0, 0, 0.95))
		_ui.draw_string(font, top + Vector2(-200, -22), Loc.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 400, UiFont.px(22), Color(1.0, 0.9, 0.6))
