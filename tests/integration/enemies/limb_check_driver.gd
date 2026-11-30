## Scripted limb zones and parry check (GDD design/gdd/limb-zones.md,
## design/gdd/parry.md) after the owner's decision 30.11 (r4 plan, decision 2):
## ordinary enemies keep their limbs; only the knight's arm flies. The light is
## set explicitly in every case (r4 packages 3 and 13: LP-01, TD-02, QL-02, CD-01).
## 1. Аука in light (Flare reveal): a parried swipe stuns it, no damage to the hero, no cut;
## 2. Аука in the dark at charge 0: the parry spark lights first, so the parry
##    still stuns (never "dark") and the Аука ends revealed;
## 3. a plain swing on the arm during its attack is a plain hit;
## 4. Навий витязь loses the arm only on the 3rd parry of his lunge;
## 5. a down-air strike on the head of an attacking Аука is a plain hit, no head flies;
## 6. a wolf dies plainly even at death_sever_chance 1.
## Saves <out_dir>/limb-parry.png, limb-parry-dark.png, limb-knight.png,
## limb-head.png, limb-death.png, limb-check-log.txt.
## Started by world.gd with `-- --limb-check=<dir>`.
extends Node

const HERO_X: float = 600.0
## Enemy distance in front of the hero, px.
const NEAR_DX: float = 70.0
## Hero height above the floor for the down strike, px.
const HEAD_UP: float = 130.0

var out_dir: String = "user://limb_check"
var _w: World
var _fails: int = 0
var _lines: PackedStringArray = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_w = get_parent() as World
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _note(s: String) -> void:
	print("[limb-check] ", s)
	_lines.append(s)

func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	_note(("OK   " if cond else "FAIL ") + what)

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	_note("screenshot %s" % file)

func _tick(fake: Dictionary = {}) -> void:
	var p := _w.player
	p.scripted = true
	p.fake = fake
	await p.stepped

func _ticks(n: int) -> void:
	for i in n:
		await _tick()

func _clear() -> void:
	for n in _w.get_children():
		if n is Enemy or n is EnemyShot or n is LimbPart:
			if n is Enemy:
				n.remove_from_group("enemies")
			n.queue_free()

func _hero_at(at: Vector2) -> void:
	var p := _w.player
	p.position = at
	p.velocity = Vector2.ZERO
	p.hp = 1000.0
	p.inv = 0.0
	p.face = 1
	p.parry_cd = 0.0
	p.parry_lock = 0.0
	_w.cam.reset_smoothing()

func _plain() -> float:
	return Tune.f("strike_dmg") * _w.player.weapon.dmg_mult()

func _run() -> void:
	await _tick()
	_clear()
	await _ticks(2)
	await _parry_case(true)
	_clear()
	await _ticks(20)
	await _parry_case(false)
	_clear()
	await _ticks(20)
	await _plain_arm_case()
	_clear()
	await _ticks(20)
	await _knight_case()
	_clear()
	await _ticks(20)
	await _head_case()
	_clear()
	await _ticks(20)
	await _death_case()
	_finish()

## Light control: `lit` = the whole room revealed (a Flare), else the dark at
## charge 0 with no spark and no reveal.
## The hero's own circle never drops below light_min (185 px) > every melee reach,
## so the dark case shrinks it for its duration (light_base, threat_reach) — the
## dark that PT-01 (r4 package 12, light reveals by charge) will make real.
var _keep_light: Dictionary = {}

func _dark_circle(on: bool) -> void:
	for k: String in ["light_base", "light_gain", "threat_reach"]:
		if on:
			_keep_light[k] = Tune.data.get(k)
			Tune.data[k] = 10.0 if k != "light_gain" else 0.0
		elif _keep_light.has(k):
			Tune.data[k] = _keep_light[k]

func _light(lit: bool) -> void:
	var nl := _w.nav_light
	nl.sparks.clear()
	nl.reveal_t = 60.0 if lit else 0.0
	if _w.player.amulet and not lit:
		_w.player.amulet.charge = 0.0

## 1-2. A parry stuns an ordinary enemy and cuts nothing, in light and in the dark.
func _parry_case(lit: bool) -> void:
	var g := Tune.f("ground_y")
	_hero_at(Vector2(HERO_X, g))
	var e := _w.spawn_enemy(EnemyRoster.make("ringer"), Vector2(HERO_X + NEAR_DX, g), 0, false, 7) as Ringer
	_dark_circle(not lit)
	_light(lit)
	for i in 30:
		await _tick()
		_light(lit)
		if lit or (_w.darkness and _w.darkness.light_r < NEAR_DX * 0.5):
			break
	var tag := "in light" if lit else "in the dark"
	if not lit:
		var hc := _w.player.position - Vector2(0, Player.H / 2.0)
		_note("dark case: hero r %.0f, enemy at %.0f px, lights %s, reveal_t %.1f" % [
			_w.darkness.light_r if _w.darkness else -1.0, e.center().distance_to(hc), _w.nav_light.circles(), _w.nav_light.reveal_t])
		_ok(not e.revealed(), "dark case starts dark: the Аука is not revealed")
	var res: Array[String] = []
	_w.player.parry_succeeded.connect(func(_e: Enemy, r: String) -> void: res.append(r), CONNECT_ONE_SHOT)
	var hp0 := _w.player.hp
	await _tick({ &"parry": true })
	e.face = -1
	e.st = "swipe"
	e.t = 0.5
	e.swiped = false
	for i in 20:
		if not res.is_empty():
			break
		if not lit:
			_light(false)
		await _tick()
	_ok(res == ["stun"] and not e.arm_off, "parried swipe %s stuns, keeps the arm: %s" % [tag, res])
	_ok(_w.player.hp == hp0, "no damage to the hero on a parry %s: hp %.0f" % [tag, _w.player.hp])
	_ok(e.stun > 0.0 and e.st != "swipe", "attacker stunned, attack gone %s: stun %.2f, state %s" % [tag, e.stun, e.st])
	if not lit:
		_ok(e.revealed(), "the parry spark revealed the Аука")
	await _ticks(4)
	await _shot("limb-parry.png" if lit else "limb-parry-dark.png")
	_dark_circle(false)

## 2. A plain strike on the arm during the attack does not cut.
func _plain_arm_case() -> void:
	var g := Tune.f("ground_y")
	_hero_at(Vector2(HERO_X, g))
	var e := _w.spawn_enemy(EnemyRoster.make("ringer"), Vector2(HERO_X + NEAR_DX, g), 0, false, 8) as Ringer
	_light(true)
	await _tick()
	var took: Array[float] = []
	var sent: Array[float] = []
	e.damaged.connect(func(_e: Enemy, amount: float, hh: Hit) -> void:
		took.append(amount)
		sent.append(hh.dmg))
	e.face = -1
	e.st = "appear"
	e.t = 2.0
	await _tick({ &"strike": true })
	await _ticks(20)
	_ok(not e.arm_off and took.size() == 1 and absf(took[0] - sent[0] * e.weak_mult) < 0.01,
		"plain swing on the arm in its attack: no cut, damage %s = blow %s × weakness %.2f (no limb bonus)" % [took, sent, e.weak_mult])

## 3. The knight loses the arm only on the 3rd parried lunge.
func _knight_case() -> void:
	var g := Tune.f("ground_y")
	var k := _w.spawn_enemy(Knight.new(), Vector2(HERO_X + 50.0, g), 0, false, 3) as Knight
	_light(true)
	await _tick()
	k.face = -1
	k.position.x = HERO_X + 140.0
	await _ticks(3)
	await _shot("limb-knight.png")  # the painted Nav warrior (review P0-9)
	var res: Array[String] = []
	_w.player.parry_succeeded.connect(func(_e: Enemy, r: String) -> void: res.append(r))
	for i in 3:
		_hero_at(Vector2(HERO_X, g))
		k.position.x = HERO_X + 50.0
		k.stun = 0.0
		await _tick({ &"parry": true })
		k.face = -1
		k.st = "lunge"
		k.t = 0.3
		k.set("_hit_done", false)
		var n := res.size()
		for j in 20:
			if res.size() > n:
				break
			await _tick()
		_note("knight parry %d: %s, arm_off %s" % [i + 1, res, k.arm_off])
		if i < 2:
			_ok(not k.arm_off, "knight keeps the arm after parry %d" % (i + 1))
		await _ticks(5)
	for c in _w.player.parry_succeeded.get_connections():
		_w.player.parry_succeeded.disconnect(c.callable)
	_ok(res == ["nick", "nick", "arm"] and k.arm_off, "knight arm flies on the 3rd parry: %s" % [res])

## 5. The head never flies: a down-air strike during the attack is a plain hit.
func _head_case() -> void:
	var g := Tune.f("ground_y")
	var e := _w.spawn_enemy(EnemyRoster.make("ringer"), Vector2(HERO_X, g), 0, false, 9) as Ringer
	_light(true)
	_hero_at(Vector2(HERO_X, g - HEAD_UP))
	await _tick()
	var took: Array[float] = []
	var sent: Array[float] = []
	e.damaged.connect(func(_e: Enemy, amount: float, hh: Hit) -> void:
		took.append(amount)
		sent.append(hh.dmg))
	e.st = "appear"
	e.t = 5.0
	await _tick({ &"move_down": true, &"strike": true })
	for i in 40:
		if not took.is_empty():
			break
		await _tick({ &"move_down": true })
	_ok(not e.head_off and took.size() == 1 and absf(took[0] - sent[0] * e.weak_mult) < 0.01,
		"down-air on the head during its attack: head on, damage %s = blow %s × weakness %.2f (no head bonus)" % [took, sent, e.weak_mult])
	await _ticks(12)
	await _shot("limb-head.png")

## 6. A wolf dies plainly even when every death would throw a part.
func _death_case() -> void:
	var g := Tune.f("ground_y")
	var keep := Tune.f("death_sever_chance")
	Tune.data["death_sever_chance"] = 1.0
	_light(true)
	_hero_at(Vector2(HERO_X, g))
	var e := _w.spawn_enemy(EnemyRoster.make("wolf"), Vector2(HERO_X + NEAR_DX, g), 0, false, 11)
	await _tick()
	e.face = 1
	e.st = "recover"
	e.t = 5.0
	e.hp = 1.0
	await _tick({ &"strike": true })
	for i in 20:
		if e.dead:
			break
		await _tick()
	await _ticks(10)
	await _shot("limb-death.png")
	Tune.data["death_sever_chance"] = keep
	_ok(e.dead and e.death_severed == "", "wolf dies plainly at death_sever_chance 1: '%s'" % e.death_severed)

func _finish() -> void:
	_note("DONE: %d failed checks" % _fails)
	var f := FileAccess.open(out_dir.path_join("limb-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	get_tree().quit(1 if _fails > 0 else 0)
