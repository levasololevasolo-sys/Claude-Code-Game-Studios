## Starts the music themes check (music_themes_check_driver.gd): loads the main
## scene and adds the driver. A SceneTree script cannot name autoloads.
##   godot --headless -s res://tests/integration/audio/music_themes_check.gd
extends SceneTree

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	root.add_child.call_deferred((load("res://tests/integration/audio/music_themes_check_driver.gd") as GDScript).new())
