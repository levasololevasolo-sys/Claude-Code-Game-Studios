## Hand-drawn enemy skin (art bible style of the drawn hero): sheets from
## tools/asset-pipeline/enemies2d/build.py, listed in the registry
## assets/art/sprites/enemies_drawn/enemies_drawn.json. Attached by ArtSlice to
## any enemy whose kind has drawn art while `navi/art/enemy_art` is "drawn"
## (the default; the legacy Blender EnemySprite / CrawlerSprite path is gone, redesign Т-13).
## Maps the enemy state machine to animations through the registry "states"
## map; sets Enemy.art_skin so the kind's _draw() paints only the overlay.
## Reads the enemy, never writes gameplay state: hit boxes are unchanged.
## Cut limbs: one-armed / headless sheet variants, and the flying LimbPart gets
## the real cut-out sprite (limb_severed signal).
class_name DrawnEnemyVisual
extends Node2D

const ROOT: String = "res://assets/art/sprites/enemies_drawn/"
const REGISTRY: String = ROOT + "enemies_drawn.json"
const HURT_TIME: float = 0.22
## |vel.x| above which the "moving" sheet of a state is shown, px/s.
const MOVING_SPEED: float = 5.0
## Pale ice look of Мара's ice copies (bestiary §3.4), on any drawn kind.
## Outline + back-light shader shared with the hero sprite.
const RIM_SHADER: String = "res://assets/shaders/enemy_rim.gdshader"
const ICE_COPY_SHADER: String = "res://assets/shaders/ice_copy.gdshader"

static var _reg: Dictionary = {}

## The enemy shown and its kind id. Set before adding to the tree.
var enemy: Enemy
var kind: String = ""
var _meta: Dictionary = {}
var _tex: Dictionary = {}
var _sprite: Sprite2D
## Outline + back-light copy over the room (Ward.Z + 2; visuals.json enemy_rim).
var _rim: Sprite2D
var _rim_mat: ShaderMaterial
var _cur: String = ""
var _frame_f: float = 0.0
var _hurt_t: float = 0.0
var _last_flash: float = 0.0
var _prev_st: String = ""
## One-shot animation playing after a state (the thrower's throw), "" = none.
var _oneshot: String = ""
## Script kind behind `kind` (a reskin's base; else `kind` itself).
var _base: String = ""
## Kind whose sheets are shown (sheet_kind: `kind`, or its base for a Navi kind).
var _sheet: String = ""
## Boss intro one-shot (registry "intro") already started.
var _intro_done: bool = false


## The registry (loaded once): every enemies_drawn*.json in ROOT, kinds merged.
static func registry() -> Dictionary:
	if _reg.is_empty():
		var files := Array(DirAccess.get_files_at(ROOT)).filter(func(f: String) -> bool:
			return f.begins_with("enemies_drawn") and f.ends_with(".json"))
		files.sort()
		for f: String in files:
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + f))
			if not d is Dictionary:
				continue
			if _reg.is_empty():
				_reg = d
			else:
				(_reg.get_or_add("kinds", {}) as Dictionary).merge((d as Dictionary).get("kinds", {}))
	return _reg


## Enemy art mode: project setting navi/art/enemy_art ("drawn" | "sprite"),
## `-- --enemy-art=...` overrides it.
static func art_mode(args: PackedStringArray) -> String:
	var m := String(ProjectSettings.get_setting("navi/art/enemy_art", "drawn"))
	for a in args:
		if a.begins_with("--enemy-art="):
			m = a.trim_prefix("--enemy-art=")
	return m


## True when the kind has drawn sheets (its own, or its base kind's: sheet_kind).
static func has_kind(kind_id: String) -> bool:
	return sheet_kind(kind_id) != ""


## Kind whose sheets draw `kind_id`: itself when it has its own, else the base
## kind of its enemies.json row when that one has sheets (a Витки Нави kind
## before its art: recoloured, NaviKindLook on top), else "".
static func sheet_kind(kind_id: String) -> String:
	var kinds: Dictionary = registry().get("kinds", {})
	if kinds.has(kind_id):
		return kind_id
	var b := EnemyRoster.base_of(kind_id, Tune.table("enemies"))
	return b if b != kind_id and kinds.has(b) else ""


## Sheet for a state. Pure (tested): returns {anim, k_stat, variant}.
## states: the kind's registry map; anims: its anims; part: death_severed.
static func choose(states: Dictionary, anims: Dictionary, st: String, dead: bool, hurt_t: float, moving: bool,
		winding: bool, part: String, arm_off: bool, head_off: bool, oneshot: String) -> Dictionary:
	var anim := "idle"
	var k_stat := ""
	if dead:
		anim = "death"
		var p := part
		if p == "":
			p = "head" if head_off else ("arm" if arm_off else "")
		if p != "" and anims.has("death_sever_" + p):
			anim = "death_sever_" + p
		return { "anim": anim, "k_stat": "", "variant": "" }
	if oneshot != "" and anims.has(oneshot):
		anim = oneshot
	else:
		var e: Dictionary = states.get(st, {})
		if e.is_empty() and (st.begins_with("nv_") or st.begins_with("ng_")):
			e = states.get("nv_w", {})  # an unmapped Navi / NG+ stage reads as the stage wind-up, not idle
		anim = String(e.get("anim", "idle"))
		k_stat = String(e.get("k", ""))
		if moving and e.has("moving"):
			anim = String(e.moving)
		if hurt_t > 0.0 and not winding and k_stat == "" and anims.has("hurt") and anim in ["idle", "move"]:
			anim = "hurt"
	if not anims.has(anim):
		anim = "idle"
		k_stat = ""
	var vars: Array = (anims[anim] as Dictionary).get("variants", []) if anims.has(anim) else []
	var variant := ""
	if head_off and vars.has("nohead"):
		variant = "nohead"
	elif arm_off and vars.has("noarm"):
		variant = "noarm"
	return { "anim": anim, "k_stat": k_stat, "variant": variant }


func _ready() -> void:
	_sheet = sheet_kind(kind)
	if _sheet == "":
		_sheet = kind
	_meta = (registry().get("kinds", {}) as Dictionary).get(_sheet, {})
	_base = EnemyRoster.base_of(kind, Tune.table("enemies"))
	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var origin: Array = _meta.get("origin", [0, 0])
	_sprite.offset = -Vector2(float(origin[0]), float(origin[1]))
	_sprite.scale = Vector2.ONE / maxf(float(registry().get("px_per_world", 1.5)), 0.01) * (enemy.vis_scale if enemy else 1.0)
	add_child(_sprite)
	_make_rim()
	_navi_look()
	if enemy:
		enemy.art_skin = true
		enemy.queue_redraw()
		enemy.limb_severed.connect(_on_limb_severed)
		if _meta.has("block"):
			enemy.damaged.connect(_on_damaged)
		enemy.damaged.connect(_on_hit_react)
		_prev_st = enemy.st
	_show("idle")
	_ice_look()


func _make_rim() -> void:
	var rim: Dictionary = Tune.table("visuals").get("enemy_rim", {})
	if rim.is_empty() or not ResourceLoader.exists(RIM_SHADER):
		return
	_rim = Sprite2D.new()
	_rim.name = "Rim"
	_rim.centered = false
	_rim.offset = _sprite.offset
	_rim.scale = _sprite.scale
	_rim.z_as_relative = false
	_rim.z_index = Ward.Z + 2  # CD-3: z 52, over the room
	_rim_mat = ShaderMaterial.new()
	_rim_mat.shader = load(RIM_SHADER) as Shader
	_rim_mat.set_shader_parameter("rim_col", Color(String(rim.get("col", "#b8e0c4"))))
	_rim_mat.set_shader_parameter("rim_alpha", float(rim.get("alpha", 0.5)))
	_rim_mat.set_shader_parameter("width", float(rim.get("width", 5.0)) * 0.6)
	_rim_mat.set_shader_parameter("back_col", Color(String(rim.get("back", "#e8f4c8"))))
	_rim_mat.set_shader_parameter("back_alpha", float(rim.get("back_alpha", 0.55)))
	_rim_mat.set_shader_parameter("emit", float(rim.get("emit", 0.0)))
	_rim.material = _rim_mat
	_rim.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_rim)


## Rim colours while winding up (fix-plan P1-2 (3)): the threat colour of the
## settings, thick and opaque; white in the last windup_blink s. Pure.
static func threat_rim(winding: bool, last: bool, threat: Color, rest: Color, rest_alpha: float, rest_w: float) -> Dictionary:
	if not winding:
		return { "col": rest, "alpha": rest_alpha, "width": rest_w }
	var mult := 1.8
	if GameSettings.hc_windups_on:  # «Контрастные замахи» (И-10)
		mult = float((GameSettings.access_table().get("hc_windup", {}) as Dictionary).get("rim_mult", 3.0))
	return { "col": Color(1.0, 0.97, 0.92) if last else threat, "alpha": 1.0, "width": rest_w * mult }

## CD-3 silhouette rule, the rim at rest by light: "lit" = the plain rim (ink
## outline + back light); "dark" = a veiled enemy (Лихо in the Навь, the snow
## veil) outside the ward: a thin
## outline in the location edge colour at edge_a; "nav" = an unrevealed Навий
## outside light: no rim at all, only the eyes (emit) read. Pure.
static func light_rim(state: String, rest: Dictionary, edge: Color, edge_a: float) -> Dictionary:
	match state:
		"dark":
			return { "col": edge, "alpha": edge_a, "width": float(rest.width), "back": 0.0 }
		"nav":
			return { "col": rest.col, "alpha": 0.0, "width": float(rest.width), "back": 0.0 }
	return { "col": rest.col, "alpha": float(rest.alpha), "width": float(rest.width), "back": float(rest.back) }

## "lit", "dark" or "nav" for the shown enemy now (see light_rim).
func light_state() -> String:
	if enemy == null or enemy.world == null:
		return "lit"
	if enemy.is_nav() and not enemy.revealed():
		return "nav"
	return "lit" if enemy.in_light() else "dark"

var _rim_rest: Dictionary = {}
var _rim_was: String = ""

func _threat_rim(winding: bool, last: bool) -> void:
	if _rim_rest.is_empty():
		_rim_rest = { "col": _rim_mat.get_shader_parameter("rim_col"), "alpha": _rim_mat.get_shader_parameter("rim_alpha"),
			"width": _rim_mat.get_shader_parameter("width"), "back": _rim_mat.get_shader_parameter("back_alpha") }
	var ls := light_state()
	var key := "%s%s%s%s%s" % [winding, last, GameSettings.threat(), GameSettings.hc_windups_on, ls]
	if key == _rim_was:
		return
	_rim_was = key
	var edge: Color = enemy.world.ward.edge if enemy and enemy.world and enemy.world.ward else Color("#8fa0d8")
	var edge_a := float(enemy.world.nav_light.cfg.get("veil_edge_a", 0.6)) if enemy and enemy.world and enemy.world.nav_light else 0.6
	var rest := light_rim(ls, _rim_rest, edge, edge_a)
	var r := threat_rim(winding, last, GameSettings.threat(), rest.col, float(rest.alpha), float(rest.width))
	_rim_mat.set_shader_parameter("rim_col", r.col)
	_rim_mat.set_shader_parameter("rim_alpha", r.alpha)
	_rim_mat.set_shader_parameter("width", r.width)
	_rim_mat.set_shader_parameter("back_alpha", float(rest.back) if not winding else float(_rim_rest.back))

func _exit_tree() -> void:
	if enemy and is_instance_valid(enemy):
		enemy.art_skin = false


func _show(key: String) -> void:
	if key == _cur:
		return
	if not _tex.has(key):
		var path := ROOT + "%s/%s_%s.png" % [_sheet, _sheet, key]
		if not ResourceLoader.exists(path):
			return
		_tex[key] = load(path) as Texture2D
	var anim := key.trim_suffix("_noarm").trim_suffix("_nohead").trim_suffix("_rage")
	var a: Dictionary = (_meta.get("anims", {}) as Dictionary).get(anim, {})
	_cur = key
	_frame_f = 0.0
	_sprite.texture = _tex[key]
	_sprite.hframes = int(a.get("cols", 1))
	_sprite.vframes = int(a.get("rows", 1))
	_sprite.frame = 0
	if _rim:
		_rim.texture = _sprite.texture
		_rim.hframes = _sprite.hframes
		_rim.vframes = _sprite.vframes


func _process(dt: float) -> void:
	if enemy == null or _meta.is_empty() or enemy.dormant:
		return
	var anims: Dictionary = _meta.get("anims", {})
	var states: Dictionary = _meta.get("states", {})
	var bloat := enemy as Bloat
	if bloat and bloat.exploded:
		# The burst sheet once, then the bloat's own blast flash (its _draw()).
		if _oneshot != "explode":
			_oneshot = "explode"
			_show("explode")
		_advance(dt, anims.get("explode", {}), -1.0)
		if _sprite.frame >= int((anims.get("explode", {}) as Dictionary).get("frames", 1)) - 1 and _frame_f > 1.0:
			visible = false
		return
	if enemy.flash > _last_flash:
		_hurt_t = HURT_TIME
	_last_flash = enemy.flash
	_hurt_t -= dt
	var est := enemy.skin_st()
	if est != _prev_st:
		var after := String((states.get(_prev_st, {}) as Dictionary).get("after", ""))
		_oneshot = after if after != "" and not enemy.dead else ""
		_prev_st = est
	# Boss intro (registry "intro"): played once when the boss says its intro line.
	if _meta.has("intro") and not _intro_done and enemy is LairBoss and (enemy as LairBoss).introduced:
		_intro_done = true
		if est == "idle":
			_oneshot = String(_meta.intro)
	var pick := choose(states, anims, est, enemy.dead, _hurt_t, absf(enemy.vel.x) > MOVING_SPEED,
		enemy.is_winding(), enemy.death_severed, enemy.arm_off, enemy.head_off, _oneshot)
	var anim := String(pick.anim)
	if String(pick.variant) == "" and rage_variant(anims, anim, (enemy as LairBoss).phase if enemy is LairBoss else 1):
		pick.variant = "rage"
	if bloat and (enemy.st == "swell" or bloat.death_t >= 0.0) and anims.has("inflate"):
		anim = "inflate"
	var key := anim + ("_" + String(pick.variant) if String(pick.variant) != "" else "")
	_show(key)
	var k := -1.0
	if bloat and bloat.death_t >= 0.0:
		k = clampf(1.0 - bloat.death_t / maxf(enemy.stat("death_fuse"), 0.001), 0.0, 1.0)
	elif enemy.dead and enemy is LairBoss and (enemy as LairBoss).death_k() >= 0.0:
		# Kneeling boss (BossFinisher): the finisher drives the death sheet.
		k = (enemy as LairBoss).death_k()
	elif String(pick.k_stat) != "" and enemy.stats.has(String(pick.k_stat)):
		k = clampf(1.0 - enemy.t / maxf(enemy.stat(String(pick.k_stat)), 0.001), 0.0, 1.0)
	var a: Dictionary = anims.get(anim, {})
	var done := _advance(dt, a, k)
	if done and _oneshot == anim:
		_oneshot = ""
	# The squash holds through hit-stop (the classic freeze-frame), then plays out.
	if not (enemy.world and enemy.world.hitstop > 0.0):
		_react_t += dt
	var r := EnemyFeel.hit_react(_react_t, float(_react.get("time", 0.0)), float(_react.get("squash", 0.0)), float(_react.get("push", 0.0)))
	scale = Vector2(float(enemy.face) * r.x, r.y)
	position.x = r.z * _react_dir
	if _rim:
		_rim.frame = _sprite.frame
		# A killed bloat keeps its rim through the delayed blast: it still threatens.
		var fuse := bloat != null and not bloat.exploded
		_rim_mat.set_shader_parameter("fade", 0.0 if enemy.dead and not fuse else 1.0)
		_threat_rim(enemy.is_winding() and (not enemy.dead or fuse), enemy.t <= Tune.f("windup_blink"))
	modulate = windup_tint(enemy.flash > 0.0, enemy.is_winding(), enemy.t, Tune.f("windup_blink"))
	_ice_look()
	if _base == "vodyanitsa":
		queue_redraw()


## True when the boss look of phase 2 applies: the anim has a "rage" variant
## (build_bosses.py) and `phase` (LairBoss.phase, 1 for other enemies) >= 2. Pure (tested).
static func rage_variant(anims: Dictionary, anim: String, phase: int) -> bool:
	if phase < 2 or not anims.has(anim):
		return false
	return ((anims[anim] as Dictionary).get("variants", []) as Array).has("rage")


## Paints one frame of `anim` (progress k in [0, 1]) onto `cv` with the feet at
## `at` (cv's space), mirrored by `flip`, tinted `mod`: Морена's ice double.
## False when the kind has no such sheet (the caller draws its code shape).
func draw_frame(cv: CanvasItem, anim: String, k: float, at: Vector2, flip: int, mod: Color) -> bool:
	var a: Dictionary = (_meta.get("anims", {}) as Dictionary).get(anim, {})
	if a.is_empty():
		return false
	if not _tex.has(anim):
		var path := ROOT + "%s/%s_%s.png" % [_sheet, _sheet, anim]
		if not ResourceLoader.exists(path):
			return false
		_tex[anim] = load(path) as Texture2D
	var cell: Array = _meta.get("cell", [0, 0])
	var n := maxi(1, int(a.get("frames", 1)))
	var cols := maxi(1, int(a.get("cols", 1)))
	var f := HeroSprite.frame_for_progress(clampf(k, 0.0, 1.0), n)
	var src := Rect2(float(f % cols) * float(cell[0]), float(f / cols) * float(cell[1]), float(cell[0]), float(cell[1]))
	var s := 1.0 / maxf(float(registry().get("px_per_world", 1.5)), 0.01)
	var origin: Array = _meta.get("origin", [0, 0])
	cv.draw_set_transform(at, 0.0, Vector2(float(flip) * s, s))
	cv.draw_texture_rect_region(_tex[anim], Rect2(-Vector2(float(origin[0]), float(origin[1])), src.size), src, mod)
	cv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true


## Ice copy of Мара: the pale ice shader on the sprite (once), hit flash through it.
func _ice_look() -> void:
	if enemy == null or not enemy.ice_copy:
		return
	if _sprite.material == null and ResourceLoader.exists(ICE_COPY_SHADER):
		var m := ShaderMaterial.new()
		m.shader = load(ICE_COPY_SHADER) as Shader
		_sprite.material = m
	if _sprite.material is ShaderMaterial:
		(_sprite.material as ShaderMaterial).set_shader_parameter("flash", 0.7 if enemy.flash > 0.0 else 0.0)


## Advances the frame (by progress k >= 0, or by time); true when a one-shot ended.
func _advance(dt: float, a: Dictionary, k: float) -> bool:
	var n := maxi(1, int(a.get("frames", 1)))
	if k >= 0.0:
		_sprite.frame = HeroSprite.frame_for_progress(k, n)
		return false
	_frame_f += dt * float(a.get("fps", 8))
	var fi := int(_frame_f)
	if bool(a.get("loop", false)):
		_sprite.frame = fi % n
		return false
	_sprite.frame = mini(fi, n - 1)
	return fi >= n


## Song reach ring of the Водяница (the code-drawn telegraph of the ward song).
func _draw() -> void:
	if enemy == null or _base != "vodyanitsa" or enemy.st != "song" or enemy.dead:
		return
	var ring := Color(String(enemy.stats.get("ring", "#b6e36b")))
	var k := 1.0 - clampf(enemy.t / maxf(enemy.stat("song"), 0.01), 0.0, 1.0)
	var c := enemy.center() - enemy.position
	draw_arc(c, enemy.stat("song_r"), 0, TAU, 48, Color(ring, 0.25), 2.0)
	draw_arc(c, enemy.stat("song_r") * k, 0, TAU, 40, Color(ring, 0.6 * (1.0 - k)), 3.0)


## Effect sprite of a kind (registry "fx": the spirit's puddle, the wave spike,
## the frost needle): {tex: Texture2D, origin: Vector2, frames: int, scale: float},
## or {} when the kind has none or the drawn enemy art is off.
static func fx(kind_id: String, fx_name: String) -> Dictionary:
	if art_mode(OS.get_cmdline_user_args()) != "drawn":
		return {}
	var m: Dictionary = ((registry().get("kinds", {}) as Dictionary).get(kind_id, {}) as Dictionary).get("fx", {})
	var e: Dictionary = m.get(fx_name, {})
	var path := ROOT + "%s/%s" % [kind_id, String(e.get("file", ""))]
	if e.is_empty() or not ResourceLoader.exists(path):
		return {}
	var o: Array = e.get("origin", [0, 0])
	return { "tex": load(path) as Texture2D, "origin": Vector2(float(o[0]), float(o[1])),
		"frames": int(e.get("frames", 1)), "scale": 1.0 / maxf(float(registry().get("px_per_world", 1.5)), 0.01) }


## Cut-out part sprite for the flying piece (or null).
func part_texture(limb: String) -> Texture2D:
	var p: Dictionary = (_meta.get("parts", {}) as Dictionary).get(limb, {})
	if p.is_empty():
		return null
	var path := ROOT + "%s/%s" % [_sheet, String(p.file)]
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _on_limb_severed(_e: Enemy, limb: String) -> void:
	var part := enemy.last_part
	if part == null or not is_instance_valid(part) or part.limb != limb:
		return
	var tex := part_texture(limb)
	if tex == null:
		return
	var p: Dictionary = (_meta.get("parts", {}) as Dictionary)[limb]
	var pv: Array = p.get("pivot", [0, 0])
	var pivot := Vector2(float(pv[0]), float(pv[1]))
	if limb == "head":
		# The head part flies about its centre (LimbPart puts the origin there).
		pivot = tex.get_size() * 0.5
	part.use_sprite(tex, pivot, enemy.vis_scale / maxf(float(registry().get("px_per_world", 1.5)), 0.01), enemy.face)


## Hit reaction now playing (А-3 lite): visuals.json "hit_react" scaled for
## this blow ({} = none), seconds since it began, recoil direction (+1 = right).
var _react: Dictionary = {}
var _react_t: float = 99.0
var _react_dir: float = 0.0

## Starts the squash-and-recoil of a landed blow (visuals.json "hit_react":
## time, squash, push px; heavy_mult for finishers and crits, boss_mult for
## bosses). Ticks (burn, bleed) and fully blocked hits do not react.
func _on_hit_react(_e: Enemy, amount: float, hit: Hit) -> void:
	if hit == null or enemy.dead or hit.kind == Hit.Kind.TICK or amount <= 0.01:
		return
	var cfg: Dictionary = Tune.table("visuals").get("hit_react", {})
	if cfg.is_empty():
		return
	var k := float(cfg.get("heavy_mult", 1.5)) if hit.finisher or bool(hit.mods.get("crit", false)) else 1.0
	if enemy.boss:
		k *= float(cfg.get("boss_mult", 0.35))
	_react = { "time": float(cfg.get("time", 0.2)), "squash": float(cfg.get("squash", 0.2)) * k, "push": float(cfg.get("push", 8.0)) * k }
	_react_t = 0.0
	_react_dir = signf(enemy.position.x - hit.from_x) if enemy.position.x != hit.from_x else -float(enemy.face)

## Front shield took the hit (registry "block", the shield-bearer): the block one-shot.
func _on_damaged(_e: Enemy, _amount: float, hit: Hit) -> void:
	if hit == null or enemy.dead or enemy.is_winding() or not DamageRules.shield_blocks(hit, enemy.hit_view()):
		return
	_oneshot = String(_meta.block)
	_cur = ""

## Colour of the body (review P1-2, telegraphs): white on a hit flash; a light
## warm cast through a wind-up (the threat rim carries the warning, a full red
## body hid the painting: visual audit 2026-12-02) and a white blink in its
## last `blink` s, so the moment to dodge reads on the body itself. Pure.
## The wind-up cast of the body before the last blink.
const WINDUP_TINT: Color = Color(1.18, 0.96, 0.9)

static func windup_tint(flash: bool, winding: bool, left: float, blink: float) -> Color:
	if flash:
		return Color(2.2, 2.2, 2.2)
	if winding:
		return Color(2.4, 2.3, 2.2) if left <= blink else WINDUP_TINT
	return Color.WHITE



## A kind drawn on its base kind's sheets (a Витки Нави kind before its own art,
## navi-turns.md §3.4): the sheet recoloured to the kind's row colours, stretched
## to its size (row w/h over the base's), lifted by look.lift, and a NaviKindLook
## child drawing its silhouette feature over it.
func _navi_look() -> void:
	if _sheet == kind:
		return
	var table := Tune.table("enemies")
	var row: Dictionary = table.get(kind, {})
	var brow: Dictionary = table.get(_sheet, {})
	var m := NaviKindLook.recolour_material(row)
	if m:
		_sprite.material = m
	var k := NaviKindLook.size_k(row, brow)
	var lift := NaviKindLook.lift_of(row.get("look", {}) if row.get("look") is Dictionary else {})
	_sprite.scale *= k
	_sprite.position.y = -lift
	if _rim:
		_rim.scale = _sprite.scale
		_rim.position = _sprite.position
	var nl := NaviKindLook.new()
	nl.name = "NaviLook"
	nl.enemy = enemy
	nl.look = NaviKindLook.look_of(kind, table)
	add_child(nl)
