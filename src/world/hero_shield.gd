## «Щит героя» (LD-1, story bible §2.4): the hall landmark of Калинов мост, a
## hero's round shield hung on the hall's back wall with Горыныч's claw marks.
## A background prop without a mechanic; a placeholder drawing until the art
## of LD-9 lands (assets/art/props/hero_shield.webp is used when it exists).
class_name HeroShield
extends Node2D

const ART: String = "res://assets/art/props/hero_shield.webp"

var _tex: Texture2D

func _ready() -> void:
	z_index = -2
	_tex = load(ART) as Texture2D if ResourceLoader.exists(ART) else null

func _draw() -> void:
	var c := Vector2(0, -150)
	if _tex:
		var s := 200.0 / maxf(1.0, float(_tex.get_height()))
		draw_texture_rect(_tex, Rect2(c - Vector2(_tex.get_width(), _tex.get_height()) * s / 2.0, Vector2(_tex.get_width(), _tex.get_height()) * s), false)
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
