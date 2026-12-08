## «Щит героя» (LD-1, story bible §2.4): the hall landmark of Калинов мост, a
## hero's round shield hung on the hall's back wall with Горыныч's claw marks.
## A background prop without a mechanic: the LD-9 B4 art (the split shield in
## the deck's rubble, standing on the floor) when it exists, else a placeholder
## drawing of the shield hung on the wall.
class_name HeroShield
extends Node2D

## LD-9 B4 art (PieceArt).
const ART: String = "bridge/hero_shield"
## Drawn size per game size of the art (LD-9: 120 px wide; set by eye against
## the hero, see production/qa/evidence/levels/ld9-bridge-shield.png).
const ART_SCALE: float = 2.0

## Root of the art (tests point it elsewhere to check the fallback).
var art_root: String = PieceArt.DIR
var tex: Texture2D

## Loads the painted landmark; false when it is missing (procedural fallback).
func load_art() -> bool:
	tex = PieceArt.tex(ART, art_root)
	return tex != null

func _ready() -> void:
	z_index = -2
	load_art()

func _draw() -> void:
	var c := Vector2(0, -150)
	if tex:
		var sz := PieceArt.size_of(tex) * ART_SCALE
		draw_circle(Vector2(0, -sz.y * 0.45), sz.x * 0.6, Color(1.0, 0.55, 0.25, 0.05))
		draw_texture_rect(tex, Rect2(Vector2(-sz.x * 0.5, -sz.y + 4.0), sz), false)
		return
	# two crossed spears behind
	draw_line(c + Vector2(-110, 90), c + Vector2(110, -90), Color("#2a1a16"), 6.0)
	draw_line(c + Vector2(110, 90), c + Vector2(-110, -90), Color("#2a1a16"), 6.0)
	draw_circle(c, 78.0, Color("#120806"))
	draw_circle(c, 72.0, Color("#6a2a18"))
	draw_arc(c, 72.0, 0.0, TAU, 48, Color("#c08a4a"), 6.0)
	draw_arc(c, 44.0, 0.0, TAU, 40, Color("#8a5a32"), 3.0)
	draw_circle(c, 16.0, Color("#c08a4a"))
	# claw marks of the Serpent
	for i in 3:
		var o := Vector2(-30 + i * 18, -40)
		draw_line(c + o, c + o + Vector2(24, 70), Color("#120806"), 4.0)
	draw_circle(c, 120.0, Color(1.0, 0.55, 0.25, 0.06))
