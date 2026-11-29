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
	_glow = Node2D.new()
	_glow.z_as_relative = false
	_glow.z_index = Darkness.Z + 1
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
	draw_rect(Rect2(-cell * 0.35, -6, cell * 0.7, 6), Color("#120806"))
	draw_line(Vector2(-cell * 0.3, -3), Vector2(cell * 0.3, -3), Color("#e0662e", 0.7), 2.0)

func _draw_glow() -> void:
	var ph := phase()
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
