## Вран, Кощей's raven (bestiary §3.5 Кощей 3, loot_thief): circles high over
## the hero and pecks in a straight dive like the bat. A peck that hurts the hero
## snatches embers from the run (`steal_frac` of them, `steal_min`..`steal_max`)
## and the raven flies off to the nearer edge of its floor, high up; after
## `flee_time` s it is gone with them for good (the embers are lost, it comes
## back to fight). Killed while carrying, it drops what it took ×`steal_bonus`.
## Embers in this game go straight to the bank, so the stolen loot is embers.
## Stats: enemies.json "vran".
class_name Vran
extends Bat

## Embers it carries now; seconds of the flight off left.
var carried: int = 0
var flee_t: float = 0.0
## Embers it got away with in all (the checks read it).
var lost: int = 0

func _load_stats() -> void:
	kind_id = "vran"
	_apply_row()

## Bank used instead of the run director's (a check started outside a run; tests).
var run_override: RunState = null

## The run bank (null outside a run).
func _run() -> RunState:
	if run_override:
		return run_override
	return world.director.run if world and world.director else null

## A peck that hurts the hero snatches the loot.
func hurt_hero(dmg: float, kind: Hit.Kind) -> float:
	var got := super(dmg, kind)
	if got > 0.0 and carried == 0 and st == "swoop":
		snatch()
	return got

## Takes the embers from the run bank (or `bank_override` in tests) and flies off.
func snatch(bank_override: int = -1) -> int:
	var run := _run()
	var bank := bank_override if bank_override >= 0 else (run.embers if run else 0)
	var n := BridgeKoscheiRules.steal_amount(bank, stat("steal_frac"), int(stat("steal_min")), int(stat("steal_max")))
	if n <= 0:
		return 0
	carried = n
	if run and bank_override < 0:
		run.embers -= n
		run.changed.emit(&"embers")
	st = "flee"
	flee_t = stat("flee_time")
	_mark().say("Унёс %d углей!" % n, Tune.f("limb_word_time"))
	Audio.play_at(&"bat_screech", position, -1, 0.7)
	return n

## x it flees to: the nearer edge of its floor span (else of the room).
func flee_x() -> float:
	var lo := span.x if span.y > span.x else 0.0
	var hi := span.y if span.y > span.x else (room_w if room_w > 0.0 else position.x + 600.0)
	return lo + 40.0 if position.x - lo < hi - position.x else hi - 40.0

func think(dt: float, hp_pos: Vector2) -> void:
	if st == "flee":
		flee_t -= dt
		var to := Vector2(flee_x(), ground() - stat("flee_h"))
		var d := to - position
		vel = d.normalized() * minf(stat("flee_speed"), d.length() * 4.0) if d.length() > 2.0 else Vector2.ZERO
		face = int(signf(d.x)) if absf(d.x) > 1.0 else face
		if flee_t <= 0.0:
			lost += carried
			carried = 0
			_mark().say("Улетел с добычей", Tune.f("limb_word_time"))
			st = "hover"
			cd = _stat_range("cd_min", "cd_max")
		return
	super(dt, hp_pos)

## Killed with loot: the embers come back with a bonus.
func give_back() -> int:
	var n := BridgeKoscheiRules.steal_return(carried, stat("steal_bonus"))
	carried = 0
	var run := _run()
	if run and n > 0:
		run.embers += n
		run.changed.emit(&"embers")
	return n

func _dead_tick(dt: float) -> void:
	if carried > 0:
		var n := give_back()
		_mark().say("+%d углей" % n, Tune.f("limb_word_time"))
	super(dt)

func _draw() -> void:
	if carried > 0 and not dead:
		# The loot glints in its claws.
		var at := Vector2(0, -h * 0.1)
		_draw_glow(at, 14.0 + 3.0 * sin(anim * 12.0), Color("#ffb03a"), 0.9)
		draw_circle(at, 5.0, Color("#ffd36a"))
	super()
