## Связки поддержки (redesign plan У-3): a support enemy (pack_role support:
## Водяница, Огневица, Лесавка, Мара) shows its bond to every neighbour it
## buffs — an ink-outlined thread from its hands to the ally, in the buff's
## colour (tina shield green, haste rust, raised ice pale). Cut the thread by
## killing or interrupting the support. One node per level (World.start_level),
## drawn in level coordinates. Pure rule: links().
class_name SupportLinks
extends Node2D

const INK: Color = Color("#0e0a08")
## Buff → thread colour.
const COLOURS: Dictionary = { "tina": Color("#7fd6a0"), "haste": Color("#d08a4a"), "ice": Color("#bfe4ff") }

var _anim: float = 0.0

## The buff `e` carries now: "tina", "haste", "ice" or "".
static func buff_of(e: Enemy) -> String:
	if e.tina > 0.0:
		return "tina"
	if e.ice_copy:
		return "ice"
	if e.haste_t > 0.0:
		return "haste"
	return ""

## Threads to draw: supports = [{pos, pack}], allies = [{pos, pack, buff}];
## an ally with a buff gets a thread from the nearest support of its pack
## within `r` px. Returns [[from, to, buff]]. Pure.
static func links(supports: Array, allies: Array, r: float) -> Array:
	var out: Array = []
	for a: Dictionary in allies:
		if String(a.get("buff", "")) == "":
			continue
		var best: Variant = null
		var bd := r
		for s: Dictionary in supports:
			if int(s.pack) != int(a.pack):
				continue
			var d := (s.pos as Vector2).distance_to(a.pos)
			if d <= bd and d > 1.0:
				bd = d
				best = s.pos
		if best != null:
			out.append([best, a.pos, String(a.buff)])
	return out

func _process(dt: float) -> void:
	_anim += dt
	queue_redraw()

func _draw() -> void:
	if not is_inside_tree():
		return
	var table := Tune.table("enemies")
	var sup: Array = []
	var al: Array = []
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.dead or e.prop or e.boss:
			continue
		var c := e.center()
		if PackRecipes.role_of(e.kind_id, table) == "support":
			sup.append({ "pos": c + Vector2(0, -e.h * 0.25), "pack": e.pack })
		else:
			al.append({ "pos": c, "pack": e.pack, "buff": buff_of(e) })
	for l: Array in links(sup, al, float(Tune.data.get("support_link_r", 520.0))):
		var a: Vector2 = l[0]
		var b: Vector2 = l[1]
		var col: Color = COLOURS.get(l[2], Color.WHITE)
		var mid := (a + b) / 2.0 + Vector2(0, -30.0 + sin(_anim * 4.0) * 8.0)
		var pts := PackedVector2Array()
		for i in 9:
			var f := i / 8.0
			pts.append(a.lerp(mid, f).lerp(mid.lerp(b, f), f))
		draw_polyline(pts, INK, 6.0)
		draw_polyline(pts, Color(col, 0.85), 3.0)
		var bead := pts[int(fposmod(_anim * 6.0, 8.0))]
		draw_circle(bead, 5.0, INK)
		draw_circle(bead, 3.5, col)
