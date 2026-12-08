## A weapon lying on the floor (GDD weapons-and-loot §3.9, spawnArmsDrop): the
## label «взять: [приставка ·] название ★★☆» in its rarity colour and, when the
## hero stands by it, a comparison card (in hand vs on the floor: damage, speed,
## reach with up/down arrows, stars, affix). E swaps: the old weapon of that slot
## lies down here with its quality and affix; an empty slot just takes it.
## Loot-and-chests §3.4: a light column of its rarity colour (loot.json beam),
## a pop arc onto its spot, drop sounds, drawn over the room.
## The item itself is drawn in _draw (the stick shape after _draw_beam).
## Owner 2026-11-30: the drop and its beam draw behind the hero (Chest.Z); one
## line «взять: название ★★☆ ▲▼» shows over the hero's head (a tag node at
## Chest.TAG_Z), and the full comparison is the HUD LootCard at the screen edge.
class_name WeaponDrop
extends Node2D

## Emitted after a swap: the weapon taken and the one left (null if none).
signal taken(new_weapon: Weapon, old_weapon: Weapon)

var weapon: Weapon
var world: World
var near: bool = false
var _t: float = 0.0
## Loot-and-chests §3.4: seconds of the pop arc (it lands here from `pop_from`);
## >= beam.pop_t = resting. Set pop_from = Vector2.ZERO for no arc.
var pop_t: float = 0.0
var pop_from: Vector2 = Vector2(NAN, NAN)
var _beam: Dictionary = {}
## The one-line label over the hero's head (Chest.TAG_Z); it draws via _draw_tag.
var _tag: Node2D

func _ready() -> void:
	add_to_group(UiState.HINT_GROUP)
	z_index = Chest.Z  # behind the hero
	if _tag == null:
		_tag = Node2D.new()
		_tag.name = "Tag"
		_tag.z_as_relative = false
		_tag.z_index = Chest.TAG_Z
		_tag.draw.connect(_draw_tag)
		add_child(_tag)
	_beam = Tune.table("loot").get("beam", {})
	# Bug 5: a drop laid where its source stood (a boss in the air, an enemy
	# half in a wall) rests on the floor under that point, out of the rock.
	if world and world.level_room:
		position = world.level_room.rest_point(position)
	if is_nan(pop_from.x):
		var dx := float(_beam.get("pop_dx", 46))
		pop_from = Vector2(-dx if (get_instance_id() % 2 == 0) else dx, 0)
	var rar := weapon.rarity() if weapon else "c"
	var sid := &"loot_rare" if rar in ["e", "l"] else &"loot_drop"
	if Audio.has_sound(sid):
		Audio.play_at(sid, global_position)

## Beam row (loot.json beam) of this drop's rarity.
func beam() -> Dictionary:
	return _beam.get(weapon.rarity() if weapon else "c", {})

## Visual offset of the pop arc at time `t` (pop from `from`, height `h`, over `dur`).
static func pop_offset(t: float, from: Vector2, h: float, dur: float) -> Vector2:
	if dur <= 0.0 or t >= dur:
		return Vector2.ZERO
	var k := clampf(t / dur, 0.0, 1.0)
	return from * (1.0 - k) + Vector2(0, -4.0 * h * k * (1.0 - k))

func _physics_process(dt: float) -> void:
	_t += dt
	pop_t += dt
	var p := world.player if world else null
	near = p != null and is_instance_valid(p) and not p.dead and in_reach(p.position - position, Tune.f("drop_reach") * RodRunes.reach_mult(p.build))  # Тяга добычи
	if near and not p.scripted and Input.is_action_just_pressed(&"interact"):
		take()
	queue_redraw()
	if _tag:
		_tag.queue_redraw()

## Nested columns of the light beam (soft sides).
const BEAM_LAYERS: int = 4

## Height a hero may stand above or below the drop and still take it, px.
const REACH_Y: float = 90.0

## True when a hero at offset `d` from the drop can take it: within `reach`
## sideways and REACH_Y up or down (bug 5, location bugs 2026-12-08: only x
## was checked, so a drop was taken from the floor above or below). Pure (tested).
static func in_reach(d: Vector2, reach: float) -> bool:
	return absf(d.x) < reach and absf(d.y) < REACH_Y

## The weapon in the hero's hand in this drop's slot (null if empty).
func held() -> Weapon:
	var p := world.player if world else null
	if p == null or weapon == null:
		return null
	return p.sub if weapon.kind == Weapon.SUB else p.weapon

## Swaps with the hero's slot (§3.9 p.2-4).
func take() -> void:
	var p := world.player
	var new_w := weapon
	var old := p.equip(new_w)
	# Two hands (overhaul plan Б-2): the old main weapon goes to an empty second hand.
	if old != null and p.take_spare(old):
		old = null
	taken.emit(new_w, old)
	if old == null:
		queue_free()
	else:
		weapon = old

static func _star(ci: CanvasItem, c: Vector2, r: float, col: Color, filled: bool) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	if filled:
		PaintFx.colored_polygon(ci, pts, col)
	else:
		pts.append(pts[0])
		PaintFx.polyline(ci, pts, col, 1.5)

## Draws q of 3 stars from `at` (left), gold at ★★★, silver at ★★.
static func draw_stars(ci: CanvasItem, at: Vector2, q: int, r: float = 7.0) -> void:
	var col := Color("#ffd27a") if q >= 3 else (Color("#d8dde0") if q == 2 else Color("#d8cfb8"))
	for i in 3:
		_star(ci, at + Vector2(i * r * 2.3 + r, 0), r, col, i < q)

## An up (green) or down (red) arrow at `at`.
static func arrow(ci: CanvasItem, at: Vector2, up: bool) -> void:
	var col := Color("#8fe39a") if up else Color("#ff7a6a")
	var d := -1.0 if up else 1.0
	PaintFx.colored_polygon(ci, PackedVector2Array([at + Vector2(-6, -d * 5), at + Vector2(6, -d * 5), at + Vector2(0, d * 6)]), col)

func _draw() -> void:
	if weapon == null:
		return
	var col := weapon.colour()
	var off := pop_offset(pop_t, pop_from, float(_beam.get("pop_h", 70)), float(_beam.get("pop_t", 0.55)))
	var landed := off == Vector2.ZERO
	_draw_beam(col, landed)
	var y := -18.0 + (sin(_t * 3.0) * 4.0 if landed else 0.0)
	draw_set_transform(off, 0.0 if landed else pop_t * 14.0, Vector2.ONE)
	PaintFx.circle(self, Vector2(0, y), 30.0, Color(col, 0.16))
	PaintFx.circle(self, Vector2(0, y), 18.0, Color(col, 0.18))
	# Bug 13 (location bugs 2026-12-08): the drop's own painted floor art
	# (loot_art.json, one per weapon id); without it the body the hero holds
	# at a slant (TA-07), the old ink stick as the last fallback.
	var loot := loot_art(weapon.id)
	var art := {} if loot else Player.weapon_art("stick" if weapon.id == "stick" else weapon.body_id())
	if loot:
		var sz := loot_size(loot.get_size(), LOOT_W, LOOT_H)
		draw_set_transform(off + Vector2(0, y + 10), (0.0 if landed else pop_t * 14.0) - 0.12, Vector2.ONE)
		draw_texture_rect(loot, Rect2(-sz * 0.5 - Vector2(0, sz.y * 0.5 - 6.0), sz), false)
	elif not art.is_empty():
		var tex := art.tex as Texture2D
		var k := 56.0 / maxf(float(art.tip), 1.0)
		var dir := Vector2(1, -0.5).normalized()
		var grip := Vector2(-24, y + 12)
		draw_set_transform(off + grip, (0.0 if landed else pop_t * 14.0) + dir.angle(), Vector2(k, k))
		draw_texture(tex, -(art.grip as Vector2))
	else:
		PaintFx.line(self, Vector2(-22, y + 10), Vector2(22, y - 12), Color(0.02, 0.02, 0.03, 0.9), 8.0)
		PaintFx.line(self, Vector2(-22, y + 10), Vector2(22, y - 12), col.darkened(0.2), 5.0)
		PaintFx.line(self, Vector2(-22, y + 10), Vector2(-12, y + 5), Color("#6b4a2b"), 6.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## The label over the drop: stars and ▲▼ (damage, speed against the weapon in
## hand); by the drop also «взять: название» in the rarity colour over the hero's head.
func _draw_tag() -> void:
	if weapon == null or UiState.modal_open:
		return  # UX-8: no world hint under a modal screen
	if pop_offset(pop_t, pop_from, float(_beam.get("pop_h", 70)), float(_beam.get("pop_t", 0.55))) != Vector2.ZERO:
		return
	var col := weapon.colour()
	var label := Loc.f("взять: %s", [weapon.title()])
	if weapon.kind == Weapon.SUB:  # С-14: the remedy against this location's boss
		var wm := BossWeakRules.mark([String(weapon.row().get("lore_tag", ""))], BossWeakRules.target, BossWeakRules.table())
		label += (" · " + wm) if wm != "" else ""
	# Far: only the stars and arrows low over the drop (drops lie close, their
	# names would overlap); by the drop: the name line over the hero's head.
	var y := Chest.label_y() if near else -64.0
	if near:
		var fs := UiFont.px(17)
		WorldText.glow(_tag, Vector2(-200, y), Loc.t(label), HORIZONTAL_ALIGNMENT_CENTER, 400, fs, col)
	var cur := held()
	var arrows: Array = []
	if cur:
		var a := cur.card_stats()
		var b := weapon.card_stats()
		for key in ["dmg", "speed"]:
			if not is_equal_approx(float(a[key]), float(b[key])):
				arrows.append(float(b[key]) > float(a[key]))
	var sx := -22.0 - arrows.size() * 9.0
	draw_stars(_tag, Vector2(sx, y + 12), weapon.q, 6.0)
	for i in arrows.size():
		arrow(_tag, Vector2(sx + 52 + i * 16, y + 12), bool(arrows[i]))

## The rarity light column over the drop (loot.json beam): a soft gradient
## pillar, a bright core line and sparks rising in it; a ring on the floor.
func _draw_beam(col: Color, landed: bool) -> void:
	var b := beam()
	var h := float(b.get("h", 0))
	var w := float(b.get("w", 0))
	var grow := clampf(pop_t / maxf(float(_beam.get("pop_t", 0.55)) + 0.25, 0.01), 0.0, 1.0)
	var pulse := 0.85 + 0.15 * sin(_t * 3.4)
	draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.32))
	PaintFx.circle(self, Vector2.ZERO, 34.0 + w, Color(col, 0.22 * pulse))
	PaintFx.arc(self, Vector2.ZERO, 30.0 + w * 0.8, 0.0, TAU, 32, Color(col.lightened(0.3), 0.55 * pulse), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if h <= 0.0 or not landed:
		return
	h *= grow
	# Soft sides (bug 15, location bugs 2026-12-08: one flat trapezoid read as
	# a pale unfinished box): BEAM_LAYERS nested columns, each narrower and
	# brighter, so the light fades out sideways as well as upward.
	for li in BEAM_LAYERS:
		var f := 1.0 - float(li) / BEAM_LAYERS
		var la := 0.42 * pulse / BEAM_LAYERS * 1.6
		var cols := PackedColorArray([Color(col, 0.0), Color(col, 0.0), Color(col, la), Color(col, la)])
		draw_polygon(PackedVector2Array([Vector2(-w * 0.6 * f, -h), Vector2(w * 0.6 * f, -h), Vector2(w * f, 0), Vector2(-w * f, 0)]), cols)
	var core := PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(col.lightened(0.6), 0.75), Color(col.lightened(0.6), 0.75)])
	draw_polygon(PackedVector2Array([Vector2(-2, -h * 0.9), Vector2(2, -h * 0.9), Vector2(3, 0), Vector2(-3, 0)]), core)
	for i in int(b.get("sparks", 0)):
		var ph := fmod(_t * 0.6 + i * 0.41, 1.0)
		var x := sin(i * 1.9 + _t * 1.3) * w * 0.7
		PaintFx.circle(self, Vector2(x, -ph * h), 2.4 * (1.0 - ph) + 0.8, Color(col.lightened(0.4), 0.9 * (1.0 - ph)))

## Floor art of the drops (tools/asset-pipeline/loot/loot_art.py).
const LOOT_JSON: String = "res://assets/art/props/loot/loot_art.json"
## Largest size of the floor art, px: a long piece LOOT_W wide, a tall one LOOT_H tall.
const LOOT_W: float = 92.0
const LOOT_H: float = 60.0
static var _loot: Dictionary = {}
static var _loot_tex: Dictionary = {}

## The painted floor art of weapon `id`; null when it has none.
static func loot_art(id: String) -> Texture2D:
	if _loot.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOOT_JSON)) if FileAccess.file_exists(LOOT_JSON) else null
		_loot = d if d is Dictionary else { "_": "" }
	if not _loot_tex.has(id):
		var path := String(_loot.get(id, ""))
		_loot_tex[id] = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null
	return _loot_tex[id]

## Drawn size of floor art `tex_sz`: kept in proportion, at most `w` wide and
## `h` tall. Pure (tested).
static func loot_size(tex_sz: Vector2, w: float, h: float) -> Vector2:
	if tex_sz.x <= 0.0 or tex_sz.y <= 0.0:
		return Vector2.ZERO
	return tex_sz * minf(w / tex_sz.x, h / tex_sz.y)

static var _item_lines: Dictionary = {}

## Badge of a weapon with its own moveset (GD-04, weapons.json moves).
const OWN_MOVES: String = "Своя связка"

## The «Своя связка» plate at `pos` (left of its baseline), gold on dark.
static func _own_moves_badge(ci: CanvasItem, font: Font, pos: Vector2) -> void:
	var t := Loc.t(OWN_MOVES)
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(12)).x + 10.0
	PaintFx.rect(ci, Rect2(pos.x, pos.y - 11, w, 15), Color(0.35, 0.24, 0.06, 0.9))
	PaintFx.rect(ci, Rect2(pos.x, pos.y - 11, w, 15), Color("#ffd27a"), false, 1.0)
	ci.draw_string(font, Vector2(pos.x + 5, pos.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(12), Color("#ffd27a"))

## The lore line of weapon kind `id` (dialogue.json item_lines), "" when none.
static func item_line(id: String) -> String:
	if _item_lines.is_empty():
		_item_lines["_"] = ""
		for l: Dictionary in Tune.table("dialogue").get("item_lines", []):
			_item_lines[String(l.id)] = String(l.get("ru", ""))
	return String(_item_lines.get(id, ""))
