## A secret-pocket trap (GDD room-generation-and-doors §3.10): spikes rise from
## the floor, a log drops from the ceiling. Cycle idle -> warn (>= 0.5 s: glow)
## -> active (hurts the hero in its strip) -> idle. Numbers in tuning (trap_*).
## M1 Б-5: the active strip hurts walking enemies too (×trap_enemy_mult, a WALL
## hit, so it fills Надлом): knock them into the spikes.
class_name Trap
extends Node2D

## Group of all traps (EnvExecution looks for thorns near a broken enemy, СВ-3).
const GROUP: StringName = &"traps"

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
## Side (-1 left, 1 right) of the strip the hero was last on outside it: a
## thorn hit puts him back out on that side.
var _hero_side: float = -1.0
## Enemy instance id -> seconds until this trap may hurt it again.
var _foe_cd: Dictionary = {}

var _art_low: Texture2D
var _art_high: Texture2D

func _ready() -> void:
	add_to_group(GROUP)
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

## How far above its floor a trap of `kind` reaches (px): thorns and spikes
## level.spike_hit_h, a little under the painted tips (spike_art_h, drawn 4 px
## into the floor), so feet over the points are safe; a log 150.
static func reach_of(trap_kind: String) -> float:
	if trap_kind == "thorns" or trap_kind == "spikes":
		return float((Tune.data.get("level", {}) as Dictionary).get("spike_hit_h", 24.0))
	return 150.0

## Half width of the hero's feet for a spike hit: the body's half width less
## level.spike_hit_inset, so a toe over the strip's very edge is not a hit.
static func feet_half_w(trap_kind: String) -> float:
	if trap_kind == "log":
		return Player.W / 2.0
	return maxf(2.0, Player.W / 2.0 - float((Tune.data.get("level", {}) as Dictionary).get("spike_hit_inset", 6.0)))

## The x just outside the strip [left, left + strip_w] on `side` (-1 left,
## 1 right) for a body of half width `half_w` (thorns put the hero back out the
## way he came, like spikes in platformers). Pure.
static func out_x(side: float, left: float, strip_w: float, half_w: float) -> float:
	return left - half_w - 2.0 if side < 0.0 else left + strip_w + half_w + 2.0

## Puts the hero just out of the bush on the side he came from; the other side
## when a wall stands there.
func _push_out(p: Player) -> void:
	for side: float in [_hero_side, -_hero_side]:
		var to := Vector2(out_x(side, position.x, width, Player.W / 2.0), p.position.y)
		if not p.test_move(p.global_transform, to - p.position):
			p.position = to
			p.velocity.x = side * absf(p.velocity.x)
			return

## Walking enemies in the active strip take the trap's hit (Б-5).
func _hurt_foes(dt: float) -> void:
	for k: int in _foe_cd.keys():
		_foe_cd[k] = float(_foe_cd[k]) - dt
	if phase != "active" or world == null:
		return
	var reach := reach_of(kind)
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
	if p and is_instance_valid(p) and not p.dead and not in_strip(p.position.x, p.position.y, Player.W / 2.0, position.x, width, position.y, INF):
		_hero_side = signf(p.position.x - (position.x + width / 2.0))
	if phase == "active" and not _hit and p and is_instance_valid(p) and not p.dead:
		var reach := reach_of(kind)
		if in_strip(p.position.x, p.position.y, feet_half_w(kind), position.x, width, position.y, reach):
			_hit = true
			if kind == "thorns":
				t = float((Tune.data.get("level", {}) as Dictionary).get("thorn_cd", 0.6))
				# from the far side, so the hurt knock carries him back the way he came
				var th := Hit.make(Hit.Kind.CONTACT, float((Tune.data.get("level", {}) as Dictionary).get("thorn_dmg", 10)), position.x + width / 2.0 - _hero_side * width, 0.0)
				th.source = self
				if p.hurt(th) > 0.0:
					_push_out(p)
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
			PaintFx.rect(self, Rect2(0, -4, width, 4), Color(1.0, 0.85, 0.3, 0.5 + 0.4 * sin(t * 30.0)))
		return
	if kind == "thorns":
		var n := int(width / 14.0)
		for i in n:
			var x := i * 14.0 + 1.0
			var hgt := 22.0 + Room._h(i, int(position.x)) * 14.0
			PaintFx.colored_polygon(self, PackedVector2Array([Vector2(x, 0), Vector2(x + 6, -hgt), Vector2(x + 13, 0)]), Color("#3b2a22"))
			PaintFx.line(self, Vector2(x + 6, -hgt), Vector2(x + 6, -hgt * 0.5), Color("#c9b38a", 0.7), 1.5)
		return
	var warn := Color(1.0, 0.85, 0.3, 0.5 + 0.4 * sin(t * 30.0))
	if kind == "spikes":
		var up := 34.0 if phase == "active" else (8.0 if phase == "warn" else 3.0)
		var n := int(width / 16.0)
		for i in n:
			var x := i * 16.0
			PaintFx.colored_polygon(self, PackedVector2Array([Vector2(x, 0), Vector2(x + 8, -up), Vector2(x + 16, 0)]), Color("#b9c2c9"))
		if phase == "warn":
			PaintFx.rect(self, Rect2(0, -4, width, 4), warn)
	else:
		var y := -150.0 if phase != "active" else -150.0 + minf(1.0, (Tune.f("trap_active") - t) / 0.15) * 110.0
		_draw_log(y)
		if phase == "warn":
			PaintFx.rect(self, Rect2(0, y, width, 36), warn, false, 3.0)
			PaintFx.rect(self, Rect2(0, -6, width, 6), Color(warn, 0.4))


## The hanging log in the comic style of the master image (final review: it
## was a flat brown box): two ropes, a round-ended trunk with a thick dark
## ink line, bark stripes, a lit top edge and sawn end rings.
## The painted hanging log (PC art, visual audit 2026-12-02).
const LOG_TEX: String = "res://assets/art/props/trap_log.png"
var _log_tex: Texture2D

func _draw_log(y: float) -> void:
	var ink := Color("#0e0a08")
	var rope := Color("#8a7448")
	for rx: float in [width * 0.25, width * 0.75]:
		PaintFx.line(self, Vector2(rx, -200), Vector2(rx, y + 4), ink, 4.0)
		PaintFx.line(self, Vector2(rx, -200), Vector2(rx, y + 4), rope, 2.0)
	var h := 36.0
	if ResourceLoader.exists(LOG_TEX):
		# Visual audit 2026-12-02: the painted log (PC art) over the ropes.
		if _log_tex == null:
			_log_tex = load(LOG_TEX) as Texture2D
		var lh := h * 1.5
		draw_texture_rect(_log_tex, Rect2(-6.0, y + h * 0.5 - lh * 0.5, width + 12.0, lh), false)
		return
	var r := h / 2.0
	var body := Rect2(r, y, maxf(0.0, width - h), h)
	# ink outline first, one pass wider than the trunk
	PaintFx.rect(self, body.grow_individual(0, 3, 0, 3), ink)
	PaintFx.circle(self, Vector2(r, y + r), r + 3.0, ink)
	PaintFx.circle(self, Vector2(width - r, y + r), r + 3.0, ink)
	PaintFx.rect(self, body, Color("#5a3a20"))
	PaintFx.circle(self, Vector2(width - r, y + r), r, Color("#5a3a20"))
	PaintFx.rect(self, Rect2(body.position.x, y + 4, body.size.x, 7), Color("#8a5e34"))  # moonlit top
	var n := int(body.size.x / 14.0)
	for i in n:
		var x := r + 7.0 + i * 14.0
		var j := Room._h(i, int(position.x)) * 6.0
		PaintFx.line(self, Vector2(x, y + 14 + j * 0.3), Vector2(x + 9, y + 15 + j * 0.3), Color("#2e1d10"), 2.0)
		PaintFx.line(self, Vector2(x - 4, y + 24 + j * 0.5), Vector2(x + 5, y + 26 + j * 0.5), Color("#2e1d10"), 2.0)
	# the sawn end: light wood with rings
	PaintFx.circle(self, Vector2(r, y + r), r, Color("#c8a06a"))
	PaintFx.arc(self, Vector2(r, y + r), r * 0.62, 0.0, TAU, 20, Color("#8a6238"), 2.0)
	PaintFx.arc(self, Vector2(r, y + r), r * 0.3, 0.0, TAU, 14, Color("#8a6238"), 2.0)
	PaintFx.arc(self, Vector2(r, y + r), r, 0.0, TAU, 24, ink, 3.0)
