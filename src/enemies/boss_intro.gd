## The boss's intro line as a dialogue box (user request 2026-12-01: the line
## that flew over the boss when the hero ran up was gone before it was read).
## When a lair boss or a mini-boss wakes (after its lubok poster), its intro
## shows in the NPC dialogue box: portrait, name, text. It never closes on a
## timer: the player closes it like any dialogue box (E / Enter / pad A /
## click; J and Space never do). The fight starts after the last part closes
## (Горыныч's heads speak one box each). The tree is paused while it is open,
## and the boss holds still through LairBoss.poster_t, so no rule that runs
## outside intro_hold (the close-range stomp of LairBoss._pre_behave) acts.
## Bots: the QA play bot closes it with Enter / E like a player (it sees a
## DialogueBox under a World CanvasLayer); a scripted hero (balance bots) and
## the check runs (a `--…check…` user arg) close it on their own after
## auto_close s of real time. Numbers: tuning.json boss_intro_*.
## Portrait: assets/art/portraits/<id>.png (painted), else the boss's lubok
## poster, else the first frame of its idle sheet, head and shoulders cropped.
class_name BossIntro
extends Node

## Emitted once the last box is closed.
signal done

## Group of open intros (open_any()).
const GROUP: StringName = &"boss_intro"
## Canvas layer of the box (over the HUD, under the pause menu).
const LAYER: int = 26
## Checks set this to false to drive the box like a player (finisher check).
static var auto_in_checks: bool = true
## The first text each boss's box showed (boss_id -> text): the boss check
## reads its intro from here, the box being gone by the time it looks.
static var shown: Dictionary = {}

## The boss that speaks.
var boss: LairBoss
## Parts still to show: {name, text, colour}.
var parts: Array = []
## The box on screen (null between parts).
var box: DialogueBox
## Real seconds the current box has been open.
var open_t: float = 0.0
## True: closes each box on its own after auto_close s (bots and checks).
var auto: bool = false
var _world: World

# ---------------- pure rules (tests/unit/enemies/boss_intro_test.gd) ----------------

## True when a run must not wait for a player's key: a scripted hero, or a
## check / bot run (a user arg with "check" in it, or one of `flags`, the
## World.LEGACY_FLAGS: "--boss-fight=", "--uptime-probe=" …), unless the
## check asks for the real box (`allow_checks` false). Pure on its inputs.
static func auto_close_for(scripted: bool, args: PackedStringArray, allow_checks: bool, flags: Array = []) -> bool:
	if scripted:
		return true
	if not allow_checks:
		return false
	for a in args:
		if a.begins_with("--") and a.contains("check"):
			return true
		for f: String in flags:
			if a.begins_with(f):
				return true
	return false

## The intro as box parts: the chorus parts when the line has them, else one
## part {name, text, colour}. Empty text gives []. Pure.
static func parts_of(text: String, chorus: Array, name: String, colour: Color) -> Array:
	if not chorus.is_empty():
		var out: Array = []
		for c: Dictionary in chorus:
			if String(c.get("text", "")) != "":
				out.append({ "name": String(c.get("name", name)), "text": String(c.text), "colour": c.get("colour", colour) })
		return out
	if text.strip_edges() == "":
		return []
	return [{ "name": name, "text": text, "colour": colour }]

## Which portrait source exists for a boss: "painted", "poster", "sheet" or "". Pure.
static func portrait_source(has_painted: bool, has_poster: bool, has_sheet: bool) -> String:
	if has_painted:
		return "painted"
	if has_poster:
		return "poster"
	return "sheet" if has_sheet else ""

# ---------------- node ----------------

## Opens the intro of `b` with `p` parts. Null (and nothing opens) without a
## world or without parts; the boss then fights at once.
static func open_for(b: LairBoss, p: Array) -> BossIntro:
	if b == null or b.world == null or p.is_empty():
		return null
	var n := BossIntro.new()
	n.boss = b
	n.parts = p.duplicate()
	var hero := b.world.player
	n.auto = auto_close_for(hero != null and hero.scripted, OS.get_cmdline_user_args(), auto_in_checks, World.LEGACY_FLAGS)
	b.world.add_child(n)
	return n

## True while any boss intro is open in `tree`.
static func open_any(tree: SceneTree) -> bool:
	if tree == null:
		return false
	for n in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			return true
	return false

## The portrait of boss `id` cropped to the box's frame, null when it has none.
static func portrait_for(id: String) -> Texture2D:
	var painted := NpcPortrait.custom_path(id)
	var poster := BossPoster.art_path(id)
	var sheet := sheet_path(id)
	match portrait_source(ResourceLoader.exists(painted), poster != "" and ResourceLoader.exists(poster), sheet != ""):
		"painted":
			return NpcPortrait.for_npc(id)
		"poster":
			return _crop((load(poster) as Texture2D), 1)
		"sheet":
			var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(sheet.get_base_dir().path_join("sheets.json"))) if FileAccess.file_exists(sheet.get_base_dir().path_join("sheets.json")) else null
			var frames := 1
			if meta is Dictionary:
				for f: Variant in (meta as Dictionary).get("forms", {}).values():
					var a: Dictionary = (f as Dictionary).get("anims", {}).get("idle", {})
					if not a.is_empty():
						frames = maxi(int(a.get("frames", 1)), 1)
						break
			return _crop((load(sheet) as Texture2D), frames)
	return null

## The idle sheet of boss `id` (bosses_giant/<id>/ or mb_<id>/), "" when none.
static func sheet_path(id: String) -> String:
	for d: String in ["res://assets/art/sprites/bosses_giant/%s/" % id, "res://assets/art/sprites/bosses_giant/mb_%s/" % id]:
		for f: String in ["%s_idle.png" % id, "idle.png"]:
			if ResourceLoader.exists(d + f):
				return d + f
	return ""

static func _crop(tex: Texture2D, frames: int) -> Texture2D:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	if frames > 1:
		img = img.get_region(Rect2i(0, 0, img.get_width() / frames, img.get_height()))
	return NpcPortrait.crop_of(img, NpcPortrait.FRAME_ASPECT)

func _ready() -> void:
	_world = get_parent() as World
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	if boss:
		boss.poster_t = INF
		boss.line_t = 0.0
		boss.line_queue.clear()
	_next()

func _next() -> void:
	if parts.is_empty() or boss == null or not is_instance_valid(boss) or boss.dead:
		_end()
		return
	var p: Dictionary = parts.pop_front()
	box = DialogueBox.new()
	box.speaker = String(p.get("name", ""))
	box.speaker_colour = p.get("colour", Color("#FFC94A"))
	box.text = String(p.get("text", ""))
	box.portrait = portrait_for(boss.boss_id)
	box.closed.connect(_on_closed)
	open_t = 0.0
	if _world:
		_world.show_screen(box, LAYER)
	else:
		add_child(box)
	if not shown.has(boss.boss_id):
		shown[boss.boss_id] = box.text
	print("[boss-intro] %s: «%s» (auto %s)" % [boss.boss_id, box.text, auto])

func _on_closed() -> void:
	box = null
	_next.call_deferred()

func _process(dt: float) -> void:
	open_t += dt
	if box and is_instance_valid(box) and auto and open_t >= Tune.f("boss_intro_auto_close"):
		box.close()

func _end() -> void:
	if boss and is_instance_valid(boss):
		boss.poster_t = 0.0
	done.emit()
	queue_free()

func _exit_tree() -> void:
	# The run left the lair with the box up: the box and the pause go too.
	if box and is_instance_valid(box):
		box.closed.disconnect(_on_closed)
		box.close()
	if boss and is_instance_valid(boss) and boss.poster_t == INF:
		boss.poster_t = 0.0
