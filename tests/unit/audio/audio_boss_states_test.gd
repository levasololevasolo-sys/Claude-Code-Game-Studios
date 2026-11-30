## ТЗ-SN-02: Кощей, Яга, the Змей and the хозяева мест wind up with a sound,
## the rows are keyed by the kind_id the code sets, and every clip is on disk.
extends GdUnitTestSuite

const AudioScript := preload("res://src/core/audio.gd")
## state -> must sound, per kind_id (states the boss code assigns: mini_boss.gd sets "<kind>_w").
const TELEGRAPHS := {
	"koschei": ["dash_w", "nv_dash_w", "nv_needle", "nv_volley", "nv_egg", "nv_walls"],
	"yaga": ["nv_lock", "nv_stomp", "nv_sweep"],
	"gorynych_giant": ["nv_triple", "nv_river", "nv_bridge"],
	"leshy": ["swap_w", "line_w", "zone_w", "charge_w"],
	"metelitsa": ["veil_w", "zone_w", "volley_w", "line_w"],
	"solovey": ["cone_w", "dive_hang", "dive_fall", "charge_w", "volley_w"],
	"viy": ["beam_w", "zone_w", "summon_w", "line_w"],
}

func _cfg() -> Dictionary:
	return AudioScript.load_config(AudioScript.CONFIG_PATH)

func test_every_boss_windup_has_a_sound() -> void:
	var cfg := _cfg()
	for kind: String in TELEGRAPHS:
		for st: String in TELEGRAPHS[kind]:
			assert_str(AudioScript.state_sound(cfg, kind, st)).override_failure_message("%s %s" % [kind, st]).is_not_empty()

func test_mini_boss_rows_match_mini_bosses_json() -> void:
	var mb: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/mini_bosses.json"))
	for kind: String in ["leshy", "metelitsa", "solovey", "viy"]:
		assert_bool(mb.has(kind)).override_failure_message(kind).is_true()

func test_every_state_sound_has_its_files() -> void:
	var cfg := _cfg()
	for kind: String in cfg.states:
		for st: String in cfg.states[kind]:
			var id := String(cfg.states[kind][st])
			assert_bool((cfg.sounds as Dictionary).has(id)).override_failure_message(id).is_true()
			for f: Variant in cfg.sounds[id].files:
				assert_bool(FileAccess.file_exists(AudioScript.file_path(String(f)))).override_failure_message(String(f)).is_true()
