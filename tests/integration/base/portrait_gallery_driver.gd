## Scripted look at every painted dialogue portrait (NPC portraits thread,
## 2026-11-30): for each id in navi_scenes.json "names" that has
## res://assets/art/portraits/<id>.png, opens a DialogueBox with that speaker's
## name, a line and NpcPortrait.for_npc(id), and saves dialogue-<id>.png (plus a
## 150% text pass) to <out_dir>. Run:
## godot --path . --resolution 1920x1080 res://tests/integration/base/portrait_gallery.tscn -- --out=<dir>
extends Node

var out_dir: String = "user://portrait_gallery"
const LINE: String = "Голова у нечисти — слабое место. Целься по ней и швыряй её подальше, пока не опомнилась."

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var bg := ColorRect.new()
	bg.color = Color("#1b1a24")
	bg.size = Vector2(1920, 1080)
	add_child(bg)
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _run() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/navi_scenes.json"))
	var names: Dictionary = ((d as Dictionary).get("names", {}) as Dictionary).duplicate()
	# portraits of bosses that have no scene line yet (Кикимора: story-layers Тема 5)
	for extra: String in ["kikimora"]:
		if not names.has(extra):
			names[extra] = "Кикимора"
	var n := 0
	for pass_i in 2:
		var suffix := "" if pass_i == 0 else "-150"
		if pass_i == 1:
			GameSettings.text_mult = 1.5
		for id: String in names:
			if not FileAccess.file_exists(NpcPortrait.custom_path(id)) and not ResourceLoader.exists(NpcPortrait.custom_path(id)):
				continue
			var box := DialogueBox.new()
			box.pause = false
			box.speaker = String(names[id])
			box.text = LINE
			box.portrait = NpcPortrait.for_npc(id)
			add_child(box)
			UiFont.rescale_tree(box)
			await _frames(8)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("dialogue-%s%s.png" % [id, suffix]))
			print("[portrait-gallery] %s%s portrait=%s" % [id, suffix, box.portrait != null])
			box.queue_free()
			await _frames(2)
			n += 1
	print("[portrait-gallery] done: %d shot(s)" % n)
	CheckExit.quit(self, 0 if n > 0 else 1)
