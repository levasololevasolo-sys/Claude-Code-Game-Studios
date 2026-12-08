## Pre-rendered hero (art slice, design/art/visual-upgrade-plan.md): sprite sheets
## rendered from a 3D model in Blender (tools/asset-pipeline/blender/build_hero.py)
## with a normal map per sheet, shown as one Sprite2D whose texture is a
## CanvasTexture, so Godot's 2D lights (the amulet PointLight2D) shade it.
## A drop-in alternative to HeroVisual, picked by `-- --hero-art=sprite` or the
## project setting `navi/art/hero_art = "sprite"` (Player.visual_scene_path()).
## Reads the Player's state every frame and never writes it; the animation choice
## is HeroVisual.choose(HeroVisual.state_of()), so both visuals agree. Attack,
## roll and dash frames are picked by the move's progress (k), like the rig.
class_name HeroSprite
extends Node2D

const SHEET_DIR: String = "res://assets/art/sprites/hero/"
const SHEETS_JSON: String = "res://assets/art/sprites/hero/hero_sheets.json"
const V2_JSON: String = "res://assets/art/sprites/hero_v2/hero_v2_sheets.json"
const V2_DIR: String = "res://assets/art/sprites/hero_v2/"
## Sheets the redrawn look must have before it replaces the old one (the same
## list as REQUIRED in tools/asset-pipeline/hero_v2/poses.py).
const V2_REQUIRED: Array[String] = ["idle", "run", "jump", "fall", "roll", "dash", "strike_1", "strike_2",
	"strike_3", "strike_up", "strike_down", "hurt", "death", "flare", "parry"]
const GLOW_COLOR: Color = Color("#FFC94A")
const HURT_TIME: float = 0.2
const FLASH_TIME: float = 1.0 / 30.0
## Run cycle length at full speed and the Player's run phase divisor (as HeroVisual).
const RUN_CYCLE_S: float = 0.5
const RUN_PH_DIV: float = 26.0
## Amulet position in the sheet cell (2x px), measured on the idle frames.
const AMULET_PX: Vector2 = Vector2(256, 238)

## Hero height on a 1080p screen, px (bible §5.1: 160).
@export var height_px: float = 160.0
## Sheet metadata and folder. A "%d" in sheet_dir is the armour tier (1..5):
## the drawn hero (tools/asset-pipeline/hero2d) has one sheet set per tier.
@export var sheets_json: String = SHEETS_JSON
@export var sheet_dir: String = SHEET_DIR
## The sheets have *_n.png normal maps (the 3D render) or not (the drawn hero).
@export var has_normals: bool = true
## The weapon is part of the rendered frames: Player skips its procedural blade.
## False for the drawn hero: Player draws the weapon at hand_point().
@export var bakes_weapon: bool = true
## The redrawn hero (design/art/hero-v2-order.md): one look in every sheet,
## built by tools/asset-pipeline/hero_v2/build_look.py. Used instead of the
## tier sheets once its metadata says the set is complete (use_v2()), so the
## hero never changes look between animations (owner report 2026-11-30).
@export var v2_json: String = V2_JSON
@export var v2_dir: String = V2_DIR
## Amulet light strength multiplier: the drawn sheets have no normal maps, so a
## full-strength light washes the whole flat-lit body out.
@export var light_k: float = 1.0
## The hero shown. Set before adding to the tree.
var player: Player
## Armour tier shown (1..5) when sheet_dir has a "%d"; the highest tier of any
## dressed part (set_tier), or `-- --hero-tier=N`.
var tier: int = 1
## True when the redrawn look (v2) is shown.
var look_v2: bool = false
var _part_tiers: Dictionary = {}

var _meta: Dictionary = {}
## hero_sheets metadata as loaded, before the look's whole-frame overrides.
var _base_meta: Dictionary = {}
var _tex: Dictionary = {}
var _sprite: Sprite2D
var _light: PointLight2D
var _cur: String = ""
var _frame_f: float = 0.0
var _hurt_t: float = 0.0
var _flash_t: float = 0.0
var _scale: float = 0.5
var _origin: Vector2 = Vector2.ZERO
## Outline + warm back light above the room layer (fix-plan P1-2 (1): the hero is
## the most readable thing on screen). visuals.json "hero_rim" overrides RIM.
var _rim: Sprite2D
## The near fist drawn over the weapon (hero_<anim>_fist.png, navart/hero.py
## render_fist): a child of the Player, in front of its weapon drawing, so the
## grip sits in the hand (developer report 2026-11-28). Null without sheets.
var _fist: Sprite2D
var _fist_tex: Dictionary = {}
const RIM: Dictionary = { "col": "#0e0a08", "alpha": 0.95, "width": 5.0, "back": "#ffd9a0", "back_alpha": 0.5 }


func _ready() -> void:
	var v2: Dictionary = load_meta(v2_json) if FileAccess.file_exists(v2_json) else {}
	look_v2 = use_v2(v2, OS.get_cmdline_user_args())
	if look_v2:
		_base_meta = v2
		sheets_json = v2_json
		sheet_dir = v2_dir
		has_normals = false
	else:
		_base_meta = load_meta(sheets_json)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hero-tier=") and not look_v2:
			tier = clampi(int(a.trim_prefix("--hero-tier=")), 1, 5)
	_meta = _base_meta if look_v2 else tier_meta(_base_meta, _frames_rows(), tier)
	_sprite = $Sprite
	_light = $AmuletLight
	var zoom := Tune.f("camera_zoom") if Tune.data.has("camera_zoom") else 1.0
	_scale = height_px / zoom / float(_meta.get("height_px", 320))
	var origin: Array = _meta.get("origin", [230, 452])
	_origin = Vector2(float(origin[0]), float(origin[1]))
	_sprite.centered = false
	_sprite.offset = -Vector2(float(origin[0]), float(origin[1]))
	_sprite.scale = Vector2.ONE * _scale
	_light.position = (AMULET_PX - Vector2(float(origin[0]), float(origin[1]))) * _scale
	_make_rim()
	if player:
		player.hurt_taken.connect(_on_hurt)
		player.parry_succeeded.connect(_on_parry_succeeded)
	_show("idle")


## The rim copy of the sprite (enemy_rim.gdshader), drawn just above the room layer.
func _make_rim() -> void:
	if not ResourceLoader.exists(DrawnEnemyVisual.RIM_SHADER):
		return
	var cfg := RIM.duplicate()
	cfg.merge(Tune.table("visuals").get("hero_rim", {}) if Tune.table("visuals").get("hero_rim") is Dictionary else {}, true)
	_rim = Sprite2D.new()
	_rim.name = "Rim"
	_rim.centered = false
	_rim.offset = _sprite.offset
	_rim.scale = _sprite.scale
	_rim.z_as_relative = false
	_rim.z_index = Ward.Z + 1
	var m := ShaderMaterial.new()
	m.shader = load(DrawnEnemyVisual.RIM_SHADER) as Shader
	m.set_shader_parameter("rim_col", Color(String(cfg.col)))
	m.set_shader_parameter("rim_alpha", float(cfg.alpha))
	m.set_shader_parameter("width", float(cfg.width))
	m.set_shader_parameter("back_col", Color(String(cfg.back)))
	m.set_shader_parameter("back_alpha", float(cfg.back_alpha))
	_rim.material = m
	_rim.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_rim)


## The fist overlay, when the sheets have one and the Player draws the weapon;
## the Player adds it as its own child (in front of its weapon drawing).
func make_fist() -> Sprite2D:
	if bakes_weapon or player == null or _sprite == null or _fist_texture("idle") == null:
		return null
	_fist = Sprite2D.new()
	_fist.name = "HeroFist"
	_fist.centered = false
	_fist.offset = _sprite.offset
	_fist.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return _fist


func _fist_texture(anim_name: String) -> Texture2D:
	if not _fist_tex.has(anim_name):
		var dir := sheet_dir % tier if sheet_dir.contains("%d") else sheet_dir
		var path := dir + "hero_%s_fist.png" % anim_name
		_fist_tex[anim_name] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _fist_tex[anim_name]


## Keeps the fist overlay on this sprite's frame, transform and tint.
func _sync_fist() -> void:
	if _fist == null or not is_instance_valid(_fist):
		return
	var tex := _fist_texture(_cur)
	_fist.visible = tex != null and visible and player.weapon != null and not player.dead and weapon_visible()
	if not _fist.visible:
		return
	if _fist.texture != tex or _fist.hframes != _sprite.hframes or _fist.vframes != _sprite.vframes:
		_fist.texture = tex
		_fist.hframes = _sprite.hframes
		_fist.vframes = _sprite.vframes
	_fist.frame = _sprite.frame
	_fist.transform = transform * _sprite.transform
	_fist.modulate = modulate
	_fist.self_modulate = _sprite.self_modulate


## True when the redrawn look's metadata `meta` is a complete set (its
## "complete" flag and every V2_REQUIRED sheet), unless `-- --hero-look=old`
## asks for the old sheets. Pure.
static func use_v2(meta: Dictionary, args: PackedStringArray) -> bool:
	for a in args:
		if a == "--hero-look=old":
			return false
	if not bool(meta.get("complete", false)):
		return false
	var anims: Dictionary = meta.get("anims", {})
	for n in V2_REQUIRED:
		if not anims.has(n):
			return false
		var row: Dictionary = anims[n]
		if (row.get("hand", []) as Array).size() != int(row.get("frames", -1)):
			return false
	return true


## Per-frame value `key` of anim row `row` at frame `i` (clamped), or `fallback`
## when the row has no such list. Pure.
static func frame_value(row: Dictionary, key: String, i: int, fallback: Variant) -> Variant:
	var arr: Variant = row.get(key)
	if not arr is Array or (arr as Array).is_empty():
		return fallback
	return (arr as Array)[clampi(i, 0, (arr as Array).size() - 1)]


## Parsed hero_sheets.json ({cell, origin, height_px, anims{name: frames, cols, rows, fps, loop}}).
static func load_meta(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("HeroSprite: missing %s" % path)
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


## Sheet of the parry pose for a strike body ("parry_blade" for the stick and
## unknown bodies; plain "parry" if the sheets have no per-body poses).
static func parry_anim(body: String, anims: Dictionary) -> String:
	if anims.has("parry_" + body):
		return "parry_" + body
	return "parry_blade" if anims.has("parry_blade") else "parry"


## Frame shown `t` seconds into an anim whose poses are held for `durations`
## seconds each (looped or held on the last). Pure.
static func frame_at_time(t: float, durations: Array, loop: bool) -> int:
	var n := durations.size()
	if n == 0:
		return 0
	var total := 0.0
	for d: Variant in durations:
		total += maxf(float(d), 0.001)
	if loop:
		t = fposmod(t, total)
	var acc := 0.0
	for i in n:
		acc += maxf(float(durations[i]), 0.001)
		if t < acc:
			return i
	return n - 1

## Amulet PointLight2D for charge fill (0..1.5): x = energy, y = texture scale.
## cfg = visuals.json "hero_light" (energy_base, energy_per_fill, scale_base,
## scale_per_fill). Warm light means charge: with energy_base 0 there is none at
## 0% (owner 2026-11-30: the hero glowed like a firefly at 0%). Pure.
static func amulet_light(fill: float, light_k: float, cfg: Dictionary) -> Vector2:
	var e := (float(cfg.get("energy_base", 0.9)) + float(cfg.get("energy_per_fill", 0.8)) * fill) * light_k
	var sc := (float(cfg.get("scale_base", 2.2)) + float(cfg.get("scale_per_fill", 1.2)) * fill) * (0.6 if light_k < 1.0 else 1.0)
	return Vector2(maxf(e, 0.0), sc)

## Amulet light colour for charge fill: hero_light col_empty (cool, a plain
## lantern) at 0% toward col_full (gold, charge) at 100%; `fallback` when the
## config has no colours. Pure.
static func amulet_colour(fill: float, cfg: Dictionary, fallback: Color) -> Color:
	if not cfg.has("col_empty") or not cfg.has("col_full"):
		return fallback
	return Color(String(cfg.col_empty)).lerp(Color(String(cfg.col_full)), clampf(fill, 0.0, 1.0))

## Frame index for progress k (0..1) of an n-frame move.
static func frame_for_progress(k: float, n: int) -> int:
	return clampi(int(k * float(n)), 0, maxi(n - 1, 0))


## Shows armour tier `t` for one body part (ShopRules.dress); the drawn hero
## has whole-body tier sheets, so the highest part tier is shown.
func set_tier(part: String, t: int) -> void:
	_part_tiers[part] = clampi(t, 1, 5)
	var best := 1
	for v: int in _part_tiers.values():
		best = maxi(best, v)
	set_all_tiers(best)


## Every part in tier `t` (QA lineup); no-op for single-tier sheets.
func set_all_tiers(t: int) -> void:
	# 1..5 armour tiers; 6..8 wardrobe skins when their sheets exist.
	if look_v2:
		# one look for every tier until the redrawn tier sets exist; the
		# armour tier worn is still recorded (shop, base check)
		tier = clampi(t, 1, 5)
		return
	var top := 8 if sheet_dir.contains("%d") and DirAccess.dir_exists_absolute(sheet_dir % 8) else 5
	if not sheet_dir.contains("%d") or clampi(t, 1, top) == tier:
		return
	tier = clampi(t, 1, top)
	_meta = tier_meta(_base_meta, _frames_rows(), tier)
	_tex.clear()
	_fist_tex.clear()
	if _fist:
		_fist.texture = null
	var keep := _cur
	_cur = ""
	if _sprite and keep != "":
		_show(keep)


## The weapon pivot (near fist) in the Player's local space, for the current
## frame; the fixed old anchor when the sheets carry no hand points.
func hand_point() -> Vector2:
	var face: float = float(player.face) if player else 1.0
	_sync_progress()
	if _sprite == null or _cur == "" or not _meta.anims[_cur].has("hand"):
		return Vector2(8.0 * face, -34.0)
	var hp: Array = _meta.anims[_cur].hand[clampi(_sprite.frame, 0, _meta.anims[_cur].hand.size() - 1)]
	return transform * ((Vector2(float(hp[0]), float(hp[1])) - _origin) * _scale)


## How far the hips have moved from the idle stance in the shown frame, in
## the Player's local space: the hip line of this frame's drawn body (HIP_K up
## its opaque height, frame_box) less that of idle frame 0. Gear worn on the
## body (the spare weapon on the back) follows it (bug 22, location bugs
## 2026-12-08: in a jump the legs tuck up and the spare hung under the heel).
## Vector2.ZERO without a sprite.
func body_shift() -> Vector2:
	_sync_progress()
	if _sprite == null or _sprite.texture == null or _cur == "":
		return Vector2.ZERO
	var now := frame_box(_sprite.texture, _sprite.hframes, _sprite.vframes, _sprite.frame)
	var idle_tex := _texture("idle") if _meta.anims.has("idle") else null
	if idle_tex == null or now.size.y <= 0.0:
		return Vector2.ZERO
	var ia: Dictionary = _meta.anims.idle
	var idle := frame_box(idle_tex, int(ia.cols), int(ia.rows), 0)
	var dy := hip_y(now, HIP_K) - hip_y(idle, HIP_K)
	return transform.basis_xform(Vector2(0.0, dy) * _scale)

## Share of the drawn body's height, from its lowest opaque pixel up, where
## the hips are.
const HIP_K: float = 0.38
static var _boxes: Dictionary = {}
## Sheet images read for frame_box (texture rid id -> Image), read once.
static var _sheet_img: Dictionary = {}

## Opaque box (sheet px, inside its cell) of frame `i` of sheet `tex` cut in
## `cols` x `rows`; cached. An empty Rect2 when the image cannot be read.
static func frame_box(tex: Texture2D, cols: int, rows: int, i: int) -> Rect2:
	if tex is CanvasTexture:
		tex = (tex as CanvasTexture).diffuse_texture
	if tex == null:
		return Rect2()
	var key := "%d:%d" % [tex.get_rid().get_id(), i]
	if _boxes.has(key):
		return _boxes[key]
	var out := Rect2()
	var ik := tex.get_rid().get_id()
	if not _sheet_img.has(ik):
		var im := tex.get_image()
		if im != null and im.is_compressed():
			im.decompress()
		_sheet_img[ik] = im
	var img: Image = _sheet_img[ik]
	if img != null and cols > 0 and rows > 0:
		var cw := img.get_width() / cols
		var ch := img.get_height() / rows
		var cell := img.get_region(Rect2i((i % cols) * cw, (i / cols) * ch, cw, ch))
		out = Rect2(cell.get_used_rect())
	_boxes[key] = out
	return out

## Hip height (sheet px, y down) of an opaque box: `k` of its height up from
## its bottom. Pure (tested).
static func hip_y(box: Rect2, k: float) -> float:
	return box.end.y - box.size.y * k



## The far fist (the second hand on the handle, or the second sickle's hand)
## in the Player's local space for the shown frame; hand_point() without data.
func far_hand_point() -> Vector2:
	_sync_progress()
	if _sprite == null or _cur == "" or not _meta.anims[_cur].has("far"):
		return hand_point()
	var hp: Array = frame_value(_meta.anims[_cur], "far", _sprite.frame, [0, 0])
	return transform * ((Vector2(float(hp[0]), float(hp[1])) - _origin) * _scale)


## Weapon angle in the near fist drawn in the shown frame (radians, facing
## right, 0 = forward, + = down), for every move of the redrawn sheets; NAN
## when the sheet has no per-frame grip (the old sheets).
func frame_grip_angle() -> float:
	_sync_progress()
	if _sprite == null or _cur == "" or not _meta.anims[_cur].has("grip_a"):
		return NAN
	return float(frame_value(_meta.anims[_cur], "grip_a", _sprite.frame, NAN))


## The far fist's weapon angle (the second sickle), NAN without data.
func far_grip_angle() -> float:
	_sync_progress()
	if _sprite == null or _cur == "" or not _meta.anims[_cur].has("far_a"):
		return NAN
	return float(frame_value(_meta.anims[_cur], "far_a", _sprite.frame, NAN))


## False on the frames where the hero has let the weapon go (death).
func weapon_visible() -> bool:
	if _sprite == null or _cur == "" or _meta.is_empty():
		return true
	return bool(frame_value(_meta.anims[_cur], "weapon", _sprite.frame, true))


## Per-frame weapon layer of the redrawn sheets: "f" = the weapon in front of
## the body (the sprite goes behind the Player's weapon drawing), "b" = behind.
func _sync_layer() -> void:
	if _cur == "" or not _meta.anims[_cur].has("layer"):
		return
	show_behind_parent = String(frame_value(_meta.anims[_cur], "layer", _sprite.frame, "f")) == "f"


var _sync_key: Array = []

static var _fist_dirs: Dictionary = {}
static var _grips: Dictionary = {}
static var _frames: Dictionary = {}

## hero_drawn_frames.json next to the sheets json ({} when absent), cached.
func _frames_rows() -> Dictionary:
	if _frames.is_empty():
		var path := sheets_json.get_base_dir().path_join("hero_drawn_frames.json")
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_frames = d if d is Dictionary else { "_none": true }
	return _frames

## `base` with the anims of look `t` that come from whole-frame sheets
## (frames.py: frames, cols, rows, fps, loop, hand) laid over it. Pure.
static func tier_meta(base: Dictionary, frames: Dictionary, t: int) -> Dictionary:
	var over: Dictionary = (frames.get("t%d" % t, {}) as Dictionary).get("anims", {})
	if over.is_empty():
		return base
	var out := base.duplicate(true)
	var anims: Dictionary = out.get("anims", {})
	for k: String in over:
		var a: Dictionary = (anims.get(k, {}) as Dictionary).duplicate(true)
		a.merge(over[k], true)
		a.erase("amulet")  # measured on the old frames
		if (over[k] as Dictionary).has("amulet"):
			a["amulet"] = over[k].amulet
		anims[k] = a
	out["anims"] = anims
	return out

## Weapon angle held in the fist of the shown frame (or of progress `k` of the
## current move when k >= 0), radians facing right, 0 forward, + down, from the
## cyan rod of a whole-frame sheet (hero_drawn_fists.json "grip"); NAN without.
func grip_angle(k: float = -1.0) -> float:
	if _grips.is_empty():
		var path := sheets_json.get_base_dir().path_join("hero_drawn_fists.json")
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_grips = (d as Dictionary).get("grip", {}) if d is Dictionary else { "_none": true }
	if k < 0.0:
		_sync_progress()
	var rows: Array = (_grips.get("t%d" % tier, {}) as Dictionary).get(_cur, [])
	if rows.is_empty() or _sprite == null:
		return NAN
	var i := frame_for_progress(k, rows.size()) if k >= 0.0 else clampi(_sprite.frame, 0, rows.size() - 1)
	var row: Variant = rows[i]
	return float((row as Array)[2]) if row is Array else NAN

## Near-forearm angle at the fist (radians, facing right, y down) of the shown
## frame, or of progress `k` of the current move when k >= 0; NAN without data
## (hero_drawn_fists.json). The Player lays the weapon across it.
func hand_dir(k: float = -1.0) -> float:
	if _fist_dirs.is_empty():
		var path := sheets_json.get_base_dir().path_join("hero_drawn_fists.json")
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_fist_dirs = (d as Dictionary).get("dirs", {}) if d is Dictionary else { "_none": true }
	if k < 0.0:
		_sync_progress()
	var rows: Array = (_fist_dirs.get("t%d" % tier, {}) as Dictionary).get(_cur, [])
	if rows.is_empty() or _sprite == null:
		return NAN
	var i := frame_for_progress(k, rows.size()) if k >= 0.0 else clampi(_sprite.frame, 0, rows.size() - 1)
	return float(rows[i])


## Brings a progress-driven move (strike, roll, parry) to the Player's state
## now: the weapon is drawn from the Player's tick, which can run several times
## between two _process calls, and a stale frame put the grip far from the fist
## (developer report 2026-11-28: «меч не в руке»).
func _sync_progress() -> void:
	if player == null or _sprite == null or _meta.is_empty():
		return
	# the Player asks several times per draw: one pick per frame and state
	var key := [Engine.get_process_frames(), player.atk_t, player.dash_t, player.parry_t, player.flare_t, player.pose_k, player.pose_anim, _hurt_t]
	if key == _sync_key:
		return
	_sync_key = key
	var pick := HeroVisual.choose(HeroVisual.state_of(player), _hurt_t, _meta.get("anims", {}))
	if float(pick.k) < 0.0:
		return
	var anim_name := String(pick.anim)
	if anim_name == "parry":
		anim_name = parry_anim(player.weapon.body_id() if player.weapon else "", _meta.get("anims", {}))
	_show(anim_name)
	_sprite.frame = frame_for_progress(float(pick.k), int(_meta.anims[_cur].frames))
	_sync_layer()
	_sync_rim()
	_sync_fist()


## The rim copy follows the sprite's sheet and frame (its grid first: a frame
## set before the new sheet's grid was out of bounds).
func _sync_rim() -> void:
	if _rim == null:
		return
	if _rim.texture != _sprite.texture or _rim.hframes != _sprite.hframes or _rim.vframes != _sprite.vframes:
		_rim.texture = _sprite.texture
		_rim.hframes = _sprite.hframes
		_rim.vframes = _sprite.vframes
	_rim.frame = _sprite.frame


func _texture(anim_name: String) -> CanvasTexture:
	if not _tex.has(anim_name):
		var ct := CanvasTexture.new()
		var dir := sheet_dir % tier if sheet_dir.contains("%d") else sheet_dir
		ct.diffuse_texture = load(dir + "hero_%s.png" % anim_name) as Texture2D
		if has_normals:
			ct.normal_texture = load(dir + "hero_%s_n.png" % anim_name) as Texture2D
		ct.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_tex[anim_name] = ct
	return _tex[anim_name]


func _show(anim_name: String) -> void:
	var anims: Dictionary = _meta.get("anims", {})
	if not anims.has(anim_name):
		anim_name = "idle"
	if anim_name == _cur:
		return
	_cur = anim_name
	_frame_f = 0.0
	var a: Dictionary = anims[anim_name]
	if not bakes_weapon:
		# whole-frame sheets with the weapon in the far fist ("behind"): the
		# Player's weapon goes under the body, the fist overlay over it
		show_behind_parent = not bool(a.get("behind", false))
	_sprite.texture = _texture(anim_name)
	_sprite.hframes = int(a.cols)
	_sprite.vframes = int(a.rows)
	_sprite.frame = 0


func _process(dt: float) -> void:
	if player == null or _meta.is_empty():
		return
	var w := player.world
	var frozen := w != null and w.hitstop > 0.0
	var adt := 0.0 if frozen else dt * (w.time_mult() if w else 1.0)
	_hurt_t -= adt
	_flash_t -= dt
	var pick := HeroVisual.choose(HeroVisual.state_of(player), _hurt_t, _meta.get("anims", {}))
	var anim_name := String(pick.anim)
	if anim_name == "parry":
		anim_name = parry_anim(player.weapon.body_id() if player.weapon else "", _meta.get("anims", {}))
	_show(anim_name)
	var a: Dictionary = _meta.anims[_cur]
	var n := int(a.frames)
	var k: float = pick.k
	if k >= 0.0:
		_sprite.frame = frame_for_progress(k, n)
	else:
		var rate := 1.0
		if _cur == "run":
			rate = clampf(absf(player.velocity.x) / RUN_PH_DIV / TAU * RUN_CYCLE_S, 0.5, 1.6)
		var dur: Array = a.get("durations", [])
		if dur.size() == n:
			# held poses (hero_drawn_frames.json "durations"): _frame_f counts seconds
			_frame_f += adt * rate
			_sprite.frame = frame_at_time(_frame_f, dur, bool(a.loop))
		else:
			_frame_f += adt * float(a.fps) * rate
			var fi := int(_frame_f)
			_sprite.frame = fi % n if bool(a.loop) else mini(fi, n - 1)
	_sync_layer()
	_sync_rim()
	# the landing sheet draws its own squash
	var squash := 1.0 if _cur == "land" else 1.0 - player.land * 0.18
	scale = Vector2(float(player.face) * (2.0 - squash), squash)
	var blink := player.inv > 0.0 and player.dash_t <= 0.0 and not player.dead and int(player.inv * 20.0) % 2 == 0
	modulate = Color(3.0, 3.0, 3.0, 1.0) if _flash_t > 0.0 else Color(1, 1, 1, 0.55 if blink else 1.0)
	var fill := player.amulet.fill() if player.amulet else 0.0
	if a.has("amulet"):
		var ap: Array = a.amulet[_sprite.frame]
		_light.position = (Vector2(float(ap[0]), float(ap[1])) - _origin) * _scale
	_sync_fist()
	var hl_cfg: Dictionary = Tune.table("visuals").get("hero_light", {})
	var al := amulet_light(fill, light_k, hl_cfg)
	_light.energy = al.x
	_light.texture_scale = al.y
	_light.visible = al.x > 0.001
	_light.color = amulet_colour(fill, hl_cfg, _light.color)


func _on_hurt(_amount: float, _hit: Hit) -> void:
	_hurt_t = HURT_TIME
	_flash_t = FLASH_TIME


## A caught blow flashes the hero like a hit does (the recoil frame is chosen
## by HeroVisual.choose() from Player.parry_pose()).
func _on_parry_succeeded(_enemy: Enemy, _result: String) -> void:
	_flash_t = FLASH_TIME
