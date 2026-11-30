## Анчутка, the heel-less imp of Калинов мост (bestiary §3.5 Мост 5, heal_link):
## the pack's healer. It keeps `keep_dx` px from the hero and every `link_cd` s
## casts a fire thread to the most hurt ally within `link_r` px (never another
## Анчутка); the thread heals `link_heal` of the ally's max hp every `link_tick`
## s. The thread snaps when the hero's body stands on it, when the imp is hit,
## or when the ally goes farther than `link_r`. Close up it bites (a short leap,
## no latching). Stats: enemies.json "anchutka".
class_name Anchutka
extends Shishiga

## The ally on the thread (null = none), the next heal tick, the cooldown.
var link_to: Enemy = null
var link_tick_t: float = 0.0
var link_cd: float = 0.0
## Healing given in all (the checks read it).
var healed: float = 0.0

func _load_stats() -> void:
	kind_id = "anchutka"
	_apply_row()

## Allies in reach of the thread (set each tick; tests set it directly).
var allies: Array = []

func _behave(dt: float) -> void:
	allies = _around(stat("link_r"))
	think(dt, hero_pos())

## It bites, it does not hang on the hero.
func latch(_p: Player) -> void:
	pass

func think(dt: float, hp_pos: Vector2) -> void:
	link_cd -= dt
	_tick_link(dt, hp_pos)
	if link_to == null and link_cd <= 0.0 and not dead:
		_try_link(allies)
	if st in ["idle", "walk"]:
		t -= dt
		cd -= dt
		st = "walk"
		var dx := hp_pos.x - position.x
		var adx := absf(dx)
		face = int(signf(dx)) if dx != 0.0 else face
		if adx > stat("keep_dx") + 40.0:
			vel.x = signf(dx) * stat("speed")
		elif adx < stat("keep_dx") - 40.0 and adx > stat("leap_range"):
			vel.x = -signf(dx) * stat("speed")
		else:
			vel.x = 0.0
		if cd <= 0.0 and on_ground() and SwampRules.in_reach(dx, hp_pos.y - position.y, stat("leap_range"), stat("range_y")):
			st = "crouch"
			t = stat("crouch")
			vel.x = 0.0
		return
	super(dt, hp_pos)

func _try_link(near: Array) -> void:
	var view: Array = []
	var list: Array[Enemy] = []
	for a in near:
		var e := a as Enemy
		if e == null or e == self or not is_instance_valid(e):
			continue
		list.append(e)
		view.append({ "pos": e.center(), "hp": e.hp, "max_hp": e.max_hp, "kind": e.kind_id, "dead": e.dead or e.boss })
	var i := BridgeKoscheiRules.link_pick(center(), view, stat("link_r"), kind_id)
	if i < 0:
		return
	link_to = list[i]
	link_tick_t = stat("link_tick")
	TetherLine.cast(world, self, _thread_ends, Color(String(stats.get("link_colour", "#ff8a3c"))), 4.0, 18.0)
	Audio.play_at(&"ward_gain", position, -1, 1.4)

func _tick_link(dt: float, hp_pos: Vector2) -> void:
	if link_to == null:
		return
	if dead or not is_instance_valid(link_to) or link_to.dead:
		snap(false)
		return
	var hr := Rect2(hp_pos.x - Player.W / 2.0, hp_pos.y - Player.H, Player.W, Player.H)
	if hero() == null:
		hr = Rect2()
	if BridgeKoscheiRules.link_broken(center(), link_to.center(), hr, stat("link_r")):
		snap(true)
		return
	link_tick_t -= dt
	if link_tick_t <= 0.0:
		link_tick_t = stat("link_tick")
		var add := BridgeKoscheiRules.link_heal(link_to.hp, link_to.max_hp, stat("link_heal"))
		link_to.hp += add
		healed += add

## End points of the drawn thread (TetherLine), empty once it is cut.
func _thread_ends() -> PackedVector2Array:
	if link_to == null or dead or not is_instance_valid(link_to):
		return PackedVector2Array()
	return PackedVector2Array([center(), link_to.center()])

## Cuts the thread; `loud` = the hero broke it (a word and a snap).
func snap(loud: bool) -> void:
	if link_to == null:
		return
	link_to = null
	link_cd = stat("link_cd")
	if loud and not dead:
		_mark().say("Нить порвана!", Tune.f("limb_word_time") * 0.6)
		Audio.play_at(&"ward_break", position)

func _after_hurt(hit: Hit) -> void:
	snap(true)
	super(hit)


## The heal thread reads in the dark (amulet-and-flare §3.9): soft spots along
## it and on the healed ally, so the hero sees what to cut.
func light_spots() -> Array[Vector4]:
	var out := super()
	if link_to and is_instance_valid(link_to) and not dead:
		var a := center()
		var b := link_to.center()
		var n := maxi(2, int(a.distance_to(b) / 70.0))
		for i in n + 1:
			var p := a.lerp(b, float(i) / float(n))
			out.append(Vector4(p.x, p.y, 34.0, 0.55))
	return out
