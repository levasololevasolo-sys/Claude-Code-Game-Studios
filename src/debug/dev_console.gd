## Developer console (overhaul plan Т-9): ` (the Ё key) opens a line at the top
## of the screen. Debug builds only (World adds it when OS.is_debug_build()).
## Commands: help, reload (re-reads tuning.json and the tables), spawn <kind>
## [n], boss (goes to the lair), rune <id>, hp [n], charge [n], god (no damage),
## kill (all enemies), break (fills the nearest Надлом meter), tier <n>.
## Lines go through run(), which a test drives without the UI.
class_name DevConsole
extends CanvasLayer

const LAYER: int = 120
const HISTORY: int = 12

var world: World
var _box: PanelContainer
var _edit: LineEdit
var _log: Label
var _lines: PackedStringArray = []

func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_box = PanelContainer.new()
	_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_box.offset_bottom = 300
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.06, 0.92)
	sb.border_color = Color("#f0c24a")
	sb.border_width_bottom = 2
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_box.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	_log = Label.new()
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD
	_log.custom_minimum_size = Vector2(0, 240)
	_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_edit = LineEdit.new()
	_edit.placeholder_text = "команда (help)"
	_edit.text_submitted.connect(_on_submit)
	v.add_child(_log)
	v.add_child(_edit)
	_box.add_child(v)
	add_child(_box)
	_box.visible = false

func _unhandled_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_QUOTELEFT:
		toggle()
		get_viewport().set_input_as_handled()

## Shows or hides the console (the game pauses while it is open).
func toggle() -> void:
	_box.visible = not _box.visible
	get_tree().paused = _box.visible
	if _box.visible:
		_edit.clear()
		_edit.grab_focus()

func _on_submit(line: String) -> void:
	_edit.clear()
	_print("> " + line)
	_print(run(line))

func _print(s: String) -> void:
	if s == "":
		return
	_lines.append(s)
	while _lines.size() > HISTORY:
		_lines.remove_at(0)
	_log.text = "\n".join(_lines)

## Splits a command line into words (spaces, empty parts dropped). Pure.
static func parse(line: String) -> PackedStringArray:
	var out := PackedStringArray()
	for w in line.strip_edges().split(" ", false):
		out.append(w)
	return out

## Runs one command line; returns the reply.
func run(line: String) -> String:
	var a := parse(line)
	if a.is_empty():
		return ""
	var p: Player = world.player if world and is_instance_valid(world.player) else null
	match a[0]:
		"help":
			return "reload · spawn <вид> [n] · boss · rune <id> · hp [n] · charge [n] · god · kill · break · tier <n>"
		"reload":
			Tune.reload()
			return "tuning.json и таблицы перечитаны"
		"spawn":
			if a.size() < 2 or p == null:
				return "spawn <вид> [n]"
			if not Tune.table("enemies").has(a[1]):
				return "нет вида %s" % a[1]
			var n := clampi(int(a[2]) if a.size() > 2 else 1, 1, 20)
			for i in n:
				world.spawn_enemy(EnemyRoster.make(a[1]), p.position + Vector2(p.face * (220.0 + 60.0 * i), -10.0), 900 + i, false, 1000 + i)
			return "%s × %d" % [a[1], n]
		"boss":
			if world.director == null or world.director.phase != "level":
				return "только на уровне"
			world.director._on_lair_door()
			return "в логово"
		"rune":
			if a.size() < 2 or p == null or p.build == null:
				return "rune <id>"
			if not Tune.table("runes").has(a[1]):
				return "нет руны %s" % a[1]
			var was := p.build.take(a[1])
			return "руна %s%s" % [a[1], (" вместо " + was) if was != "" else ""]
		"hp":
			if p == null:
				return "нет героя"
			p.hp = float(a[1]) if a.size() > 1 else Tune.f("player_hp")
			return "hp %d" % int(p.hp)
		"charge":
			if p == null or p.amulet == null:
				return "нет оберега"
			p.amulet.charge = float(a[1]) if a.size() > 1 else p.amulet.cap
			return "заряд %d" % int(p.amulet.charge)
		"god":
			if p == null:
				return "нет героя"
			p.inv = 0.0 if p.inv > 1000.0 else 1.0e9
			return "неуязвимость %s" % ("вкл" if p.inv > 1000.0 else "выкл")
		"kill":
			var n := 0
			for e: Enemy in world.get_tree().get_nodes_in_group("enemies"):
				if not e.dead:
					e.hurt(Hit.make(Hit.Kind.STRIKE, 1.0e7, e.position.x, 0.0))
					n += 1
			return "убито %d" % n
		"break":
			var best: Enemy = null
			for e: Enemy in world.get_tree().get_nodes_in_group("enemies"):
				if not e.dead and e.break_meter() and (best == null or p and e.position.distance_to(p.position) < best.position.distance_to(p.position)):
					best = e
			if best == null:
				return "рядом нет врага с Надломом"
			best.add_break(1.0)
			return "надломлен %s" % best.kind_id
		"tier":
			if a.size() < 2:
				return "tier <1..5>"
			world.tier = clampi(int(a[1]), 1, 5)
			return "ярус %d (со следующей комнаты)" % world.tier
	return "не знаю «%s», help" % a[0]
