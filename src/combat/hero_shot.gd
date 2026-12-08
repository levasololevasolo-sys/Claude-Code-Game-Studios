## Things the hero's secondary weapons put into the world (GDD weapons-and-loot
## §3.4): flying shots (bow, javelin, sling, crossbow), the powder pot (arc, then
## a blast), returning axes, the bear trap, the spike strip and the shooter idol.
## Every hit goes through Player.sub_hit() (damage + Strike-slot god status).
## Numbers come from the weapon's subweapons.json row. Look: painted pieces
## with a soft shade, a gold glow and a trail (SubFx); the trap snaps shut, the
## spikes and the idol rise out of the floor and sink back.
class_name HeroShot
extends Node2D

var hero: Player
var weapon: Weapon
## shot | bomb | axe | trap | spikes | totem
var mode: String = "shot"
var vel: Vector2 = Vector2.ZERO
var gravity: float = 0.0
var r: float = 8.0
var life: float = 1.0
var age: float = 0.0
var face: int = 1
## Enemies already hit (per flight; the axe clears it when it turns back).
var hit_set: Array[Enemy] = []
## Enemies that already got the status from this placement (spikes, §5 p.10).
var status_set: Array[Enemy] = []
var _tick_t: float = 0.0
var _turned: bool = false
var _done: bool = false
## The trap has bitten: no more logic, only its shut look for spent_time s.
var _spent: bool = false
## Seconds since the idol last fired (its eye flares).
var _fired_t: float = 9.0
## Where the shot stopped against a wall (a shot that only ran out of life
## leaves nothing).
var _blocked: bool = false
var _shade: Node2D
var _glow: Node2D

## Seconds the shut trap stays after it bit.
const SPENT_TIME: float = 0.55

## True when this shot's look is painted art (its piece exists).
func painted() -> bool:
	match mode:
		"shot", "axe", "bomb":
			return SubFx.has(_piece())
		"trap":
			return SubFx.has("trap_open") and SubFx.has("trap_shut")
		"spikes":
			return SubFx.has("spikes_high")
		"totem":
			return SubFx.has("idol")
	return false

## The painted piece of a flying shot.
func _piece() -> String:
	if mode == "axe":
		return "axe"
	if mode == "bomb":
		return "pot"
	return String(SubFx.SHOT_PIECE.get(weapon.id if weapon else "bow", "arrow"))

func _ready() -> void:
	z_index = 1
	if mode in ["shot", "axe", "bomb"]:
		# under the painted piece: a dark soft shade, then the gold glow and trail
		_shade = ShotShade.new()
		_shade.shot = self
		_shade.show_behind_parent = true
		add_child(_shade)
		_glow = ShotGlow.new()
		_glow.shot = self
		_glow.show_behind_parent = true
		_glow.material = SubFx.add_mat()
		add_child(_glow)
	if mode == "bomb":
		add_child(_fuse())

## The lit fuse of the powder pot: gold sparks spitting from its mouth.
func _fuse() -> CPUParticles2D:
	var e := CPUParticles2D.new()
	e.amount = 14
	e.lifetime = 0.3
	e.local_coords = false
	e.position = Vector2(0, -SubFx.shot_len("pot") * 0.5)
	e.direction = Vector2(0, -1)
	e.spread = 70.0
	e.initial_velocity_min = 60.0
	e.initial_velocity_max = 160.0
	e.gravity = Vector2(0, 300)
	e.texture = Atmosphere.dot()
	e.scale_amount_min = 0.06
	e.scale_amount_max = 0.14
	e.color = SubFx.gold().lerp(Color(1.0, 0.6, 0.2), 0.4)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	e.color_ramp = ramp
	e.material = SubFx.add_mat()
	e.emitting = true
	return e

func _row() -> Dictionary:
	return weapon.row()

func _physics_process(dt: float) -> void:
	if hero == null or not is_instance_valid(hero):
		queue_free()
		return
	var w := hero.world
	if w and w.hitstop > 0.0:
		return
	if w:
		dt *= w.time_mult()
	age += dt
	life -= dt
	_fired_t += dt
	if _spent:
		if life <= 0.0:
			queue_free()
		queue_redraw()
		return
	match mode:
		"shot", "axe":
			_fly(dt)
		"bomb":
			_bomb(dt)
		"trap":
			_trap()
		"spikes":
			_spikes(dt)
		"totem":
			_totem(dt)
	if life <= 0.0 and not _done:
		_done = true
		if mode == "bomb":
			_blast()
		elif mode in ["shot", "axe"] and _blocked:
			_hit_wall()
		queue_free()
	queue_redraw()

func _enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	if not is_inside_tree():
		return out
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e and not e.dead:
			out.append(e)
	return out

func _fly(dt: float) -> void:
	if mode == "axe" and not _turned and age >= float(_row().get("out", 0.4)):
		_turned = true
		hit_set.clear()
	if mode == "axe" and _turned:
		var to := hero.position - Vector2(0, Player.H / 2.0) - position
		vel = to.normalized() * float(_row().get("speed", 800))
		if to.length() < 24.0:
			life = 0.0
	vel.y += gravity * dt
	position += vel * dt
	var room_w := float(hero.world.room.layout.w) if hero.world and hero.world.room else 1.0e9
	if position.x < 0.0 or position.x > room_w or World.shot_blocked(hero.world, position, 0.0):
		life = 0.0
		_blocked = true
		return
	for e in _enemies():
		if e in hit_set or not e.hurt_rect().grow(r).has_point(position):
			continue
		hit_set.append(e)
		SubFx.hit_spark(SubFx.layer(hero), position, vel.normalized(), mode == "axe" or weapon.id == "crossbow")
		var row := _row()
		hero.sub_hit(e, weapon.sub_dmg(), position.x - signf(vel.x), Tune.f("knockback") * float(row.get("kb_k", 0.5)),
			float(row.get("stun", 0.0)))
		if mode == "shot" and not bool(row.get("pierce", false)):
			life = 0.0
			return

func _bomb(dt: float) -> void:
	vel.y += gravity * dt
	position += vel * dt
	var fy := World.floor_at(hero.world, position)
	if position.y >= fy:
		position.y = fy
		life = 0.0
		return
	for e in _enemies():
		if e.hurt_rect().grow(r).has_point(position):
			life = 0.0
			return

## A flying shot stopped by a wall or the floor: arrows, bolts and the
## javelin stick in it, the stone and the axe throw a spark.
func _hit_wall() -> void:
	var lay := SubFx.layer(hero)
	var p := _piece()
	if p in ["arrow", "bolt", "javelin"]:
		SubFx.stuck(lay, p, position, SubFx.shot_len(p), vel)
	SubFx.hit_spark(lay, position, -vel.normalized(), false)

func _blast() -> void:
	var br := float(_row().get("blast_r", 110))
	SubFx.blast(SubFx.layer(hero), position, br)
	if hero.world:
		hero.world.add_shake(Tune.f("shake_finisher"))
	for e in _enemies():
		if e.center().distance_to(position) <= br + e.w / 2.0:
			hero.sub_hit(e, weapon.sub_dmg(), position.x, Tune.f("knockback"), 0.0)

func _trap() -> void:
	for e in _enemies():
		if e.flies or not e.hurt_rect().grow(4.0).intersects(Rect2(position.x - r, position.y - 10.0, r * 2.0, 10.0)):
			continue
		hero.sub_hit(e, weapon.sub_dmg(), e.position.x, 0.0, float(_row().get("hold", 1.5)))
		e.kb = 0.0
		_spent = true
		life = SPENT_TIME
		SubFx.hit_spark(SubFx.layer(hero), position + Vector2(0, -16), Vector2.UP, true)
		BossFx.impact(SubFx.layer(hero), position, { "kind": "dust", "col": "#b8aa90", "size": 50 })
		return

func _spikes(dt: float) -> void:
	_tick_t -= dt
	if _tick_t > 0.0:
		return
	_tick_t = float(_row().get("tick", 0.5))
	var length := float(_row().get("len", 260))
	var strip := Rect2(position.x - length / 2.0, position.y - 16.0, length, 16.0)
	for e in _enemies():
		if e.flies or not e.hurt_rect().intersects(strip):
			continue
		var first := not e in status_set
		if first:
			status_set.append(e)
		hero.sub_hit(e, weapon.sub_dmg(), e.position.x, 0.0, 0.0, first)

func _totem(dt: float) -> void:
	_tick_t -= dt
	if _tick_t > 0.0:
		return
	var best: Enemy = null
	var rng := float(_row().get("range", 520))
	var eye := _eye()
	for e in _enemies():
		var d := e.center().distance_to(eye)
		if d <= rng and (best == null or d < best.center().distance_to(eye)):
			best = e
	if best == null:
		return
	_tick_t = float(_row().get("every", 0.6))
	_fired_t = 0.0
	var s := HeroShot.new()
	s.hero = hero
	s.weapon = weapon
	s.mode = "shot"
	s.r = 6.0
	s.life = 1.0
	s.position = eye
	s.vel = (best.center() - eye).normalized() * float(_row().get("speed", 900))
	get_parent().add_child(s)

## The idol's eye (world px): where its shots start and its glow sits.
func _eye() -> Vector2:
	var e: Array = SubFx.row("idol").get("eye", [0.5, 0.53])
	return position - Vector2(0, SubFx.f("idol_h") * (1.0 - float(e[1])))

func _draw() -> void:
	match mode:
		"shot", "axe", "bomb":
			_draw_flying()
		"trap":
			_draw_trap()
		"spikes":
			_draw_spikes()
		"totem":
			_draw_totem()

## A painted shot along its flight: arrows point where they fly, the axe and
## the stone spin, the pot tumbles slowly; all pop in over their first 0.05 s.
func _draw_flying() -> void:
	var p := _piece()
	var ln := SubFx.shot_len(p) * minf(1.0, 0.6 + age / 0.05 * 0.4)
	var tf := SubFx.turn_for(vel if vel.length() > 0.0 else Vector2(face, 0))
	match p:
		"axe":
			var spin := age * 20.0 * float(face)
			# two fading after-images of the spin read as motion blur
			for i in [2, 1]:
				SubFx.draw_piece(self, p, -vel * 0.008 * i, ln, spin - 0.55 * i * float(face), false, Color(1, 1, 1, 0.22 / i))
			SubFx.draw_piece(self, p, Vector2.ZERO, ln, spin)
		"stone":
			SubFx.draw_piece(self, p, Vector2.ZERO, ln, age * 16.0 * float(face))
		"pot":
			SubFx.draw_piece(self, p, Vector2.ZERO, ln, sin(age * 7.0) * 0.5 * float(face))
		_:
			SubFx.draw_piece(self, p, Vector2.ZERO, ln, tf.x, tf.y > 0.5)

## The bear trap: set with a little bounce, open; snapped shut once it bit.
func _draw_trap() -> void:
	var w := SubFx.f("trap_w")
	if _spent:
		var k := 1.0 - life / SPENT_TIME
		var jump := sin(minf(k * 4.0, 1.0) * PI) * 6.0
		var a := 1.0 if k < 0.6 else 1.0 - (k - 0.6) / 0.4
		SubFx.draw_piece(self, "trap_shut", Vector2(0, -jump), w, 0.0, false, Color(1, 1, 1, a), SubFx.FOOT)
		return
	var settle := 1.0 + 0.25 * sin(minf(age / 0.18, 1.0) * PI) * maxf(0.0, 1.0 - age / 0.18)
	var fade := clampf(life / 0.3, 0.0, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0 / settle, settle))
	SubFx.draw_piece(self, "trap_open", Vector2(0, 2), w, 0.0, face < 0, Color(1, 1, 1, fade), SubFx.FOOT)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Колья: a row of stakes bursting out of the floor along the strip, each a
## beat after the one before, sinking back at the end.
func _draw_spikes() -> void:
	var length := float(_row().get("len", 260))
	var h := SubFx.f("spike_h")
	var tx := SubFx.tex("spikes_high")
	if tx == null:
		return
	var tw := tx.get_width() * h / maxf(tx.get_height(), 1.0)
	var n := maxi(1, int(ceil(length / (tw * 0.9))))
	for i in n:
		var x := -length / 2.0 + (float(i) + 0.5) * length / float(n)
		var j := i if face > 0 else n - 1 - i
		var rs := SubFx.rise_sink(age - 0.03 * j, life, SubFx.f("rise"), SubFx.f("sink"))
		var pop := 1.0 + 0.18 * sin(clampf((age - 0.03 * j) / 0.2, 0.0, 1.0) * PI)
		SubFx.draw_rising(self, "spikes_high", Vector2(x, 4), h * pop, rs.x, Color(1, 1, 1, rs.y), i % 2 == 1)

## Идол-стрелок: rises from the floor, its eye glows and flares when it shoots.
func _draw_totem() -> void:
	var h := SubFx.f("idol_h")
	var rs := SubFx.rise_sink(age, life, SubFx.f("rise") * 2.0, SubFx.f("sink"))
	SubFx.draw_rising(self, "idol", Vector2(0, 4), h, rs.x, Color(1, 1, 1, rs.y), face < 0)
	if rs.x < 0.8:
		return
	var eye := _eye() - position
	var flare := maxf(0.0, 1.0 - _fired_t / 0.2)
	var dot := Atmosphere.dot()
	var s := (18.0 + 26.0 * flare + 3.0 * sin(age * 9.0)) / 64.0
	draw_set_transform(eye, 0.0, Vector2(s, s))
	draw_texture(dot, -Vector2(32, 32), Color(SubFx.gold(), (0.55 + 0.45 * flare) * rs.y))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The dark soft shade under a flying shot: it stands out on a bright sky.
class ShotShade extends Node2D:
	var shot: HeroShot

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if shot == null:
			return
		var ln := SubFx.shot_len(shot._piece())
		var d := shot.vel.normalized() if shot.vel.length() > 1.0 else Vector2(shot.face, 0)
		var dot := Atmosphere.dot()
		var round := shot.mode != "shot" or shot._piece() in ["stone", "ember"]
		var sx := (ln * (0.9 if round else 1.15)) / 64.0
		var sy := (ln * (0.9 if round else 0.32)) / 64.0
		draw_set_transform(Vector2.ZERO, 0.0 if round else d.angle(), Vector2(sx, sy))
		draw_texture(dot, -Vector2(32, 32), Color(0.02, 0.02, 0.04, SubFx.f("shade_a")))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## The gold glow of a flying shot (additive): a short trail fading behind it
## along the flight, a soft halo that pulses, a hot core at the head.
class ShotGlow extends Node2D:
	var shot: HeroShot

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if shot == null:
			return
		var p := shot._piece()
		var ln := SubFx.shot_len(p)
		var g := SubFx.gold()
		if p == "stone" or p == "pot":
			g = g.lerp(Color(0.85, 0.8, 0.7), 0.5)
		var sp := shot.vel.length()
		var tr := SubFx.tex("streak")
		if tr and sp > 1.0:
			var tl := clampf(sp * SubFx.f("trail_s"), ln * 0.6, ln * 2.2)
			var th := maxf(ln * 0.28, 10.0)
			var in_k := minf(1.0, shot.age / 0.08)
			draw_set_transform(Vector2.ZERO, shot.vel.angle(), Vector2(tl / tr.get_width(), th / tr.get_height()))
			draw_texture(tr, Vector2(-tr.get_width(), -tr.get_height() / 2.0), Color(g, 0.55 * in_k))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var pulse := 1.0 + SubFx.f("pulse") * sin(shot.age * 30.0)
		var dot := Atmosphere.dot()
		var hs := ln * SubFx.f("halo_k") * pulse / 64.0 * (0.6 if p in ["arrow", "bolt", "javelin"] else 1.0)
		var head := shot.vel.normalized() * ln * 0.4 if p in ["arrow", "bolt", "javelin"] else Vector2.ZERO
		draw_set_transform(head, 0.0, Vector2(hs, hs))
		draw_texture(dot, -Vector2(32, 32), Color(g, 0.35))
		draw_set_transform(head, 0.0, Vector2(hs, hs) * 0.35)
		draw_texture(dot, -Vector2(32, 32), Color(1.0, 0.97, 0.88, 0.55))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
