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

## Audit 2026-11-30 (PLACEHOLDERS З2, З3): every wind-up (`*_w`) and every Навья
## stage attack (`nv_*`, `ng_*`) a lair boss's code assigns has a sound. Read from
## the boss scripts, so a new state without a row fails here. Pauses, gaps and
## tracking states make no sound of their own.
const QUIET: Array[String] = ["nv_stuck", "nv_spent", "nv_dash_gap", "nv_gap", "ng_gap", "nv_track", "nv_turn"]

func _states_of(script: String) -> Array[String]:
	var out: Array[String] = []
	var re := RegEx.create_from_string("st = \"((?:nv_|ng_)?[a-z_0-9]+)\"")
	for m: RegExMatch in re.search_all(FileAccess.get_file_as_string(script)):
		var st := m.get_string(1)
		if (st.ends_with("_w") or st.begins_with("nv_") or st.begins_with("ng_")) and not st in QUIET and not st in out:
			out.append(st)
	return out

func test_every_lair_boss_windup_and_stage_attack_sounds() -> void:
	var cfg := _cfg()
	for kind: String in ["likho", "kikimora", "morena", "koschei", "yaga"]:
		var states := _states_of("res://src/enemies/%s_boss.gd" % kind)
		if kind == "koschei":  # Кощей runs Морена's Навья stage helpers (_nv_inhale, _nv_clone)
			states.append_array(["nv_inhale", "nv_mirror"])
		assert_int(states.size()).override_failure_message(kind).is_greater(0)
		for st: String in states:
			assert_str(AudioScript.state_sound(cfg, kind, st)).override_failure_message("%s %s is silent" % [kind, st]).is_not_empty()

## Audit 2026-11-30: every move of a хозяин места lands with a sound, not only
## its wind-up. Moves with an active state (cone, beam, charge, dive) sound from
## the `states` row; the rest (zone, line, volley, swap, veil, summon, pull) from
## the move's mini_bosses.json "sfx".act, which MiniBoss plays as the move fires.
const ACT_STATE := { "cone": "cone", "beam": "beam", "charge": "charge", "dive": "dive_fall" }

func test_every_mini_boss_move_lands_with_a_sound() -> void:
	var cfg := _cfg()
	var mb: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/mini_bosses.json"))
	var n := 0
	for kind: String in mb:
		if not (mb[kind] is Dictionary) or not (mb[kind] as Dictionary).has("moves"):
			continue
		var moves: Dictionary = mb[kind].moves
		for id: String in moves:
			var mv: Dictionary = moves[id]
			var k := String(mv.get("kind", "zone"))
			var snd := String((mv.get("sfx", {}) as Dictionary).get("act", ""))
			if snd == "" and ACT_STATE.has(k):
				snd = AudioScript.state_sound(cfg, kind, String(ACT_STATE[k]))
			assert_str(snd).override_failure_message("%s %s (%s) lands silent" % [kind, id, k]).is_not_empty()
			assert_bool((cfg.sounds as Dictionary).has(snd)).override_failure_message("%s: no sound %s" % [id, snd]).is_true()
			n += 1
	assert_int(n).is_greater_equal(20)

func test_mini_boss_plays_act_for_every_instant_move_kind() -> void:
	var src := FileAccess.get_file_as_string("res://src/enemies/mini_boss.gd")
	var fire := src.substr(src.find("func _fire("), 2400)
	for k: String in ["\"line\":", "\"swap\":", "\"veil\":", "\"volley\":", "\"summon\":", "\"pull\":"]:
		var at := fire.find(k)
		var nxt := fire.find("\n\t\t\"", at + k.length())
		assert_bool(fire.substr(at, nxt - at).contains("_sfx(\"act\")")).override_failure_message(k).is_true()
