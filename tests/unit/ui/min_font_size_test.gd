## UX-9: no UI text under 18 px at 1080p (docs/ui-style-guide.md §5). Scans
## src/**/*.gd for literal font sizes — UiFont.px(N), UiFont.size_to(c, N),
## theme_size(th, N) and FONT / SIZE / FS constants — and fails on N < 18.
## A source lint, so it reads files (the one exception to "no file I/O").
## World-space text is drawn under the run camera (tuning.json camera_zoom 1.5),
## so a world size of 12 is 18 px on screen: those files are listed below with
## the reason and checked against 12 instead.
extends GdUnitTestSuite

const MIN_PX: int = 18
## World-space floor: ceil(MIN_PX / camera_zoom 1.5).
const MIN_WORLD: int = 12
## path -> reason. Files drawing in world space under the zoomed run camera.
const WORLD_SPACE: Dictionary = {
	"res://src/loot/weapon_drop.gd": "Node2D card above the drop, world space ×1.5",
	"res://src/world/chest.gd": "Node2D label over a chest, world space ×1.5",
	"res://src/world/cursed_chest.gd": "Chest subclass, world space ×1.5",
	"res://src/world/soul_knot.gd": "Node2D prop label, world space ×1.5",
	"res://src/world/curio_prop.gd": "Node2D prop card, world space ×1.5",
	"res://src/world/lore_prop.gd": "Node2D lore card, world space ×1.5",
	"res://src/enemies/boss_finisher.gd": "Node2D finisher marks over the boss, world space ×1.5",
	"res://src/enemies/koschei_boss.gd": "Node2D boss labels, world space ×1.5",
	"res://src/enemies/morena_boss.gd": "Node2D boss labels, world space ×1.5",
	"res://src/enemies/enemy.gd": "Node2D enemy labels, world space ×1.5",
	"res://src/enemies/lore_rule.gd": "Node2D lore mark over an enemy, world space ×1.5",
	"res://src/run/grudge_keeper.gd": "draws on the grudge enemy (Node2D), world space ×1.5",
	"res://src/run/reward_orb.gd": "Node2D orb label, world space ×1.5",
	"res://src/run/knight_reward.gd": "Node2D reward label, world space ×1.5",
	"res://src/run/trophy_pickup.gd": "Node2D pickup label, world space ×1.5",
	"res://src/run/level_flow.gd": "Node2D level marks, world space ×1.5",
}
const PATTERNS: Array[String] = [
	"UiFont\\.px\\((\\d+)\\)",
	"UiFont\\.size_to\\([^,()]+,\\s*(\\d+)\\)",
	"UiFont\\.theme_size\\([^,()]+,\\s*(\\d+)\\)",
	"^\\s*const\\s+[A-Z_]*(?:FONT|SIZE|_FS)[A-Z_]*\\s*(?::\\s*int)?\\s*:?=\\s*(\\d+)\\s*$",
]

## Every "path:line: N" with a literal size under its floor. Pure on `text`.
static func small_sizes(path: String, text: String, floor_px: int) -> Array[String]:
	var out: Array[String] = []
	var res: Array[RegEx] = []
	for p in PATTERNS:
		res.append(RegEx.create_from_string(p))
	var lines := text.split("\n")
	for i in lines.size():
		for re in res:
			for m in re.search_all(lines[i]):
				if int(m.get_string(1)) < floor_px:
					out.append("%s:%d: %s" % [path, i + 1, m.get_string(1)])
	return out

func _gd_files(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_gd_files(dir.path_join(d), out)

func test_no_literal_font_size_under_18() -> void:
	var files: Array[String] = []
	_gd_files("res://src", files)
	assert_int(files.size()).is_greater(50)
	var bad: Array[String] = []
	for f in files:
		var floor_px := MIN_WORLD if WORLD_SPACE.has(f) else MIN_PX
		bad.append_array(small_sizes(f, FileAccess.get_file_as_string(f), floor_px))
	assert_array(bad).override_failure_message("font sizes under the floor:\n" + "\n".join(bad)).is_empty()

func test_whitelist_entries_exist_and_have_reasons() -> void:
	for f: String in WORLD_SPACE:
		assert_bool(FileAccess.file_exists(f)).override_failure_message(f).is_true()
		assert_str(String(WORLD_SPACE[f])).is_not_empty()

func test_scanner_catches_each_form() -> void:
	var src := "draw_string(f, p, t, 0, -1, UiFont.px(16), c)\nUiFont.size_to(l, 14)\nconst SMALL_FONT: int = 12\nUiFont.px(18)\nUiFont.px(fs)"
	assert_int(small_sizes("x", src, 18).size()).is_equal(3)
	assert_int(small_sizes("x", src, 12).size()).is_equal(0)
