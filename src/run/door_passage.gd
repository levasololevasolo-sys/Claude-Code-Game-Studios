## Going through a door like onto a new level (owner request 2026-12-01): the
## hero steps into the door and fades out, the screen goes black, `at_black`
## runs there (the next room is built, or the hero is moved past a fork gate),
## then the view fades back in. The hero takes no input meanwhile. Timings:
## tuning.json level.door_pass_walk / _out / _hold / _in (seconds).
class_name DoorPassage
extends CanvasLayer

## The view is back (the passage is over and the node frees itself).
signal finished

## Above the HUD and the post fx, under nothing else.
const LAYER: int = 120

var hero: Player
## World x of the door's middle: the hero walks there while fading.
var door_x: float = 0.0
## Runs once at full black.
var at_black: Callable
var walk_s: float = 0.25
var out_s: float = 0.3
var hold_s: float = 0.12
var in_s: float = 0.35

var _t: float = 0.0
## 0 = walking in and fading out, 1 = black, 2 = fading in.
var _phase: int = 0
var _rect: ColorRect
var _x0: float = 0.0
var _scripted0: bool = false
var _fired: bool = false

## Starts a passage under `parent` for `p_hero` into the door at `p_door_x`;
## `fn` runs at full black. Timings come from tuning.json level.door_pass_*.
static func start(parent: Node, p_hero: Player, p_door_x: float, fn: Callable) -> DoorPassage:
	var dp := DoorPassage.new()
	var lv := Tune.data.get("level", {}) as Dictionary
	dp.walk_s = float(lv.get("door_pass_walk", dp.walk_s))
	dp.out_s = float(lv.get("door_pass_out", dp.out_s))
	dp.hold_s = float(lv.get("door_pass_hold", dp.hold_s))
	dp.in_s = float(lv.get("door_pass_in", dp.in_s))
	dp.hero = p_hero
	dp.door_x = p_door_x
	dp.at_black = fn
	parent.add_child(dp)
	return dp

## Black alpha at time `t` of a passage (pure, tested): rises over
## [walk*0.4, walk+out], holds 1 for `hold`, falls to 0 over `inn`.
static func black_at(t: float, walk: float, out: float, hold: float, inn: float) -> float:
	var s0 := walk * 0.4
	var s1 := walk + out
	if t <= s0:
		return 0.0
	if t < s1:
		return clampf((t - s0) / maxf(s1 - s0, 0.001), 0.0, 1.0)
	if t < s1 + hold:
		return 1.0
	return clampf(1.0 - (t - s1 - hold) / maxf(inn, 0.001), 0.0, 1.0)

## True while a passage is running anywhere under the tree of `n`.
static func busy(n: Node) -> bool:
	return n.is_inside_tree() and n.get_tree().get_node_count_in_group(&"door_passage") > 0

func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"door_passage")
	_rect = ColorRect.new()
	_rect.color = Color(0, 0, 0, 0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	if _hero_ok():
		_x0 = hero.global_position.x
		_scripted0 = hero.scripted
		hero.scripted = true
		hero.fake = {}
		hero.velocity.x = 0.0
	var au := get_node_or_null("/root/Audio")
	if au:
		au.call("play", &"door_open")

func _hero_ok() -> bool:
	return hero != null and is_instance_valid(hero) and hero.is_inside_tree()

func _process(dt: float) -> void:
	_t += dt
	var s1 := walk_s + out_s
	_rect.color.a = black_at(_t, walk_s, out_s, hold_s, in_s)
	if _t < s1 and _hero_ok():
		var k := clampf(_t / maxf(walk_s, 0.001), 0.0, 1.0)
		hero.global_position.x = lerpf(_x0, door_x, k)
		hero.velocity.x = 0.0
		hero.modulate.a = 1.0 - k
	elif not _fired:
		_fired = true
		if _hero_ok():
			hero.modulate.a = 1.0
		if at_black.is_valid():
			at_black.call()
	if _t >= s1 + hold_s + in_s:
		if _hero_ok():
			hero.modulate.a = 1.0
			hero.scripted = _scripted0
			hero.velocity = Vector2.ZERO
		finished.emit()
		queue_free()

func _exit_tree() -> void:
	# freed early (the world was torn down): never leave the hero frozen or see-through
	if _hero_ok():
		hero.modulate.a = 1.0
		if _t < walk_s + out_s + hold_s + in_s:
			hero.scripted = _scripted0
