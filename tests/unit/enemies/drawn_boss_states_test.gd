## Unit tests: every state the boss scripts (and the wolf's Navi flank) set in
## `st` maps to a drawn anim other than plain idle, so a Navi stage, an NG+ moment
## or a flank never freezes the body on its idle sheet (package 17 audit, the
## 2026-11-30 plan). The state lists are read from the scripts themselves, so a
## new `st = "..."` with no registry row fails here. Map source:
## tools/asset-pipeline/enemies2d/nv_states.py.
extends GdUnitTestSuite

## kind -> the scripts whose `st = "..."` lines it can reach (its own and its bases).
const SCRIPTS := {
	"kikimora": ["lair_boss", "kikimora_boss"],
	"likho": ["lair_boss", "likho_boss"],
	"morena": ["lair_boss", "morena_boss"],
	"koschei": ["lair_boss", "morena_boss", "koschei_boss"],
	"gorynych": ["lair_boss", "gorynych_boss"],
	"wolf": ["wolf"],
}
## States that rightly show idle: the rest/open beats and the hidden dive.
const IDLE_OK := ["idle", "open", "recover", "land", "run", "flank", "nv_dash_gap"]


func _states_in(script: String) -> Array[String]:
	var src := FileAccess.get_file_as_string("res://src/enemies/%s.gd" % script)
	var re := RegEx.create_from_string("(?<![.\\w])st = \"([a-z_0-9]+)\"")
	var out: Array[String] = []
	for m in re.search_all(src):
		if not out.has(m.get_string(1)):
			out.append(m.get_string(1))
	return out


func _row(k: String) -> Dictionary:
	return (DrawnEnemyVisual.registry().get("kinds", {}) as Dictionary).get(k, {})


func test_scripts_set_states_scan_finds_them() -> void:
	assert_array(_states_in("koschei_boss")).contains(["nv_dash", "nv_volley"])
	assert_array(_states_in("lair_boss")).contains(["nv_w", "ng_w"])
	assert_array(_states_in("wolf")).contains(["flank", "over"])


func test_every_code_state_has_a_registry_row() -> void:
	for k: String in SCRIPTS:
		var m := _row(k)
		assert_bool(m.is_empty()).override_failure_message(k).is_false()
		for sc: String in SCRIPTS[k]:
			for st in _states_in(sc):
				assert_bool((m.states as Dictionary).has(st)).override_failure_message("%s: %s (%s.gd)" % [k, st, sc]).is_true()


func test_every_code_state_shows_a_drawn_anim() -> void:
	for k: String in SCRIPTS:
		var m := _row(k)
		for sc: String in SCRIPTS[k]:
			for st in _states_in(sc):
				var a := String(DrawnEnemyVisual.choose(m.states, m.anims, st, false, 0.0, false, false, "", false, false, "").anim)
				assert_bool((m.anims as Dictionary).has(a)).override_failure_message("%s %s -> %s" % [k, st, a]).is_true()
				if not IDLE_OK.has(st):
					assert_str(a).override_failure_message("%s %s" % [k, st]).is_not_equal("idle")


func test_unmapped_navi_stage_falls_back_to_the_stage_windup() -> void:
	var m := _row("likho")
	var a := String(DrawnEnemyVisual.choose(m.states, m.anims, "nv_brand_new", false, 0.0, false, false, "", false, false, "").anim)
	assert_str(a).is_equal(String((m.states.nv_w as Dictionary).anim))
	var b := String(DrawnEnemyVisual.choose(m.states, m.anims, "plain_unknown", false, 0.0, false, false, "", false, false, "").anim)
	assert_str(b).is_equal("idle")
