## Цепной маятник (LD-2, legend `M`): a weight on a chain hung from the
## ceiling cell, swinging with period pendulum_period s over ±pendulum_arc rad;
## the weight hurts the hero for trap_dmg × pendulum_dmg_mult (once per pass).
## Numbers in tuning.json "level". bob_at() is pure (tests).
class_name ChainPendulum
extends Node2D

var world: World
var cell: float = 40.0
var offset: float = 0.0
var t: float = 0.0
var _cd: float = 0.0

## LD-9 B7 art (PieceArt): the spiked weight and a chain tile repeated along
## the chain.
const ART_WEIGHT: String = "koschei/pendulum_weight"
const ART_LINK: String = "koschei/pendulum_link"
## The chain tile holds three links; the next tile starts on its third
## (its share of the tile height: one tile step).
const LINK_STEP: float = 0.54
## Root of the art (tests point it elsewhere to check the fallback).
var art_root: String = PieceArt.DIR
var tex_weight: Texture2D
var tex_link: Texture2D

## Loads the painted weight and chain; false when missing (procedural fallback).
func load_art() -> bool:
	tex_weight = PieceArt.tex(ART_WEIGHT, art_root)
	tex_link = PieceArt.tex(ART_LINK, art_root)
	return has_art()

## True when the weight and the chain tile are painted.
func has_art() -> bool:
	return tex_weight != null and tex_link != null

func _ready() -> void:
	load_art()

## Weight offset from the hang point at time `time`. Pure.
static func bob_at(time: float, period: float, arc: float, length: float) -> Vector2:
	var a := arc * sin(TAU * time / maxf(period, 0.01))
	return Vector2(sin(a), cos(a)) * length

func _lv() -> Dictionary:
	return Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}

func _bob() -> Vector2:
	var lv := _lv()
	return bob_at(t + offset, float(lv.get("pendulum_period", 2.4)), float(lv.get("pendulum_arc", 0.9)), float(lv.get("pendulum_len_cells", 4)) * cell)

## Player-facing name (the run summary's «killed by»).
func title() -> String:
	return "Цепной маятник"

func _physics_process(dt: float) -> void:
	t += dt
	_cd = maxf(0.0, _cd - dt)
	var p := world.player if world else null
	if _cd <= 0.0 and p and is_instance_valid(p) and not p.dead:
		var b := position + _bob()
		if (p.position + Vector2(0, -Player.H * 0.5)).distance_to(b) < 34.0:
			_cd = float(_lv().get("pendulum_period", 2.4)) * 0.5
			var h := Hit.make(Hit.Kind.CONTACT, Tune.f("trap_dmg") * float(_lv().get("pendulum_dmg_mult", 1.2)), b.x, 0.0)
			h.source = self
			p.hurt(h)
	queue_redraw()

func _draw() -> void:
	if has_art():
		_draw_art()
		return
	var b := _bob()
	var n := 10
	for i in n:
		var a := b * float(i) / n
		draw_circle(a, 3.0, Color("#3a4440"))
	draw_line(Vector2.ZERO, b, Color("#1a2220"), 2.0)
	draw_circle(b, 18.0, Color("#0f1414"))
	draw_circle(b, 15.0, Color("#3a4440"))
	draw_arc(b, 15.0, 0.0, TAU, 20, Color("#9fe0c8", 0.5), 2.0)

## The painted pendulum: chain tiles from the hang point down to the weight's
## top, the weight centred on the bob (where it hurts), all turned along the chain.
func _draw_art() -> void:
	var b := _bob()
	var ang := atan2(-b.x, b.y)
	var ln := b.length()
	var ws := PieceArt.size_of(tex_weight)
	var ls := PieceArt.size_of(tex_link)
	var top := ln - ws.y * 0.5 + 6.0
	draw_set_transform(Vector2.ZERO, ang, Vector2.ONE)
	var step := ls.y * LINK_STEP
	var y := 0.0
	while y < top:
		var h := minf(ls.y, top - y)
		draw_texture_rect_region(tex_link, Rect2(-ls.x * 0.5, y, ls.x, h), Rect2(0, 0, tex_link.get_width(), h / PieceArt.PX))
		y += step
	draw_texture_rect(tex_weight, Rect2(Vector2(-ws.x * 0.5, ln - ws.y * 0.5), ws), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
