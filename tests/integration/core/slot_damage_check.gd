## Starts the damaged-slot menu check (slot_damage_check_driver.gd, QA-08).
##   godot --path . -s res://tests/integration/core/slot_damage_check.gd -- --out=<dir>
extends SceneTree

func _initialize() -> void:
	root.add_child.call_deferred((load("res://tests/integration/core/slot_damage_check_driver.gd") as GDScript).new())
