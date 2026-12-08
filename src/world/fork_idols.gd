## Crossroads idols (level review LR-24, GDD level-structure §3.8.5): every fork
## of a level gets its own painted idol (Велесов столб, Кикиморина прялка,
## берёза с лентами и идолом), stood on the fork's `H` spot, so the player
## knows each crossroads by it without a map. The three never repeat inside a
## level while there are no more forks than idols; the order turns with the
## level seed. Art: izba_art.json "idol/*" (tools/level-proto/izba_art.py).
## Numbers: izba_art.json look.idol_h (px tall). Visual only, behind the actors.
class_name ForkIdols
extends Node2D

const KINDS: Array[String] = ["idol/veles", "idol/kikimora", "idol/birch"]

var lr: LevelRoom
## [{pos: Vector2 (feet, world px), kind: String}]
var idols: Array = []
var _tex: Dictionary = {}
var _h: float = 240.0

## The idol kind of fork number `fi` of a level of seed `s`: a different kind
## for each fork until the kinds run out. Pure (tested).
static func kind_for(fi: int, s: int) -> String:
	return KINDS[posmod(fi + s, KINDS.size())]

## Adds the idols of LevelRoom `lr`'s forks to it.
static func attach(lr: LevelRoom) -> ForkIdols:
	var f := ForkIdols.new()
	f.lr = lr
	var d := IzbaHouse.load_data()
	f._h = float((d.get("look", {}) as Dictionary).get("idol_h", 240.0))
	var s := int(lr.level.get("seed", 0))
	var forks: Array = lr.level.get("forks", [])
	for fi in forks.size():
		var ri := int((forks[fi] as Dictionary).room)
		var room: Dictionary = lr.level.rooms[ri]
		var c := Vector2i(int(room.x) * lr.mw + 8, int(room.y) * lr.mh + 7)
		for m: Dictionary in lr.level.get("marks", []):
			if int(m.room) == ri and String(m.ch) == "H":
				c = m.c
		# Bug 21 (location bugs 2026-12-08): without an H mark the idol took a
		# fixed cell of the room, often air over a lower floor; it now stands
		# on the nearest standable floor.
		if not lr.standable(c):
			c = lr.stand_near(c, ri)
		var k := kind_for(fi, s)
		var e: Dictionary = d.get(k, {})
		var p := String(e.get("tex", ""))
		if p != "" and ResourceLoader.exists(p) and not f._tex.has(k):
			f._tex[k] = load(p)
		f.idols.append({ "pos": lr.cell_floor(c), "kind": k })
	lr.add_child(f)
	return f

func _ready() -> void:
	z_index = -1

func _draw() -> void:
	for it: Dictionary in idols:
		var t: Texture2D = _tex.get(String(it.kind))
		if t == null:
			continue
		var sz := t.get_size() * (_h / t.get_height())
		var p: Vector2 = it.pos
		draw_texture_rect(t, Rect2(p.x - sz.x * 0.5, p.y - sz.y + 6.0, sz.x, sz.y), false)
