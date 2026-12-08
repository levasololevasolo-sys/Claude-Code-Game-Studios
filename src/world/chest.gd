## A chest on a C mark (GDD room-generation-and-doors §3.13). `rich` = a secret
## pocket chest. E by it opens it; RunDirector.open_chest gives the loot
## (drop_from "chest" / "cache").
## Loot readability (design/gdd/loot-and-chests.md §3.2-3.3): an ordinary chest
## has a grade (ChestLoot: plain / sturdy / ornate, rolled from the run seed and
## its spot, so it shows before opening), glows in its grade colour; the chest
## and its glow draw behind the hero (owner 2026-11-30), its name shows over the
## hero's head when the hero comes near. Opening plays shake → lid pop → flash with rays, and the loot bursts out
## when the lid pops (`opened` and the director call come then). Tables:
## assets/data/loot.json grades, look, chest_anim.
class_name Chest
extends Node2D

signal opened(chest: Chest)

## Draw order of the chest and its glow: behind the hero and enemies (z 0), over
## the terrain (owner 2026-11-30: the hero covers a chest, not the other way).
const Z: int = -1
## Draw order of the name tag: over the hero, under the HUD (screen-space).
const TAG_Z: int = 53

var world: World
var rich: bool = false
## A seal vault (artifacts-and-secrets §3.5) and its seal kind (for the lore line).
var vault: bool = false
var seal: String = ""
var is_open: bool = false
var near: bool = false
## Ordinary chest grade (ChestLoot.PLAIN / STURDY / ORNATE); "" = not rolled yet.
var grade: String = ""
## Loot-and-chests §3.7: the lowest grade of this spot ("" = any) and the room
## that must be cleared before it opens (-1 = none), from ChestPlacement.
var grade_min: String = ""
var clear_room: int = -1
## Location whose chest art this chest wears (chunk lib: swamp, forest, frost,
## bridge, koschei); "" = the run's location.
var land: String = ""
## Seconds since open() (-1 = closed); the loot comes at shake_t.
var open_t: float = -1.0
## True once the lid popped and the loot was given.
var looted: bool = false
var _gt: float = 0.0
var _locked: bool = false
var _anim: Dictionary = {}
## The name tag node (TAG_Z, over the hero); it draws via _draw_tag.
var _tag: Node2D
## The izba this chest stands in (owner bug 2026-12-02: chests stood in front of
## the houses): it shows and opens only while the hero is inside; null = outdoors.
var house: IzbaHouse

## True while the chest is shut away in its izba (the hero is outside).
func in_closed_house() -> bool:
	return house != null and is_instance_valid(house) and house.has_facade() and not house.inside

## Feet y of a chest at `p` set on the floor under it (owner bug 2026-12-02: a
## chest hung in the air over a platform): the first floor of `lr` at or below
## half a cell over `p`. Unchanged without a level room.
static func floor_y(p: Vector2, lr: LevelRoom) -> float:
	if lr == null:
		return p.y
	return lr.floor_below(p - Vector2(0.0, lr.cell * 0.5))

## Why a chest (or another standing prop) `half_w` px wide each side cannot
## stand with its feet at `p`, "" when it can (owner bug 2026-12-08: chests
## hung over a ledge end and stood on an izba's porch in front of its door).
## "air": no floor under the feet; "overhang": no floor under one edge at the
## feet's height; "porch": over a walk-in izba's painted facade, in front of
## the house; "not_in_house": in the house box but not bound to the house
## (`home`), so it is painted over the facade while the hero is outside. A
## chest of a house stands inside it, bound to it (spawn_spot).
## `houses`: the level's IzbaHouse nodes. Pure over `lr` (tested).
static func stand_problem(p: Vector2, half_w: float, lr: LevelRoom, houses: Array, home: IzbaHouse = null) -> String:
	if lr == null:
		return ""
	var feet := lr.cell_of(p + Vector2(0.0, 4.0))
	if not lr.floor_cell(feet) or lr.floor_cell(feet + Vector2i(0, -1)):
		return "air"
	for dx: float in [-half_w, half_w]:
		var c := lr.cell_of(Vector2(p.x + dx, p.y + 4.0))
		if not lr.floor_cell(c) or lr.floor_cell(c + Vector2i(0, -1)):
			return "overhang"
	for h: Variant in houses:
		var ih := h as IzbaHouse
		if ih == null or not ih.has_facade():
			continue
		if ih.is_inside(p):
			if ih != home:
				return "not_in_house"
		elif ih.facade_rect().grow(-4.0).has_point(p - Vector2(0.0, 8.0)):
			return "porch"
	return ""

## Where a chest of level chest cell `c` stands: {pos, house}. In an izba's
## house box it moves clear of the door and stays in the house (house = that
## IzbaHouse: it shows only while the hero is inside); then onto the floor.
static func spawn_spot(c: Vector2i, lr: LevelRoom, houses: Array) -> Dictionary:
	var pos := lr.cell_floor(c)
	var home: IzbaHouse = null
	for h: Variant in houses:
		var ih := h as IzbaHouse
		if ih == null:
			continue
		pos = ih.clear_spot(pos, lr)
		if ih.is_inside(pos):
			home = ih  # inside the izba, not painted over its facade
	pos.y = floor_y(pos, lr)
	return { "pos": pos, "house": home }

## Half the drawn width of the closed chest (px), for stand_problem.
func half_w() -> float:
	var h := Tune.f("chest_art_h")
	var bx := frames_box(frames_key()) if frames_key() != "" else {}
	if bx.is_empty():
		return h * 0.6
	return h * float(bx.get("closed_w", 166)) / maxf(float(bx.get("closed_h", 150)), 1.0) * 0.5

## The look key of this chest: "vault", "cache" (a rich chest) or its grade.
func look_key() -> String:
	if vault:
		return "vault"
	if rich:
		return "cache"
	return grade if grade != "" else ChestLoot.PLAIN

## The look row (loot.json look) of this chest.
func look() -> Dictionary:
	return (Tune.table("loot").get("look", {}) as Dictionary).get(look_key(), {})

## The name shown near the chest («Окованный сундук»).
func title() -> String:
	return String(((Tune.table("loot").get("grades", {}) as Dictionary).get("name", {}) as Dictionary).get(look_key(), "Сундук"))

## Rolls the grade of an ordinary chest (once), from the run seed and the spot.
func roll_grade() -> void:
	if grade != "":
		return
	var tier := 1
	var rs := 0
	if world and world.director and world.director.run:
		tier = int(world.director.run.tier)
		rs = int(world.director.run.run_seed)
	var g: Dictionary = Tune.table("loot").get("grades", {})
	grade = at_least(ChestLoot.roll_grade(ChestLoot.spot_u(rs, position), tier, Navi.level, g), grade_min, g.get("order", []))

## Grade `got` raised to `floor_g` when it is lower in `order` (plain < sturdy < ornate).
static func at_least(got: String, floor_g: String, order: Array) -> String:
	return floor_g if floor_g != "" and order.find(floor_g) > order.find(got) else got

## True while the chest waits for its room to be cleared (an enemy of the room alive).
func locked() -> bool:
	if clear_room < 0 or is_open or world == null or world.level_room == null:
		return false
	for e: Enemy in world.get_tree().get_nodes_in_group("enemies"):
		if not e.dead and not e.prop and world.level_room.room_at(e.position) == clear_room:
			return true
	return false

func _physics_process(dt: float) -> void:
	_gt += dt
	var p := world.player if world else null
	var shut := in_closed_house()
	visible = not shut
	near = not shut and p != null and is_instance_valid(p) and not p.dead and absf(p.position.x - position.x) < Tune.f("chest_reach") \
		and absf(p.position.y - position.y) < 60.0
	_locked = near and not is_open and locked()
	if near and not is_open and not _locked and not p.scripted and _wants_open(dt):
		open()
	if open_t >= 0.0:
		open_t += dt
		if not looted and open_t >= float(_anim.get("shake_t", 0.5)):
			_pop()
	queue_redraw()
	if _tag:
		_tag.queue_redraw()

## True when the hero asks to open this chest this frame (E pressed; a
## challenge chest wants it held).
func _wants_open(_dt: float) -> bool:
	return Input.is_action_just_pressed(&"interact")

## Opens the chest once: the shake starts now, the loot comes when the lid pops.
func open() -> void:
	if is_open:
		return
	is_open = true
	open_t = 0.0
	if Audio.has_sound(&"chest_rattle"):
		Audio.play_at(&"chest_rattle", global_position)
	if float(_anim.get("shake_t", 0.5)) <= 0.0:
		_pop()

## The lid pops: the director gives the loot (it bursts out of here), the flash.
func _pop() -> void:
	if looted:
		return
	looted = true
	if world and world.director:
		world.director.open_chest(self)
	if world:
		world.add_shake(0.12 if look_key() == ChestLoot.PLAIN else 0.22)
	if look_key() != ChestLoot.PLAIN and Audio.has_sound(&"chest_burst"):
		Audio.play_at(&"chest_burst", global_position)
	opened.emit(self)

## Where the loot bursts from (the chest mouth), world space.
func mouth() -> Vector2:
	return position + Vector2(0, -Tune.f("chest_art_h") * 0.6)

## Painted chest of the approved art (navart/props.py): plain, iron (seal
## vault) or gold (secret pocket, ornate grade), closed or open; null when missing.
func art() -> Texture2D:
	var p := "res://assets/art/props/chest_%s_%s.webp" % [String(look().get("art", "plain")), "open" if looted else "closed"]
	if not _art.has(p):
		_art[p] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _art[p]

static var _art: Dictionary = {}

## Location chest frames (navart/chests.py, assets/art/props/chest/index.json):
## the key of this chest («forest_sturdy», «challenge_trial»), "" when it has none.
func frames_key() -> String:
	var lk := look_key()
	if lk == "vault":
		return ""
	if lk == "guard" or lk == "trial":
		return "challenge_" + lk
	var lib := land
	if lib == "":
		var tier := world.director.run.tier if world and world.director and world.director.run else 1
		lib = String(RunRoute.row(tier).get("lib", "swamp"))  # bug 3: the route's location, not tier N
	return "%s_%s" % [lib, ChestLoot.ORNATE if lk == "cache" else lk]

static var _frames: Dictionary = {}
static var _frames_index: Dictionary = {}
var _fk: String = ""

## The 5 frames of `key` (closed, rattle, lid 45°, lid back, open), [] when not drawn yet.
static func frames_of(key: String) -> Array:
	if key == "":
		return []
	if not _frames.has(key):
		var fr: Array = []
		for i in range(1, 6):
			var p := "res://assets/art/props/chest/%s_%d.webp" % [key, i]
			if not ResourceLoader.exists(p):
				fr.clear()
				break
			fr.append(load(p))
		_frames[key] = fr
	return _frames[key]

## The frames' box {w, h, closed_w, closed_h} (px of the saved frames).
static func frames_box(key: String) -> Dictionary:
	if _frames_index.is_empty():
		var p := "res://assets/art/props/chest/index.json"
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
		_frames_index = d if d is Dictionary else { "_": {} }
	return _frames_index.get(key, {})

## Where the frames of `key` are drawn (local px, floor line at y 0) for a
## closed chest `h` px tall. Pure (tested).
## Owner bug 2026-12-08: «все так же летает, он касается земли только одним
## краешком». The frames are in 3/4 view, the front corner lowest; the chest
## now sinks by the index's `base` so its right edge meets the floor and the
## front corner goes a little into the ground.
static func frame_rect(key: String, h: float) -> Rect2:
	var bx := frames_box(key)
	var k := h / maxf(float(bx.get("closed_h", 150)), 1.0)
	var fsz := Vector2(float(bx.get("w", 166)), float(bx.get("h", 150))) * k
	return Rect2(Vector2(-fsz.x * 0.5, -fsz.y + 2.0 + sink(key, h)), fsz)

## How far the chest of `key`, `h` px tall, is drawn into the floor (local px).
static func sink(key: String, h: float) -> float:
	var bx := frames_box(key)
	return float(bx.get("base", 0)) * h / maxf(float(bx.get("closed_h", 150)), 1.0)

## Which of the 5 frames (0-based) shows at `open_t` (-1 = closed), by
## chest_anim: the lid rattles up in the second half of the shake, pops to 45°
## for frame3_t, stands thrown back with the light for frame4_t, then rests open.
static func frame_at(t: float, anim: Dictionary) -> int:
	if t < 0.0:
		return 0
	var st := float(anim.get("shake_t", 0.5))
	if t < st:
		return 1 if t >= st * float(anim.get("rattle_from", 0.4)) and sin(t * 38.0) > -0.2 else 0
	var ft := t - st
	if ft < float(anim.get("frame3_t", 0.13)):
		return 2
	if ft < float(anim.get("frame3_t", 0.13)) + float(anim.get("frame4_t", 0.6)):
		return 3
	return 4

func _enter_tree() -> void:
	# load every look now, not in _draw (a texture first loaded in _draw stays
	# blank on the compatibility renderer)
	for k in ["iron", "gold", "plain"]:
		for st in ["open", "closed"]:
			var p := "res://assets/art/props/chest_%s_%s.webp" % [k, st]
			if not _art.has(p):
				_art[p] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	_anim = Tune.table("loot").get("chest_anim", {})
	z_index = Z
	if not rich and not vault:
		roll_grade()
	_fk = frames_key()
	if frames_of(_fk).is_empty():
		_fk = ""
	if _tag == null:
		_tag = Node2D.new()
		_tag.name = "Tag"
		_tag.z_as_relative = false
		_tag.z_index = TAG_Z
		_tag.draw.connect(_draw_tag)
		add_child(_tag)

## Height of a world label over the floor, px: above the hero's head, so the
## hero standing by the chest or a weapon does not hide it (loot.json card.label_y).
static func label_y() -> float:
	return float((Tune.table("loot").get("card", {}) as Dictionary).get("label_y", -172.0))

## Shake offset and tilt (degrees) at time `t` of the shake, the lid pop squash.
static func shake_at(t: float, anim: Dictionary) -> Vector3:
	var st := float(anim.get("shake_t", 0.5))
	if t < 0.0 or t >= st:
		return Vector3.ZERO
	var k := t / maxf(st, 0.01)  # grows toward the pop
	var a := sin(t * 55.0) * (0.4 + 0.6 * k)
	return Vector3(a * float(anim.get("shake_px", 3.5)), -absf(sin(t * 31.0)) * 2.0 * k, a * float(anim.get("shake_deg", 5.0)))

func _draw() -> void:
	var lk := look()
	var glow := Color(String(lk.get("glow", "#ffcf7a")))
	var trim := Color(String(lk.get("trim", "#b08a4a")))
	var tex := art()
	var h := Tune.f("chest_art_h")
	# One box width for both looks, from the closed art: the open art is taller
	# (the lid stands up) and narrower, so scaling it to chest_art_h shrinks the box.
	var closed := _art.get("res://assets/art/props/chest_%s_closed.webp" % String(lk.get("art", "plain"))) as Texture2D
	var sz := Vector2(52, 42)
	# Location chest frames: one box for all 5, the closed chest chest_art_h tall.
	if _fk != "":
		var bx := frames_box(_fk)
		var k := h / maxf(float(bx.get("closed_h", 150)), 1.0)
		sz = Vector2(float(bx.get("closed_w", 166)), float(bx.get("closed_h", 150))) * k
		tex = frames_of(_fk)[frame_at(open_t, _anim)]
	elif tex:
		sz = tex.get_size() * (h / tex.get_height())
		if closed and tex != closed:
			# the open art is drawn narrower: match the closed box's width
			sz = tex.get_size() * (closed.get_width() * (h / closed.get_height()) / tex.get_width())
	var pulse := 0.5 + 0.5 * sin(_gt * 2.6)
	# Glow under the chest: closed = a soft pulsing halo in the grade colour.
	# Owner bug 2026-12-08: in a cave the chest seemed to hang over the ground.
	# Its halo and a light disc under it painted over the floor's top, so the
	# dark ground line showed a hand lower. Every glow now stops at the floor
	# line (_dome), and the chest sits on a dark contact shadow.
	_contact_shadow(sz.x)
	if not looted:
		# a soft falloff: stacked discs, faint at the rim
		for i in 5:
			var rk := 1.0 - i * 0.17
			_dome(Vector2(0, -sz.y * 0.42), sz.x * (0.82 + 0.06 * pulse) * rk, Color(glow, 0.06 + 0.03 * pulse))
		_sparks(sz, glow, int(lk.get("rays", 6)) / 2)
	else:
		_flash(sz, glow, int(lk.get("rays", 6)))
	var sh := shake_at(open_t, _anim) if not looted else Vector3.ZERO
	var sq := _squash()
	draw_set_transform(Vector2(sh.x, sh.y), deg_to_rad(sh.z), sq)
	if _fk != "":
		draw_texture_rect(tex, frame_rect(_fk, h), false)
	elif tex:
		draw_texture_rect(tex, Rect2(Vector2(-sz.x * 0.5, -sz.y + 2.0), sz), false)
		if look_key() == ChestLoot.STURDY:
			# Окованный: iron bands over the plain chest.
			for fx in [-0.32, 0.32]:
				draw_rect(Rect2(sz.x * fx - 3.0, -sz.y * 0.92, 6.0, sz.y * 0.9), Color(trim, 0.85))
				draw_rect(Rect2(sz.x * fx - 3.0, -sz.y * 0.92, 6.0, sz.y * 0.9), Color(0.05, 0.05, 0.06, 0.9), false, 1.5)
	else:
		draw_rect(Rect2(-26, -30, 52, 30), Color("#5b3a1e"))
		draw_rect(Rect2(-26, -30, 52, 30), trim, false, 3.0)
		if looted:
			draw_colored_polygon(PackedVector2Array([Vector2(-26, -30), Vector2(-30, -56), Vector2(22, -60), Vector2(26, -30)]), Color("#6b4524"))
		else:
			draw_rect(Rect2(-26, -42, 52, 12), Color("#6b4524"))
			draw_rect(Rect2(-5, -36, 10, 10), trim)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
## The open prompt («E — открыть»; a challenge chest is held), for GameSettings.prompt.
func prompt_text() -> String:
	return "E — открыть"

## The name tag over the hero's head (grade name and the «E — открыть» prompt with the bound key), on _tag.
func _draw_tag() -> void:
	if not near or is_open or UiState.modal_open:
		return
	var glow := Color(String(look().get("glow", "#ffcf7a")))
	var y := label_y()
	WorldText.glow(_tag, Vector2(-140, y - 20.0), Loc.t(title()), HORIZONTAL_ALIGNMENT_CENTER, 280, UiFont.px(17), glow.lightened(0.2))
	if _locked:
		WorldText.glow(_tag, Vector2(-140, y), Loc.t("Сначала очисти комнату"), HORIZONTAL_ALIGNMENT_CENTER, 280, UiFont.px(16), Color("#ff9a7a"))
		return
	var pt := GameSettings.prompt(prompt_text())  # the bound key, "" with key prompts off
	if pt != "":
		WorldText.glow(_tag, Vector2(-120, y), pt, HORIZONTAL_ALIGNMENT_CENTER, 240, UiFont.px(16), Color(1, 1, 1, 0.92))

## Lid pop squash and stretch (scale) right after the pop.
func _squash() -> Vector2:
	if not looted:
		return Vector2.ONE
	var ft := open_t - float(_anim.get("shake_t", 0.5))
	var pt := float(_anim.get("pop_t", 0.16))
	if ft < 0.0 or ft > pt * 2.0:
		return Vector2.ONE
	var k := sin(clampf(ft / (pt * 2.0), 0.0, 1.0) * PI)
	return Vector2(1.0 - 0.12 * k, 1.0 + 0.16 * k)

## Closed chest: a few sparks rising off the lid.
## A disc at `c` of radius `r` cut at the floor line (local y 0): a glow
## never lightens the ground the chest stands on.
func _dome(c: Vector2, r: float, col: Color) -> void:
	var pts := dome_points(c, r)
	if pts.size() >= 3:
		draw_colored_polygon(pts, col)

## Outline of a disc at `c`, radius `r`, with every point under the floor line
## (y > 0) raised onto it; [] when the disc lies under the floor. Pure (tested).
static func dome_points(c: Vector2, r: float, n: int = 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	if c.y - r >= 0.0:
		return out
	for i in n:
		var a := TAU * i / n
		var q := c + Vector2(cos(a), sin(a)) * r
		out.append(Vector2(q.x, minf(q.y, 0.0)))
	return out

## A dark soft shadow where the chest meets the floor, `w` px wide.
func _contact_shadow(w: float) -> void:
	for i in 3:
		var k := 1.0 - i * 0.25
		draw_set_transform(Vector2(0, 1), 0.0, Vector2(1.0, 0.18))
		draw_circle(Vector2.ZERO, w * 0.5 * k, Color(0, 0, 0, 0.16))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _sparks(sz: Vector2, col: Color, n: int) -> void:
	for i in maxi(n, 2):
		var ph := fmod(_gt * 0.55 + i * 0.37, 1.0)
		var x := sin(i * 2.3 + _gt * 0.7) * sz.x * 0.38
		var p := Vector2(x, -sz.y * 0.55 - ph * 46.0)
		draw_circle(p, 2.2 * (1.0 - ph) + 0.6, Color(col.lightened(0.3), 0.85 * (1.0 - ph)))

## The flash of the pop: rays fanning up and a bright core, fading over flash_t;
## a faint glow stays from the open chest after.
func _flash(sz: Vector2, col: Color, rays: int) -> void:
	var ft := open_t - float(_anim.get("shake_t", 0.5))
	var fl := float(_anim.get("flash_t", 0.9))
	var k := clampf(1.0 - ft / maxf(fl, 0.01), 0.0, 1.0)
	var c0 := Vector2(0, -sz.y * 0.7)
	if k > 0.0:
		var len := 70.0 + 150.0 * (1.0 - k * k) + 30.0 * rays / 14.0
		for i in rays:
			var a := -PI / 2.0 + (float(i) / maxf(rays - 1, 1) - 0.5) * 2.1 + sin(ft * 3.0 + i * 1.7) * 0.05
			var d := Vector2(cos(a), sin(a))
			var l := len * (0.7 + 0.3 * absf(sin(i * 2.1)))
			var nrm := Vector2(-d.y, d.x) * (7.0 + 5.0 * k)
			draw_polygon(PackedVector2Array([c0, c0 + d * l + nrm, c0 + d * l - nrm]),
				PackedColorArray([Color(col.lightened(0.5), 0.55 * k), Color(col, 0.0), Color(col, 0.0)]))
		_dome(c0, 34.0 + 60.0 * (1.0 - k), Color(col.lightened(0.4), 0.45 * k))
		_dome(c0, 16.0 + 10.0 * k, Color(1, 1, 0.92, 0.8 * k))
	var go := float(_anim.get("glow_open_t", 2.5))
	if ft < go:
		_dome(c0, sz.x * 0.55, Color(col, 0.18 * (1.0 - ft / go) + 0.06))
	else:
		_dome(c0, sz.x * 0.5, Color(col, 0.06))
