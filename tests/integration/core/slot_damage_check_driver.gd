## Damaged-slot menu check (QA-08, qa-lead ТЗ 29.11): the main menu's «Загрузить»
## list over fixture copies — slot 1 fine, 2 broken with no copy («повреждён»),
## 3 broken with a backup («восстановлен из резервной копии»), 4 from a newer
## game, 5 empty file with nothing else (broken). Never touches the real
## user://slot_N.json: the fixtures go to user://qa08_shot/ and the menu reads
## them through its injectable summary_of. Writes slot-damage-check-log.txt and
## menu-slots-damaged.png.
##   godot --path . -s res://tests/integration/core/slot_damage_check.gd -- --out=<dir>
## (that SceneTree script only adds this node: a SceneTree script cannot
## name autoloads, the menu code uses Tune and Loc)
extends Node

const FIX: String = "res://tests/fixtures/saves/"
const DIR: String = "user://qa08_shot"
const LAYOUT: Array = [
	["good_v4.json", ""], ["truncated.json", ""], ["truncated.json", "good_v4.json"], ["v99.json", ""], ["empty.json", ""],
]
const EXPECT: Array = ["", "повреждён", "восстановлен из резервной копии", "из новой версии", "повреждён"]

var out_dir: String = "user://slot_damage_check"
var _lines: PackedStringArray = []
var _fails: int = 0

func _copy(src: String, dst: String) -> void:
	var f := FileAccess.open(dst, FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(FIX + src))
	f.close()

func _path(i: int) -> String:
	return DIR.path_join("slot_%d.json" % i)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DirAccess.make_dir_recursive_absolute(DIR)
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	for i in LAYOUT.size():
		_copy(String(LAYOUT[i][0]), _path(i + 1))
		if String(LAYOUT[i][1]) != "":
			_copy(String(LAYOUT[i][1]), SaveFile.bak_path(_path(i + 1)))
	_run.call_deferred()

func _note(ok: bool, s: String) -> void:
	_lines.append(("OK   " if ok else "FAIL ") + s)
	print("[slot-damage-check] ", _lines[-1])
	if not ok:
		_fails += 1

func _run() -> void:
	var menu := MainMenu.new()
	menu.summary_of = func(i: int) -> Dictionary: return SaveSlots.slot_summary(i, _path(i))
	menu.last = 1
	get_tree().root.add_child(menu)
	for i in 5:
		await get_tree().process_frame
	menu.show_slots("load")
	for i in 10:
		await get_tree().process_frame
	for i in range(1, 6):
		var line := MainMenu.slot_line(i, SaveSlots.slot_summary(i, _path(i)))
		var want := String(EXPECT[i - 1])
		_note(want == "" and line.contains("угли") or want != "" and line.contains(want), "slot %d: %s" % [i, line])
	_note(MainMenu.playable(SaveSlots.slot_summary(3, _path(3))), "slot 3 (restored from its copy) can be loaded")
	_note(not MainMenu.playable(SaveSlots.slot_summary(2, _path(2))), "slot 2 (broken, no copy) is not offered to «Продолжить»")
	_note(FileAccess.file_exists(_path(2)), "the menu moved no file")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png(out_dir.path_join("menu-slots-damaged.png"))
		_lines.append("screenshot menu-slots-damaged.png")
	var f := FileAccess.open(out_dir.path_join("slot-damage-check-log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n%s\n" % ("ALL OK" if _fails == 0 else "%d FAIL" % _fails))
	f.close()
	menu.queue_free()
	# QA-03: the title theme the menu started was still held by the audio
	# server at quit ("2 resources still in use": mus_title.ogg); stop the
	# music and give the mixer a few frames before quitting
	var audio := get_tree().root.get_node_or_null("Audio")
	if audio and audio.get("music"):
		audio.get("music").call("play_theme", "", 0.0)
	for i in 10:
		await get_tree().process_frame
	CheckExit.quit(self, 1 if _fails > 0 else 0)
