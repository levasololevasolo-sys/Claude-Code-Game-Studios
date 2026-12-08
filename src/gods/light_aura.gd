## «Сияние» (redesign-plan С-5; СВ-6): the rune in the hero's aura slot changes
## what the light around the hero does, inside the light circle R_light (F4,
## the amulet's ward, Ward.light_r):
##   Перун  perun_a   — enemies in the light gain shock stacks;
##   Жива   zhiva_a   — the light heals the hero while he does not swing;
##   Велес  veles_a   — the light curses enemies in it;
##   Стрибог stribog_a — the light pushes enemy shots out of it;
##   Купала kupala_a  — the light sets wet enemies on fire.
## The legendary Цвет папоротника (kupala_fern, Купальская ночь) burns every
## enemy in the light. Every effect × glow_mult of the Перекрёсток mods.
## Numbers: runes.json rows (shock, curse, burn, heal_ps, push, period, quiet).
## A distance test per tick instead of an Area2D: the circle already lives in
## the Ward and an Area2D would need its own collision layers.
class_name LightAura
extends Node2D

## Drawn just above the Ward ring (Ward.Z) so the aura reads over it.
const Z: int = 51

var world: World
## Seconds until the next pulse, per rune id.
var _t: Dictionary = {}
## Seconds since the hero last swung (Жива).
var quiet_t: float = 0.0
## Pulses fired (read by checks and tests).
var pulses: int = 0
var _ph: float = 0.0

func _ready() -> void:
	z_index = Z

## The rune ids that drive the light now: the aura slot and the fern legend.
static func active_ids(b: RunBuild) -> Array[String]:
	var out: Array[String] = []
	if b == null:
		return out
	var a: String = b.slots.get("aura", "")
	if a != "":
		out.append(a)
	if b.has("kupala_fern"):
		out.append("kupala_fern")
	return out

## True when `pos` lies inside the light circle (centre `c`, radius `r`). Pure.
static func lit(pos: Vector2, c: Vector2, r: float) -> bool:
	return r > 0.0 and pos.distance_to(c) <= r

## Advances a pulse timer: returns [fires: bool, new timer]. period <= 0 = every tick.
static func step_timer(t: float, dt: float, period: float) -> Array:
	if period <= 0.0:
		return [true, 0.0]
	t -= dt
	if t <= 0.0:
		return [true, t + period]
	return [false, t]

## Жива: hp healed this tick: heal_ps × glow × dt once quiet ≥ quiet_need, held
## to the missing hp. Pure.
static func zhiva_heal(dt: float, quiet: float, quiet_need: float, heal_ps: float, glow: float, hp: float, max_hp: float) -> float:
	if quiet < quiet_need or hp <= 0.0:
		return 0.0
	return clampf(heal_ps * glow * dt, 0.0, maxf(0.0, max_hp - hp))

## Стрибог: shot velocity after one tick inside the light: pushed straight away
## from the centre by push × glow px/s². Outside the light it is unchanged. Pure.
static func push_shot(vel: Vector2, pos: Vector2, c: Vector2, r: float, push: float, glow: float, dt: float) -> Vector2:
	if not lit(pos, c, r):
		return vel
	var away := (pos - c).normalized() if pos.distance_to(c) > 0.5 else Vector2.UP
	return vel + away * push * glow * dt

## Shock stacks of a Перун pulse: round(shock × glow), at least 1. Pure.
static func shock_stacks(shock: float, glow: float) -> int:
	return maxi(1, roundi(shock * glow))

func _hero() -> Player:
	return world.player if world and world.player and is_instance_valid(world.player) else null

func _radius(p: Player) -> float:
	if world.ward:
		return world.ward.light_r
	return p.amulet.light_radius() if p.amulet else 0.0

func _glow(p: Player) -> float:
	return p.amulet.mod("glow_mult") if p.amulet else 1.0

func _process(dt: float) -> void:
	_ph += dt
	queue_redraw()

func _physics_process(dt: float) -> void:
	var p := _hero()
	if p == null or p.dead or world.build == null:
		return
	dt *= world.time_mult()
	quiet_t = 0.0 if p.atk_t > 0.0 else quiet_t + dt
	var ids := active_ids(world.build)
	if ids.is_empty():
		return
	var c := p.position - Vector2(0, Player.H / 2.0)
	var r := _radius(p)
	var glow := _glow(p)
	for id in ids:
		var row := world.build.row(id)
		var lvl := maxi(world.build.level(id), 1)
		var st := step_timer(float(_t.get(id, 0.0)), dt, RunBuild.level_value(row, "period", lvl, 1.0))
		_t[id] = st[1]
		if id == "zhiva_a":
			var add := zhiva_heal(dt, quiet_t, float(row.get("quiet", 1.0)), RunBuild.level_value(row, "heal_ps", lvl), glow, p.hp, _max_hp(p))
			if add > 0.0:
				p.hp += add
			continue
		if id == "stribog_a":
			for ch in world.get_children():
				var s := ch as EnemyShot
				if s and not s.reflected:
					s.vel = push_shot(s.vel, s.position, c, r, RunBuild.level_value(row, "push", lvl), glow, dt)
			continue
		if not bool(st[0]):
			continue
		pulses += 1
		_pulse(id, row, lvl, glow, c, r)

func _max_hp(_p: Player) -> float:
	if world.director and world.director.run:
		return world.director.run.max_hp
	return Legacy.max_hp()

## One pulse of a status rune on every awake, living enemy in the light.
func _pulse(id: String, row: Dictionary, lvl: int, glow: float, c: Vector2, r: float) -> void:
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.dead or e.prop or e.asleep or not lit(e.center(), c, r):
			continue
		var h := Hit.make(Hit.Kind.TICK, 0.0, c.x, 0.0)
		h.nested = true
		match id:
			"perun_a":
				h.shock = shock_stacks(RunBuild.level_value(row, "shock", lvl, 1.0), glow)
			"veles_a":
				h.curse = RunBuild.level_value(row, "curse", lvl) * glow * Tune.f("curse_time")
			"kupala_a":
				if e.status.wet <= StatusSet.EPS:
					continue
				h.burn = RunBuild.level_value(row, "burn", lvl) * glow * Tune.f("burn_time")
			"kupala_fern":
				h.burn = RunBuild.level_value(row, "burn", lvl, 1.0) * glow * Tune.f("burn_time")
		if h.has_status():
			e.hurt(h)

## A thin ring of the god's colour on the light's edge and motes drifting on it.
func _draw() -> void:
	var p := _hero()
	if p == null or world.build == null:
		return
	var ids := active_ids(world.build)
	if ids.is_empty():
		return
	var c := p.position - Vector2(0, Player.H / 2.0)
	var r := _radius(p)
	if r <= 0.0:
		return
	var col := Enemy.god_colour(world.build.god_of(ids[0]))
	var ink := Color("#0e0a08")
	var k := 0.6 + 0.4 * sin(_ph * 2.2)
	PaintFx.arc(self, c, r, 0.0, TAU, 96, Color(ink, 0.7), 7.0)
	PaintFx.arc(self, c, r, 0.0, TAU, 96, Color(col, 0.6 * k), 3.5)
	for i in 10:
		var a := _ph * 0.5 + i * TAU / 10.0
		var q := c + Vector2(cos(a), sin(a)) * r
		PaintFx.circle(self, q, 7.0, Color(ink, 0.8))
		PaintFx.circle(self, q, 4.5, Color(col, 0.95 * k))
