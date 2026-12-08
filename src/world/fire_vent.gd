## Жаровая отдушина (LD-1, legend `j`): a crack in a bridge pier that throws a
## column of fire vent_h_cells tall. Cycle vent_cycle s: idle, a vent_warn s
## telegraph (smoke and sparks), vent_burn s of fire that hurts once per burst.
## Numbers in tuning.json "level". The clock is pure (phase_at()).
class_name FireVent
extends Node2D

var world: World
var cell: float = 40.0
## Seconds into the cycle at start (vents of one room are out of step).
var offset: float = 0.0
var t: float = 0.0
var _hit: bool = false
var _glow: Node2D

## LD-9 B3 art (PieceArt): 2 telegraph frames (embers, smoke) and 4 of the
## pillar (rising, full, fading), each a stone well with what comes out of it.
const ART_WARN: String = "bridge/vent_warn"
const ART_BURN: String = "bridge/vent_burn"
## Rows of the art from this share of its height down are the stone well; the
## rest (flame, smoke) is stretched up to the column height.
const BASE_TOP: float = 0.67
## The pillar is drawn this much wider than the art (it is stretched tall).
const FLAME_W: float = 1.5
## Telegraph frames per second.
const WARN_FPS: float = 6.0
## Root of the art (tests point it elsewhere to check the fallback).
var art_root: String = PieceArt.DIR
var tex_warn: Array[Texture2D] = []
var tex_burn: Array[Texture2D] = []

## Loads the painted vent; false when any frame is missing (procedural fallback).
func load_art() -> bool:
	tex_warn = PieceArt.frames(ART_WARN, 2, art_root)
	tex_burn = PieceArt.frames(ART_BURN, 4, art_root)
	return has_art()

## True when every frame is painted.
func has_art() -> bool:
	return tex_warn.size() == 2 and tex_burn.size() == 4

## Burn frame (0..3) at `u` = share of the burn gone (0..1): rising, full, fading. Pure.
static func burn_frame(u: float) -> int:
	return clampi(int(floor(clampf(u, 0.0, 1.0) * 4.0)), 0, 3)

## Share of the current burn gone (0..1; 0 outside the burn).
func burn_progress() -> float:
	var lv := _lv()
	var cycle := float(lv.get("vent_cycle", 3.0))
	var burn := float(lv.get("vent_burn", 0.8))
	var u := fposmod(t + offset, cycle) - (cycle - burn)
	return clampf(u / maxf(burn, 0.01), 0.0, 1.0)

## The art frame shown now (the idle well is the first telegraph frame's well). Null without art.
func current_tex() -> Texture2D:
	if not has_art():
		return null
	match phase():
		"burn":
			return tex_burn[burn_frame(burn_progress())]
		"warn":
			return tex_warn[PieceArt.frame_at(t, 2, WARN_FPS)]
	return tex_warn[0]

## Phase at time `time` of a cycle of length `cycle` with `warn` s of telegraph
## and `burn` s of fire at its end: "idle", "warn" or "burn". Pure.
static func phase_at(time: float, cycle: float, warn: float, burn: float) -> String:
	var u := fposmod(time, cycle)
	if u >= cycle - burn:
		return "burn"
	if u >= cycle - burn - warn:
		return "warn"
	return "idle"

func _lv() -> Dictionary:
	return Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}

## Current phase.
func phase() -> String:
	var lv := _lv()
	return phase_at(t + offset, float(lv.get("vent_cycle", 3.0)), float(lv.get("vent_warn", 0.6)), float(lv.get("vent_burn", 0.8)))

## Column height px.
func height() -> float:
	return float(_lv().get("vent_h_cells", 4)) * cell

func _ready() -> void:
	z_index = 1
	load_art()
	_glow = Node2D.new()
	_glow.z_as_relative = false
	_glow.z_index = Ward.Z + 1
	_glow.draw.connect(_draw_glow)
	add_child(_glow)

func _physics_process(dt: float) -> void:
	t += dt
	var ph := phase()
	if ph != "burn":
		_hit = false
	var p := world.player if world else null
	if ph == "burn" and not _hit and p and is_instance_valid(p) and not p.dead:
		if absf(p.position.x - position.x) < cell * 0.5 + Player.W / 2.0 and p.position.y > position.y - height() and p.position.y <= position.y + 4.0:
			_hit = true
			var h := Hit.make(Hit.Kind.CONTACT, float(_lv().get("vent_dmg", 12.0)), position.x, 0.0)
			h.source = self
			p.hurt(h)
	queue_redraw()
	_glow.queue_redraw()

## Player-facing name (the run summary's «killed by»).
func title() -> String:
	return "Жаровая отдушина"

func _draw() -> void:
	var art := current_tex()
	if art:
		# the stone well on the deck
		var sz := PieceArt.size_of(art)
		var y0 := float(art.get_height()) * BASE_TOP
		var bh := (float(art.get_height()) - y0) * PieceArt.PX
		draw_texture_rect_region(art, Rect2(-sz.x * 0.5, -bh, sz.x, bh), Rect2(0, y0, art.get_width(), art.get_height() - y0))
		return
	draw_rect(Rect2(-cell * 0.35, -6, cell * 0.7, 6), Color("#120806"))
	draw_line(Vector2(-cell * 0.3, -3), Vector2(cell * 0.3, -3), Color("#e0662e", 0.7), 2.0)

func _draw_glow() -> void:
	var ph := phase()
	var art := current_tex()
	if art:
		if ph == "idle":
			# a vent always reads as one: a slow ember glow in its mouth
			var a := 0.25 + 0.15 * sin(t * 3.0 + offset)
			_glow.draw_circle(Vector2(0, -10), cell * 0.35, Color(1.0, 0.45, 0.15, a * 0.5))
			_glow.draw_circle(Vector2(0, -8), cell * 0.18, Color(1.0, 0.7, 0.3, a))
			return
		# what comes out of the well: smoke at its own size, fire up to the column height
		var sz := PieceArt.size_of(art)
		var y0 := float(art.get_height()) * BASE_TOP + 6.0
		var bh := (float(art.get_height()) * (1.0 - BASE_TOP)) * PieceArt.PX
		var top := -height() if ph == "burn" else -sz.y
		var fw := sz.x * (FLAME_W if ph == "burn" else 1.0)
		_glow.draw_texture_rect_region(art, Rect2(-fw * 0.5, top, fw, -bh + 3.0 - top), Rect2(0, 0, art.get_width(), y0))
		return
	if ph == "idle":
		_glow.draw_circle(Vector2(0, -6), cell * 0.25, Color(1.0, 0.45, 0.15, 0.2 + 0.1 * sin(t * 3.0 + offset)))
	if ph == "warn":
		for i in 4:
			var y := -fmod(t * 120.0 + i * 25.0, 100.0)
			_glow.draw_circle(Vector2(sin(t * 9.0 + i) * 6.0, y), 3.0, Color(1.0, 0.7, 0.3, 0.7))
		_glow.draw_rect(Rect2(-cell * 0.4, -8, cell * 0.8, 4), Color(1.0, 0.85, 0.3, 0.5 + 0.4 * sin(t * 30.0)))
	elif ph == "burn":
		var h := height()
		for i in 5:
			var w := cell * (0.5 - i * 0.07)
			var c := Color(1.0, 0.4 + i * 0.12, 0.1 + i * 0.05, 0.75 - i * 0.1)
			_glow.draw_colored_polygon(PackedVector2Array([Vector2(-w, 0), Vector2(w, 0), Vector2(sin(t * 20.0 + i) * 6.0, -h * (1.0 - i * 0.08))]), c)
