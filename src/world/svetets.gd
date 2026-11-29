## Светец (LD-2 «Свет сковывает», legend `Y`): an iron lamp stand of Кощеево
## царство. A hit (through its SvetetsTarget) or a Flare lights it for
## svetets_time s with a svetets_r px light; while it burns, light grates Q in
## its radius stand open and Истуканы in its light are frozen. Relighting a
## burning one restarts its time. A Brazier, so the Darkness and NavLight see it.
class_name Svetets
extends Brazier

func _ready() -> void:
	var lv: Dictionary = Tune.data.get("level", {}) if Tune.data.get("level") is Dictionary else {}
	burn_time = float(lv.get("svetets_time", 12.0))
	light_r = float(lv.get("svetets_r", 260.0))
	super._ready()

## The light's centre (world px) and radius: Vector3(x, y, r). Pure.
func light_circle() -> Vector3:
	return Vector3(position.x, position.y - 30.0, light_r)

func _draw() -> void:
	var iron := Color("#1a2220")
	var patina := Color("#9fe0c8")
	draw_line(Vector2(0, 0), Vector2(0, -46), iron, 5.0)
	draw_line(Vector2(-12, 0), Vector2(12, 0), iron, 5.0)
	draw_rect(Rect2(-12, -56, 24, 10), iron)
	draw_rect(Rect2(-12, -56, 24, 10), Color(patina, 0.6), false, 2.0)
	if not lit:
		for i in 3:
			draw_circle(Vector2(-6 + i * 6, -57), 2.0, Color(patina, 0.3 + 0.2 * sin(_t * 3.0 + i)))
		return
	var k := clampf(burn_t / maxf(burn_time, 0.01), 0.0, 1.0)
	for i in 5:
		var ph := fmod(_t * 1.7 + i * 0.37, 1.0)
		var x := -8.0 + i * 4.0 + sin(_t * 6.0 + i) * 2.0
		var hgt := (18.0 + 10.0 * sin(_t * 5.0 + i * 1.3)) * (0.5 + 0.5 * k)
		var c := Color(0.75, 1.0, 0.9, 0.9 - 0.5 * ph)
		draw_primitive(PackedVector2Array([Vector2(x - 5, -56), Vector2(x + 5, -56), Vector2(x, -56 - hgt * (1.0 - ph * 0.4))]),
			PackedColorArray([c, c, Color(1, 1, 1, 0.0)]), PackedVector2Array())
	draw_circle(Vector2(0, -60), 24.0, Color(patina, 0.15))

func _process(dt: float) -> void:
	super._process(dt)
	if _glint:
		_glint.queue_redraw()

## Over the darkness: cold embers when out, the patina flame and its halo when lit.
func _draw_glint() -> void:
	if not lit:
		for i in 3:
			_glint.draw_circle(Vector2(-6 + i * 6, -57), 2.0, Color(0.62, 0.88, 0.78, 0.25 + 0.2 * sin(_t * 3.0 + i)))
		return
	var k := clampf(burn_t / maxf(burn_time, 0.01), 0.0, 1.0)
	for r in [90.0, 60.0, 34.0]:
		_glint.draw_circle(Vector2(0, -60), r * (0.6 + 0.4 * k), Color(0.62, 0.88, 0.78, 0.06 + 0.04 * (90.0 - r) / 30.0))
	for i in 4:
		var ph := fmod(_t * 1.7 + i * 0.37, 1.0)
		var x := -6.0 + i * 4.0 + sin(_t * 6.0 + i) * 2.0
		var hgt := (18.0 + 10.0 * sin(_t * 5.0 + i * 1.3)) * (0.5 + 0.5 * k)
		_glint.draw_colored_polygon(PackedVector2Array([Vector2(x - 5, -56), Vector2(x + 5, -56), Vector2(x, -56 - hgt * (1.0 - ph * 0.4))]), Color(0.8, 1.0, 0.92, 0.85 - 0.5 * ph))
