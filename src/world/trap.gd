## A secret-pocket trap (GDD room-generation-and-doors §3.10): spikes rise from
## the floor, a log drops from the ceiling. Cycle idle -> warn (>= 0.5 s: glow)
## -> active (hurts the hero in its strip) -> idle. Numbers in tuning (trap_*).
## M1 Б-5: the active strip hurts walking enemies too (×trap_enemy_mult, a WALL
## hit, so it fills Надлом): knock them into the spikes.
class_name Trap
extends Node2D

var world: World
var kind: String = "spikes"

## Player-facing name of the trap (the run summary's «killed by»).
func title() -> String:
	return { "thorns": "Терновник", "spikes": "Колья", "log": "Бревно" }.get(kind, "Ловушка")
## Strip width px; position = left end on the floor.
var width: float = 80.0
var phase: String = "idle"
var t: float = 0.0
## Seconds into the cycle at start (traps of one pocket are out of step).
var offset: float = 0.0
var _hit: bool = false
## Enemy instance id -> seconds until this trap may hurt it again.
var _foe_cd: Dictionary = {}

var _art_low: Texture2D
var _art_high: Texture2D

func _ready() -> void:
	# loaded here, not in _draw (a texture first loaded in _draw stays blank)
	_art_low = spike_art(false)
	_art_high = spike_art(true)
	t = Tune.f("trap_idle") - offset
	if kind == "thorns":
		phase = "active"
		t = 0.0

## Advances the cycle by dt; returns the phase (pure; tests drive it).
func step(dt: float) -> String:
	if kind == "thorns":
		# Level thorns `^` (level-structure §3.2): always out, hurt again every thorn_cd.
		t -= dt
		if t <= 0.0 and _hit:
			_hit = false
		return phase
	t -= dt
	if t <= 0.0:
		match phase:
			"idle":
				phase = "warn"
				t += Tune.f("trap_warn")
			"warn":
				phase = "active"
				_hit = false
				t += Tune.f("trap_active")
			_:
				phase = "idle"
				t += Tune.f("trap_idle")
	return phase

## True when a body at (x, y) with half width `half_w` stands in the strip
## [left, left + strip_w] and at most `reach` above its floor `floor_y`. Pure.
static func in_strip(x: float, y: float, half_w: float, left: float, strip_w: float, floor_y: float, reach: float) -> bool:
	return x > left - half_w and x < left + strip_w + half_w and y > floor_y - reach and y <= floor_y + 4.0

## Walking enemies in the active strip take the trap's hit (Б-5).
func _hurt_foes(dt: float) -> void:
	for k: int in _foe_cd.keys():
		_foe_cd[k] = float(_foe_cd[k]) - dt
	if phase != "active" or world == null:
		return
	var reach := 50.0 if kind == "spikes" else 150.0
	var base := Tune.f("trap_dmg") if kind != "log" else Tune.f("log_dmg")
	if kind == "thorns":
		base = float((Tune.data.get("level", {}) as Dictionary).get("thorn_dmg", 10))
	var cd := float((Tune.data.get("level", {}) as Dictionary).get("thorn_cd", 0.6)) if kind == "thorns" else Tune.f("trap_active") + 0.05
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e.dead or e.flies or e.boss or float(_foe_cd.get(e.get_instance_id(), 0.0)) > 0.0:
			continue
		if not in_strip(e.position.x, e.position.y, e.w / 2.0, position.x, width, position.y, reach):
			continue
		_foe_cd[e.get_instance_id()] = cd
		var h := Hit.make(Hit.Kind.WALL, base * Tune.f("trap_enemy_mult"), position.x + width / 2.0, 0.0)
		h.source = self
		e.hurt(h)

func _physics_process(dt: float) -> void:
	step(dt)
	_hurt_foes(dt)
	var p := world.player if world else null
	if phase == "active" and not _hit and p and is_instance_valid(p) and not p.dead:
		var reach := 50.0 if kind == "spikes" else 150.0
		if p.position.x > position.x - Player.W / 2.0 and p.position.x < position.x + width + Player.W / 2.0 \
				and p.position.y > position.y - reach and p.position.y <= position.y + 4.0:
			_hit = true
			if kind == "thorns":
				t = float((Tune.data.get("level", {}) as Dictionary).get("thorn_cd", 0.6))
				var th := Hit.make(Hit.Kind.CONTACT, float((Tune.data.get("level", {}) as Dictionary).get("thorn_dmg", 10)), position.x + width / 2.0, 0.0)
				th.source = self
				p.hurt(th)
				return
			var h := Hit.make(Hit.Kind.CONTACT, Tune.f("trap_dmg") if kind == "spikes" else Tune.f("log_dmg"), position.x + width / 2.0, 0.0)
			h.source = self
			p.hurt(h)
	queue_redraw()

## Painted spikes ("low" sunk, "high" raised), null when missing.
static func spike_art(high: bool) -> Texture2D:
	var p := "res://assets/art/props/spikes_%s.webp" % ("high" if high else "low")
	return load(p) as Texture2D if ResourceLoader.exists(p) else null

## Tiles `tex` along the strip, `hgt` px tall, its base on the floor.
func _tile(tex: Texture2D, hgt: float) -> void:
	var w := tex.get_width() * hgt / tex.get_height()
	var n := maxi(1, int(round(width / w)))
	var step := width / n
	for i in n:
		draw_texture_rect(tex, Rect2(i * step - 2.0, -hgt + 4.0, step + 4.0, hgt), false)

func _draw() -> void:
	var art: Texture2D = null
	if kind != "log":
		art = _art_high if kind == "thorns" or phase == "active" else _art_low
	if art:
		var hgt := float((Tune.data.get("level", {}) as Dictionary).get("spike_art_h", 34.0))
		if kind == "spikes" and phase != "active":
			hgt *= 0.6
		_tile(art, hgt)
		if kind == "spikes" and phase == "warn":
			draw_rect(Rect2(0, -4, width, 4), Color(1.0, 0.85, 0.3, 0.5 + 0.4 * sin(t * 30.0)))
		return
	if kind == "thorns":
		var n := int(width / 14.0)
		for i in n:
			var x := i * 14.0 + 1.0
			var hgt := 22.0 + Room._h(i, int(position.x)) * 14.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + 6, -hgt), Vector2(x + 13, 0)]), Color("#3b2a22"))
			draw_line(Vector2(x + 6, -hgt), Vector2(x + 6, -hgt * 0.5), Color("#c9b38a", 0.7), 1.5)
		return
	var warn := Color(1.0, 0.85, 0.3, 0.5 + 0.4 * sin(t * 30.0))
	if kind == "spikes":
		var up := 34.0 if phase == "active" else (8.0 if phase == "warn" else 3.0)
		var n := int(width / 16.0)
		for i in n:
			var x := i * 16.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + 8, -up), Vector2(x + 16, 0)]), Color("#b9c2c9"))
		if phase == "warn":
			draw_rect(Rect2(0, -4, width, 4), warn)
	else:
		var y := -150.0 if phase != "active" else -150.0 + minf(1.0, (Tune.f("trap_active") - t) / 0.15) * 110.0
		draw_line(Vector2(width / 2.0, -200), Vector2(width / 2.0, y), Color("#6b5a3a"), 2.0)
		draw_rect(Rect2(0, y, width, 36), Color("#6b4524"))
		if phase == "warn":
			draw_rect(Rect2(0, y, width, 36), warn, false, 3.0)
			draw_rect(Rect2(0, -6, width, 6), Color(warn, 0.4))
