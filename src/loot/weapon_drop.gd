## A weapon lying on the floor (GDD weapons-and-loot §3.9, spawnArmsDrop): the
## label «взять: [приставка ·] название ★★☆» in its rarity colour and, when the
## hero stands by it, a comparison card (in hand vs on the floor: damage, speed,
## reach with up/down arrows, stars, affix). E swaps: the old weapon of that slot
## lies down here with its quality and affix; an empty slot just takes it.
## Loot-and-chests §3.4: a light column of its rarity colour (loot.json beam),
## a pop arc onto its spot, drop sounds, drawn above the darkness and lighting it.
## The item itself is drawn in _draw (the stick shape after _draw_beam).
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

const CARD_W: float = 440.0

func _ready() -> void:
	add_to_group(UiState.HINT_GROUP)
	add_to_group(&"vfx_lights")
	z_index = Darkness.Z + 1  # the beam and the card read through a dark cave
	_beam = Tune.table("loot").get("beam", {})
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

## The drop lights the darkness in its rarity's radius (group vfx_lights).
func light_spots() -> Array[Vector4]:
	if not Chest._near_hero(world, global_position):
		return []
	var r := float(beam().get("light_r", 60))
	return [Vector4(global_position.x, global_position.y - 30.0, r, 0.85)]

func _physics_process(dt: float) -> void:
	_t += dt
	pop_t += dt
	var p := world.player if world else null
	near = p != null and is_instance_valid(p) and not p.dead and absf(p.position.x - position.x) < Tune.f("drop_reach") * RodRunes.reach_mult(p.build)  # Тяга добычи
	if near and not p.scripted and Input.is_action_just_pressed(&"interact"):
		take()
	queue_redraw()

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
		ci.draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		ci.draw_polyline(pts, col, 1.5)

## Draws q of 3 stars from `at` (left), gold at ★★★, silver at ★★.
static func draw_stars(ci: CanvasItem, at: Vector2, q: int, r: float = 7.0) -> void:
	var col := Color("#ffd27a") if q >= 3 else (Color("#d8dde0") if q == 2 else Color("#d8cfb8"))
	for i in 3:
		_star(ci, at + Vector2(i * r * 2.3 + r, 0), r, col, i < q)

static func _arrow(ci: CanvasItem, at: Vector2, up: bool) -> void:
	var col := Color("#8fe39a") if up else Color("#ff7a6a")
	var d := -1.0 if up else 1.0
	ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -d * 5), at + Vector2(6, -d * 5), at + Vector2(0, d * 6)]), col)

func _draw() -> void:
	if weapon == null:
		return
	var font := UiFont.get_font()
	var col := weapon.colour()
	var off := pop_offset(pop_t, pop_from, float(_beam.get("pop_h", 70)), float(_beam.get("pop_t", 0.55)))
	var landed := off == Vector2.ZERO
	_draw_beam(col, landed)
	var y := -18.0 + (sin(_t * 3.0) * 4.0 if landed else 0.0)
	draw_set_transform(off, 0.0 if landed else pop_t * 14.0, Vector2.ONE)
	draw_circle(Vector2(0, y), 30.0, Color(col, 0.16))
	draw_circle(Vector2(0, y), 18.0, Color(col, 0.18))
	draw_line(Vector2(-22, y + 10), Vector2(22, y - 12), Color(0.02, 0.02, 0.03, 0.9), 8.0)
	draw_line(Vector2(-22, y + 10), Vector2(22, y - 12), col.darkened(0.2), 5.0)
	draw_line(Vector2(-22, y + 10), Vector2(-12, y + 5), Color("#6b4a2b"), 6.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not landed:
		return
	if UiState.modal_open:
		return  # UX-8: no world hint under a modal screen
	var label := Loc.f("взять: %s", [weapon.title()])
	if weapon.kind == Weapon.SUB:  # С-14: the remedy against this location's boss
		var wm := BossWeakRules.mark([String(weapon.row().get("lore_tag", ""))], BossWeakRules.target, BossWeakRules.table())
		label += (" · " + wm) if wm != "" else ""
	draw_string(font, Vector2(-160, -60), Loc.t(label), HORIZONTAL_ALIGNMENT_CENTER, 320, UiFont.px(15), col)
	draw_stars(self, Vector2(-22, -48), weapon.q, 6.0)
	if near:
		_draw_card(font)

## The rarity light column over the drop (loot.json beam): a soft gradient
## pillar, a bright core line and sparks rising in it; a ring on the floor.
func _draw_beam(col: Color, landed: bool) -> void:
	var b := beam()
	var h := float(b.get("h", 0))
	var w := float(b.get("w", 0))
	var grow := clampf(pop_t / maxf(float(_beam.get("pop_t", 0.55)) + 0.25, 0.01), 0.0, 1.0)
	var pulse := 0.85 + 0.15 * sin(_t * 3.4)
	draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.32))
	draw_circle(Vector2.ZERO, 34.0 + w, Color(col, 0.22 * pulse))
	draw_arc(Vector2.ZERO, 30.0 + w * 0.8, 0.0, TAU, 32, Color(col.lightened(0.3), 0.55 * pulse), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if h <= 0.0 or not landed:
		return
	h *= grow
	var cols := PackedColorArray([Color(col, 0.0), Color(col, 0.0), Color(col, 0.42 * pulse), Color(col, 0.42 * pulse)])
	draw_polygon(PackedVector2Array([Vector2(-w * 0.6, -h), Vector2(w * 0.6, -h), Vector2(w, 0), Vector2(-w, 0)]), cols)
	var core := PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(col.lightened(0.6), 0.75), Color(col.lightened(0.6), 0.75)])
	draw_polygon(PackedVector2Array([Vector2(-2, -h * 0.9), Vector2(2, -h * 0.9), Vector2(3, 0), Vector2(-3, 0)]), core)
	for i in int(b.get("sparks", 0)):
		var ph := fmod(_t * 0.6 + i * 0.41, 1.0)
		var x := sin(i * 1.9 + _t * 1.3) * w * 0.7
		draw_circle(Vector2(x, -ph * h), 2.4 * (1.0 - ph) + 0.8, Color(col.lightened(0.4), 0.9 * (1.0 - ph)))

static var _item_lines: Dictionary = {}

## Badge of a weapon with its own moveset (GD-04, weapons.json moves).
const OWN_MOVES: String = "Своя связка"

## The «Своя связка» plate at `pos` (left of its baseline), gold on dark.
static func _own_moves_badge(ci: CanvasItem, font: Font, pos: Vector2) -> void:
	var t := Loc.t(OWN_MOVES)
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(12)).x + 10.0
	ci.draw_rect(Rect2(pos.x, pos.y - 11, w, 15), Color(0.35, 0.24, 0.06, 0.9))
	ci.draw_rect(Rect2(pos.x, pos.y - 11, w, 15), Color("#ffd27a"), false, 1.0)
	ci.draw_string(font, Vector2(pos.x + 5, pos.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(12), Color("#ffd27a"))

## The lore line of weapon kind `id` (dialogue.json item_lines), "" when none.
static func item_line(id: String) -> String:
	if _item_lines.is_empty():
		_item_lines["_"] = ""
		for l: Dictionary in Tune.table("dialogue").get("item_lines", []):
			_item_lines[String(l.id)] = String(l.get("ru", ""))
	return String(_item_lines.get(id, ""))

func _draw_card(font: Font) -> void:
	var cur := held()
	var x0 := -CARD_W / 2.0
	var top := -300.0
	draw_rect(Rect2(x0, top, CARD_W, 220), Color(0.04, 0.06, 0.07, 0.9))
	draw_rect(Rect2(x0, top, CARD_W, 220), Color(weapon.colour(), 0.8), false, 2.0)
	var cx := [x0 + 130.0, x0 + 300.0]
	draw_string(font, Vector2(x0 + 12, top + 22), Loc.t("E — взять"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(14), Color(1, 1, 1, 0.75))
	draw_string(font, Vector2(cx[0], top + 22), Loc.t("в руках"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(14), Color(1, 1, 1, 0.6))
	draw_string(font, Vector2(cx[1], top + 22), Loc.t("на полу"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(14), Color(1, 1, 1, 0.6))
	var ws: Array = [cur, weapon]
	for i in 2:
		var w: Weapon = ws[i]
		if w == null:
			draw_string(font, Vector2(cx[i], top + 46), Loc.t("пусто"), HORIZONTAL_ALIGNMENT_LEFT, 150, UiFont.px(14), Color(1, 1, 1, 0.5))
			continue
		draw_string(font, Vector2(cx[i], top + 46), Loc.t(String(w.row().get("name", w.id))), HORIZONTAL_ALIGNMENT_LEFT, 160, UiFont.px(15), w.colour())
		draw_stars(self, Vector2(cx[i], top + 60), w.q, 6.0)
		if w.kind == Weapon.ARM and w.own_moves():
			_own_moves_badge(self, font, Vector2(cx[i] + 52, top + 52))
		var af := String(w.affix_row().get("name", "—"))
		draw_string(font, Vector2(cx[i], top + 172), Loc.t(af), HORIZONTAL_ALIGNMENT_LEFT, 160, UiFont.px(13), Color("#ffd27a") if w.affix != "" else Color(1, 1, 1, 0.4))
		if w.kind == Weapon.ARM:
			draw_string(font, Vector2(cx[i], top + 185), Loc.t(CritRules.describe(w.crit())), HORIZONTAL_ALIGNMENT_LEFT, 170, UiFont.px(12), Color("#f0c24a"))
	var a: Dictionary = cur.card_stats() if cur else { "dmg": 0.0, "speed": 0.0, "reach": 0.0 }
	var b: Dictionary = weapon.card_stats()
	var rows := [["Урон", "dmg", "%.1f"], ["Скорость", "speed", "%.2f/с"]]
	if weapon.kind == Weapon.ARM:
		rows.append(["Дальность", "reach", "%d px"])
	for j in rows.size():
		var ry := top + 92 + j * 24.0
		var key: String = rows[j][1]
		draw_string(font, Vector2(x0 + 12, ry), Loc.t(rows[j][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(14), Color(1, 1, 1, 0.8))
		var fmt: String = rows[j][2]
		draw_string(font, Vector2(cx[0], ry), Loc.t((fmt % (int(a[key]) if key == "reach" else a[key])) if cur else "—"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(14), Color.WHITE)
		draw_string(font, Vector2(cx[1], ry), Loc.t(fmt % (int(b[key]) if key == "reach" else b[key])), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(14), Color.WHITE)
		if not is_equal_approx(float(a[key]), float(b[key])):
			_arrow(self, Vector2(cx[1] + 100, ry - 5), float(b[key]) > float(a[key]))
	# QA-05: each part of the tip is translated before it is glued.
	var tip := Loc.t(String(weapon.row().get("tip", "")))
	if weapon.kind == Weapon.ARM and weapon.own_moves():
		tip = Loc.t(OWN_MOVES) + " · " + tip  # GD-04: «Своя связка» heads the tip
	if weapon.kind == Weapon.SUB and world and world.player:
		var g := world.player.build.slot_god("strike")
		var gname := Loc.t(String((Tune.table("gods").get(g, {}) as Dictionary).get("name", "")) if g != "" and g != "rod" else "нет")
		tip += Loc.t(" · состояние: бог слота Удар (%s)") % gname
	var need := String(weapon.row().get("needs_god", ""))
	var tcol := Color(1, 1, 1, 0.7)
	if need != "" and world and world.player and not need in world.player.build.gods_taken():
		tip += Loc.t(" · нужен %s") % Loc.t(String((Tune.table("gods").get(need, {}) as Dictionary).get("name", need)))
		tcol = Color("#ff7a6a")
	draw_string(font, Vector2(x0 + 12, top + 200), Loc.t(tip), HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 24, UiFont.px(12), tcol)
	# fix-plan P1-14: the weapon's line of lore (dialogue.json item_lines) under the card.
	var lore := item_line(weapon.id)
	if lore != "":
		draw_rect(Rect2(x0, top + 220, CARD_W, 26), Color(0.04, 0.06, 0.07, 0.9))
		draw_string(font, Vector2(x0 + 12, top + 238), "«%s»" % Loc.t(lore), HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 24, UiFont.px(12), Color("#c8b890"))
