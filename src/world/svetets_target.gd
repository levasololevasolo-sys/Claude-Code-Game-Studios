## The hit box of a Svetets (LD-2): an Enemy `prop` so every hit source (strike,
## shot, sub-weapon) finds it, like the BreakableWall. Any hit lights the lamp.
## Never wakes, acts, dies, gives embers or counts for a room clear.
class_name SvetetsTarget
extends Enemy

var lamp: Svetets

func _load_stats() -> void:
	kind_id = "svetets"
	prop = true
	stats = { "embers": 0, "color": "#1a2220", "eye": "#000000" }
	max_hp = 1.0
	hp = 1.0
	weight = 99.0
	w = 30.0
	h = 60.0

func _behave(_dt: float) -> void:
	pass

func _physics_process(dt: float) -> void:
	flash -= dt

func light_spots() -> Array[Vector4]:
	return []

## Lights the lamp; the target itself takes no damage.
func hurt(_hit: Hit) -> float:
	if lamp and is_instance_valid(lamp):
		lamp.light()
	return 0.0

func _draw() -> void:
	pass
